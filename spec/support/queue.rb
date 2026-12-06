# Putting a real job row in the queue.
#
# The test adapter does not touch solid_queue_*, so `perform_later` in a spec
# leaves no trace. That was harmless while the chat page read "is this turn
# running" off the message row -- and misleading the moment it stopped, because
# a `working` message with nothing in the queue is now correctly read as a turn
# whose process died. Any spec about a turn that is RUNNING has to say so in the
# place the app now looks.
module QueueHelpers
  def queue_a_turn(revision, text: "a change", placeholder: nil, round: 1)
    SolidQueue::Job.create!(
      queue_name: "default", class_name: "EditingTurnJob", priority: 0,
      active_job_id: SecureRandom.uuid, scheduled_at: Time.current,
      arguments: { "arguments" => [revision.id, text, placeholder, round] }
    )
  end
end

RSpec.configure { |c| c.include QueueHelpers }
