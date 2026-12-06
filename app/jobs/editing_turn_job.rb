# One turn of the editing conversation, run outside the web request.
#
# A turn takes ten to sixty seconds -- the model thinks, calls tools, renders
# pages, sometimes opens a browser. Doing that inside a request means a frozen
# page with no sign of life. Here the page polls and watches the work happen.
class EditingTurnJob < ApplicationJob
  queue_as :default

  # One turn at a time per revision, and the others WAIT rather than being
  # dropped.
  #
  # Typing a second request while the first is still running started a second
  # job on the same revision. Both rebuilt the conversation from the database,
  # both edited the same pages, and the page only ever showed the first one as
  # working -- so the second request looked like it had been swallowed. It had
  # not; it was running underneath, racing the first.
  # The duration is how long the lock survives its holder. It has to exceed the
  # longest a turn can take, or a slow turn's lock expires and a second one
  # starts alongside it -- the race this exists to prevent. Four rounds of
  # thirty steps is the bound, and in practice a round runs two to four
  # minutes.
  #
  # It also has to be SHORT enough that a leaked lock is not a disaster. One
  # leaked -- Stop deleted a queued job row outright, and SolidQueue releases
  # its semaphore when a job FINISHES, which a deleted row never does. The next
  # request sat blocked behind a lock nobody held, showing "Working..." for 256
  # seconds with no steps and no feedback.
  #
  # Stop releases the lock itself now, so this is the backstop rather than the
  # mechanism.
  # Named, because the chat page needs the same number: a message older than
  # this cannot still be running, so one left behind by a restart is stranded
  # rather than slow. See RevisionMessage.stranded.
  LOCK_DURATION = 12.minutes

  limits_concurrency to: 1, key: ->(revision_id, *) { "editing-revision-#{revision_id}" },
                     duration: LOCK_DURATION

  # A long request does not fit in one turn, and stopping to say so wastes the
  # person's time: they only ever answer "yes, carry on". So it carries on by
  # itself, up to a bound, because "keep going" without one is how a loop runs
  # all night.
  MAX_ROUNDS = 4

  def perform(revision_id, text, placeholder_id = nil, round = 1)
    revision = Revision.find(revision_id)
    editor = Admin::Editor.new(revision)
    result = editor.call(text, placeholder_id: placeholder_id, round: round)

    continue(revision, text, round, result) if result&.unfinished && round < MAX_ROUNDS
    result
  rescue StandardError => e
    # WITH the backtrace. Logging only the class and the message turned
    # "no implicit conversion of Symbol into Integer" into a half-hour of
    # reading code, when one line would have named the file.
    Rails.logger.error("editing turn failed: #{e.class}: #{e.message}\n" +
                       e.backtrace.to_a.grep(/#{Regexp.escape(Rails.root.to_s)}/).first(8).join("\n"))

    # The person reading this is a parish volunteer. A Ruby exception message
    # tells them nothing they can act on, so say what it means for them and
    # keep the detail for whoever can use it.
    where = e.backtrace.to_a.grep(/#{Regexp.escape(Rails.root.to_s)}/).first.to_s
                      .sub("#{Rails.root}/", "").split(":in ").first
    revision&.messages&.create!(
      role: "assistant", state: "done",
      content: "Something went wrong at my end and the change was not finished. " \
               "Nothing was published, and the draft is as it was before this request. " \
               "Worth telling whoever looks after the site: #{e.class} in #{where} — #{e.message}"
    )
  ensure
    # Whatever happened, nothing should be left looking like it is still
    # working. A turn killed mid-flight -- a restart, a deploy -- used to be
    # marked done with EMPTY content, which reads as the system having nothing
    # to say about twenty-five calls' worth of work. Say what it managed.
    # ONLY this turn's own message. Sweeping every "working" message on the
    # revision also swept the placeholder the controller had just created for a
    # QUEUED request -- so queueing a second request while the first was
    # running showed "I was interrupted before I could do anything. Nothing was
    # changed", and then the queued turn ran and did the work perfectly. Twice.
    #
    # The wording lives on the model, because this is not the only way a turn
    # can end without reporting -- and the worst way, the container being
    # killed, is the one where this block never runs at all. See
    # RevisionMessage#close_as_interrupted!.
    mine = editor&.working || (placeholder_id && revision&.messages&.find_by(id: placeholder_id))
    Array(mine).each { |m| m.reload.close_as_interrupted! }
  end

  # IS ANYTHING ACTUALLY GOING TO RUN THIS? Asked by the chat page, which until
  # now believed the message row -- and the message row believes whatever the
  # last process wrote there, which after an out-of-memory kill is "working",
  # for ever.
  #
  # Per revision rather than per message, deliberately: a continuation round
  # creates its own placeholder and is enqueued with placeholder_id nil, so
  # matching on a message id would declare a perfectly healthy round two dead.
  # Concurrency is limited to one turn per revision anyway, so the revision is
  # the right granularity -- and a merely QUEUED turn counts as alive, because
  # it is going to run.
  def self.running_for_revision?(revision_id)
    SolidQueue::Job.where(class_name: name, finished_at: nil)
                   .order(id: :desc).limit(50)
                   .select { |j| Array(j.arguments&.dig("arguments")).first == revision_id }
                   .any? { |j| alive?(j) }
  rescue StandardError => e
    # Never let a question about the queue decide that a running turn is dead.
    # Saying "still working" wrongly costs a spinner; saying "dead" wrongly
    # closes a turn that is in the middle of editing the site.
    Rails.logger.warn("could not tell whether an editing turn is alive: #{e.class}: #{e.message}")
    true
  end

  # finished_at being nil is NOT enough: a job killed with its process keeps a
  # null finished_at for ever and moves to solid_queue_failed_executions, which
  # is exactly where the three dead turns of 12 Nov, 21 Nov and 6 Dec are
  # sitting. What marks a job as live is having somewhere to run.
  def self.alive?(job)
    return true if job.ready_execution || job.scheduled_execution || job.blocked_execution

    claimed = job.claimed_execution
    return false if claimed.nil?

    # Claimed by a process that has stopped heartbeating is not running. The
    # supervisor prunes those, but only within process_alive_threshold, and
    # waiting five minutes to notice is most of what we are trying to fix.
    process = claimed.process
    process.present? && process.last_heartbeat_at.present? &&
      process.last_heartbeat_at > SolidQueue.process_alive_threshold.ago
  end

  private

  # Pick it up in a new turn rather than a longer one: a fresh turn re-reads the
  # conversation, so what the last round did is already written down, and the
  # cached prompt makes the continuation cheap.
  #
  # The next round makes its OWN placeholder. Creating it here put a message in
  # "working" that this job's ensure block then swept to "done" on its way out
  # -- the continuation was marked finished before it had begun.
  def continue(revision, text, round, _result)
    self.class.perform_later(revision.id, text, nil, round + 1)
  end
end
