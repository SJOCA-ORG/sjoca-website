module Admin
  class RevisionsController < BaseController
    before_action :load_revision, only: %i[show publish preview destroy status stop]

    def index
      @live   = Revision.live
      @drafts = Revision.drafts
      @history = Revision.where(state: "superseded").order(published_at: :desc).limit(10)
    end

    # The chat.
    def show
      # Tidy up after a restart. A turn whose process was killed never marked
      # itself done, and left behind it shows as a spinner that never resolves
      # and -- before .stranded existed -- poisoned every turn after it.
      #
      # Here rather than in #status because status is polled every couple of
      # seconds and this is a write. Opening the page is the natural moment to
      # notice that something did not survive the night.
      # close_as_interrupted!, not update_all(state: "done"). The sweep used to
      # set the state and write NO content, so a turn that had written 51 lines
      # of CSS and built three bands before its container was killed came back
      # as an empty reply. The step list is still in `progress`; say what it
      # managed. One row at a time is fine -- `stranded` is wreckage, so there
      # is almost never more than one.
      @revision.messages.stranded.each(&:close_as_interrupted!)

      @messages = @revision.messages.reload
      @working  = @messages.find { |m| m.state == "working" }
    end

    # How long a turn is given before its absence from the queue is believed.
    # The message row is written before the job is enqueued, so a brand new turn
    # legitimately has nothing running it yet. Generous: a false "it is dead"
    # would close a turn in the middle of editing the site, which is far worse
    # than a few seconds of spinner.
    DEAD_TURN_GRACE = 45.seconds

    # Polled by the chat page while a turn is in flight. A meta refresh in the
    # body is not reliably honoured, which left the page looking dead for the
    # eighty seconds a turn can take.
    def status
      # .last, not .first. One message left behind by a restart used to mask
      # every turn that followed it, for as long as the row existed, because the
      # OLDEST unfinished row was the one reported -- so the page said
      # "Stopping..." over a turn running perfectly well. And .stranded is
      # excluded outright: past the lock duration nothing can still be running,
      # so a row that old is wreckage, not work.
      working = @revision.messages.live.where.not(id: @revision.messages.stranded).order(:id).last

      # IS IT ACTUALLY RUNNING? This used to be read straight off the row, and
      # the row says "working" until some Ruby of ours writes otherwise -- which
      # after an out-of-memory kill never happens. So the page animated for the
      # full twelve minutes of LOCK_DURATION before `stranded` cleared it.
      #
      # 6 December 2026 measured it exactly: the turn died 4m20s in, and Mitch
      # watched a spinner for 12m01s and then got an empty reply. Seven of those
      # minutes were this endpoint believing a dead row, and the work it had
      # already done was sitting in `progress` the whole time.
      #
      # The grace period is because the message row is created BEFORE the job is
      # enqueued, so for a moment there is legitimately nothing to find.
      if working && working.created_at < DEAD_TURN_GRACE.ago &&
         !EditingTurnJob.running_for_revision?(@revision.id)
        working.close_as_interrupted!
        # working: false makes the page reload, which shows the recovered reply.
        working = nil
      end

      # A turn with no steps after a minute is not thinking, it is waiting --
      # usually behind another turn, occasionally behind a lock whose holder
      # has gone. Either way the page should say so rather than animating.
      stalled = working.present? && Array(working.progress).empty? &&
                working.created_at < 60.seconds.ago

      render json: {
        working: working.present?,
        stopping: working&.stopping? || false,
        stalled: stalled,
        queued_behind: stalled ? @revision.messages.where(state: "working").where("id < ?", working.id).count : 0,
        since: working&.created_at&.to_i,
        steps: Array(working&.progress).map { |t|
          if t["say"]
            { text: t["say"], kind: "say" }
          else
            { text: t["summary"].presence || t["name"],
              kind: t["failed"] ? "failed" : (t["read"] ? "read" : "change") }
          end
        },
        usage: working&.usage
      }
    end

    # Stop. Two halves, because a turn can be running OR waiting.
    #
    # The one in flight is asked to stop and does so at its next step: killing
    # it mid-tool-call would leave the draft half-changed with nothing written
    # down about it. Anything merely queued never starts at all.
    def stop
      running = @revision.messages.where(state: "working")
      running.update_all(state: "stopping")

      # A queued turn has a placeholder of its own; discard the job and close
      # the placeholder, or the page waits for something that will never run.
      #
      # discard, not destroy. Destroying the row leaves SolidQueue's semaphore
      # held -- the concurrency limit is a counter released when a job FINISHES,
      # and a row deleted underneath it never finishes. The next request then
      # sits blocked behind a lock nothing holds, for the twenty minutes until
      # it expires, showing "Working..." the whole time. That is exactly what
      # happened: 256 seconds of silence waiting on a semaphore at value 0.
      SolidQueue::Job.where(finished_at: nil, class_name: "EditingTurnJob")
                     .select { |j| Array(j.arguments&.dig("arguments")).first == @revision.id }
                     .each { |j| j.discard rescue j.destroy }

      # Whatever is left holding the lock for this revision is stale by
      # definition: everything running or queued for it has just been stopped.
      release_concurrency_lock

      redirect_to admin_revision_path(@revision),
                  notice: running.any? ? "Stopping — it will finish the step it is on." :
                                         "Nothing was running."
    end

    def create
      revision = Revision.open_sandbox(created_by: "Dn Mitch")
      redirect_to admin_revision_path(revision)
    end

    def publish
      @revision.publish!
      session.delete(:preview_revision_id)
      redirect_to admin_revisions_path, notice: "Published. The site is live on this revision."
    end

    # Browse the real site, rendered from this revision.
    def preview
      session[:preview_revision_id] = @revision.id
      redirect_to root_path
    end

    def exit_preview
      session.delete(:preview_revision_id)
      redirect_to admin_revisions_path
    end

    def destroy
      @revision.destroy!
      session.delete(:preview_revision_id)
      redirect_to admin_revisions_path, notice: "Draft discarded."
    end

    private

    # Belt and braces. A lock whose holder was stopped, killed or restarted out
    # of existence must not keep the next request waiting.
    def release_concurrency_lock
      SolidQueue::Semaphore.where(key: "EditingTurnJob/editing-revision-#{@revision.id}").destroy_all
    rescue StandardError => e
      Rails.logger.warn("could not release the editing lock: #{e.message}")
    end

    def load_revision = @revision = Revision.find(params[:id])
  end
end
