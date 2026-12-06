# One turn of the editing conversation, persisted so a session survives a
# reload, a logout, or coming back tomorrow.
class RevisionMessage < ApplicationRecord
  ROLES = %w[user assistant].freeze

  belongs_to :revision

  validates :role, inclusion: { in: ROLES }

  scope :for_model, -> { order(:created_at) }

  scope :live, -> { where(state: %w[working stopping]) }

  # A turn whose job died never got to mark itself done: a deploy, a restart, or
  # an instance running out of memory takes the process with the job in it.
  #
  # EditingTurnJob holds its semaphore for exactly as long as a turn can take,
  # so anything still "working" or "stopping" after that is not slow, it is
  # abandoned. On 9 November 2026 two were left behind by restarts and the chat
  # page reported the OLDER of them on every poll for fourteen hours -- a banner
  # reading "Stopping..." over a turn that was running perfectly well, repainted
  # two or three times a second.
  scope :stranded, -> { live.where(created_at: ...EditingTurnJob::LOCK_DURATION.ago) }

  # "stopping" is still in flight -- the turn finishes its current step and
  # bows out -- so anything asking "is this running" must count it.
  def working? = state.in?(%w[working stopping])
  def stopping? = state == "stopping"

  # SAY WHAT IT MANAGED, rather than nothing at all.
  #
  # A turn whose container is killed by the memory limit never gets to report:
  # no Ruby of ours runs again, so EditingTurnJob's `ensure` cannot fire. The
  # step list survives anyway, because `progress` is written after every single
  # tool call -- so the work IS recoverable even though the turn cannot report
  # it itself. On 6 December 2026 a turn died four minutes in having written
  # 51 lines of CSS, cropped a photograph and built three bands, and what
  # reached the person was an empty message twelve minutes later.
  #
  # One copy, three callers: the job's `ensure` (an ordinary Ruby exception),
  # and the two places the web app discovers a turn nothing is running any
  # more -- RevisionsController#status and #show. #show previously swept with
  # update_all(state: "done") and wrote NO content, which is how an afternoon's
  # work came back as a blank reply.
  def close_as_interrupted!
    return self unless working?

    # Only what actually changed something: failures, reads and the model's own
    # narration are not a report of work done.
    done = Array(progress).reject { |t| t["failed"] || t["read"] || t["say"] }
                          .filter_map { |t| t["summary"] }

    update!(state: "done", content: content.presence || interrupted_report(done))
    self
  end

  private

  def interrupted_report(done)
    return "I was interrupted before I could do anything. Nothing was changed." if done.empty?

    "I was interrupted part way through. I had done: #{done.join('; ')}. " \
    "Ask me to carry on and I will pick it up from there."
  end
end
