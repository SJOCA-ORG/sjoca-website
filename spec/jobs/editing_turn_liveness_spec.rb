require "rails_helper"

# `finished_at IS NULL` does NOT mean a job is running.
#
# A job killed with its process keeps a null finished_at for ever and is moved
# to solid_queue_failed_executions with ProcessPrunedError. All three dead turns
# in this project's history -- 12 November, 21 November and 6 December 2026 --
# are sitting there right now with finished_at null. Anything that reads
# "unfinished" as "running" believes them, which is how the chat page spun for
# twelve minutes over a turn that had died in four.
#
# What marks a job as live is having somewhere to run.
RSpec.describe EditingTurnJob, "telling a live turn from a dead one" do
  let(:revision_id) { 4242 }

  def enqueue(revision: revision_id, placeholder: nil)
    SolidQueue::Job.create!(
      queue_name: "default", class_name: "EditingTurnJob", priority: 0,
      active_job_id: SecureRandom.uuid, scheduled_at: Time.current,
      arguments: { "arguments" => [revision, "make it festive", placeholder, 1] }
    )
  end

  def kill(job)
    job.ready_execution&.destroy
    job.claimed_execution&.destroy
    SolidQueue::FailedExecution.create!(
      job: job,
      error: { exception_class: "SolidQueue::Processes::ProcessPrunedError",
               message: "Process was found dead and pruned" }.to_json
    )
    job.reload
  end

  it "counts a job waiting to be picked up as alive" do
    job = enqueue

    expect(job.ready_execution).to be_present
    expect(described_class.alive?(job)).to be(true)
    expect(described_class.running_for_revision?(revision_id)).to be(true)
  end

  it "counts a job whose process was pruned as dead, despite finished_at being null" do
    job = kill(enqueue)

    expect(job.finished_at).to be_nil
    expect(described_class.alive?(job)).to be(false)
    expect(described_class.running_for_revision?(revision_id)).to be(false)
  end

  it "counts a job claimed by a heartbeating process as alive" do
    job = enqueue
    process = SolidQueue::Process.create!(kind: "Worker", name: "worker-alive", pid: 99, hostname: "spec",
                                          last_heartbeat_at: Time.current)
    job.ready_execution.destroy
    SolidQueue::ClaimedExecution.create!(job: job, process: process)

    expect(described_class.alive?(job.reload)).to be(true)
  end

  # The supervisor does prune these, but only within process_alive_threshold,
  # and waiting five minutes to notice is most of what we are trying to fix.
  it "counts a job claimed by a process that stopped heartbeating as dead" do
    job = enqueue
    process = SolidQueue::Process.create!(
      kind: "Worker", name: "worker-dead", pid: 98, hostname: "spec",
      last_heartbeat_at: (SolidQueue.process_alive_threshold + 1.minute).ago)
    job.ready_execution.destroy
    SolidQueue::ClaimedExecution.create!(job: job, process: process)

    expect(described_class.alive?(job.reload)).to be(false)
  end

  it "ignores jobs belonging to another revision" do
    enqueue(revision: 9999)

    expect(described_class.running_for_revision?(revision_id)).to be(false)
  end

  # A continuation round is enqueued with placeholder_id nil and makes its own
  # message, so matching on a message id would declare a healthy round two
  # dead. The revision is the right granularity.
  it "finds a continuation round, which carries no placeholder id" do
    enqueue(placeholder: nil)

    expect(described_class.running_for_revision?(revision_id)).to be(true)
  end

  it "treats a turn as alive when the queue cannot be asked at all" do
    allow(SolidQueue::Job).to receive(:where).and_raise("the queue tables are gone")

    expect(described_class.running_for_revision?(revision_id)).to be(true)
  end
end
