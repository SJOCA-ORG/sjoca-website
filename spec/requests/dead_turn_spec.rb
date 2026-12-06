require "rails_helper"

# A turn whose container is killed by the memory limit cannot report itself:
# no Ruby of ours runs again, so EditingTurnJob's `ensure` never fires and the
# message row says "working" for ever. The chat page believed the row, so it
# animated for the full twelve minutes of LOCK_DURATION before the stranded
# sweep cleared it -- and the sweep wrote no content, so the reply was lost as
# well as the time.
#
# 6 December 2026, measured: the turn died 4m20s in having written 51 lines of
# CSS, cropped a photograph and built three bands. What reached Mitch was an
# empty message, twelve minutes later.
RSpec.describe "A turn nothing is running any more", type: :request do
  let(:revision) { test_revision.tap { build_page } && Revision.open_sandbox }

  def a_turn_in_flight(progress:, age: 5.minutes)
    revision.messages.create!(role: "user", content: "make it festive")
    revision.messages.create!(role: "assistant", state: "working", content: "",
                              progress: progress, created_at: age.ago)
  end

  # The real steps from the turn that died.
  STEPS = [{ "say" => "Now the festive styling." },
           { "name" => "get_styles", "summary" => "looked at get styles", "read" => true },
           { "name" => "add_styles", "summary" => "added 51 lines of CSS for Christmas band" },
           { "name" => "crop_photo", "summary" => "cropped st-nicholas-2026-visit to 2000x170" },
           { "name" => "add_block",  "summary" => "FAILED: no such section", "failed" => true }].freeze

  context "when the queue has nothing for this revision" do
    before { allow(EditingTurnJob).to receive(:running_for_revision?).and_return(false) }

    it "stops saying it is working" do
      a_turn_in_flight(progress: STEPS)

      get status_admin_revision_path(revision)

      expect(response.parsed_body["working"]).to be(false)
    end

    it "hands back what the turn had already done" do
      message = a_turn_in_flight(progress: STEPS)

      get status_admin_revision_path(revision)

      expect(message.reload.state).to eq("done")
      expect(message.content).to include("interrupted part way through")
      expect(message.content).to include("added 51 lines of CSS")
      expect(message.content).to include("cropped st-nicholas-2026-visit")
    end

    # Narration is not work, a read changed nothing, and a failure is not an
    # achievement. Reporting them would overstate what survived.
    it "reports only the steps that changed something" do
      message = a_turn_in_flight(progress: STEPS)

      get status_admin_revision_path(revision)

      expect(message.reload.content).not_to include("festive styling")
      expect(message.content).not_to include("looked at get styles")
      expect(message.content).not_to include("no such section")
    end

    it "says so plainly when it died before doing anything" do
      message = a_turn_in_flight(progress: [])

      get status_admin_revision_path(revision)

      expect(message.reload.content).to eq(
        "I was interrupted before I could do anything. Nothing was changed.")
    end

    # The row is created BEFORE the job is enqueued. Declaring that dead would
    # close a turn that is about to start.
    it "leaves a brand new turn alone" do
      message = a_turn_in_flight(progress: [], age: 2.seconds)

      get status_admin_revision_path(revision)

      expect(response.parsed_body["working"]).to be(true)
      expect(message.reload.state).to eq("working")
    end
  end

  it "does not touch a turn the queue is still running" do
    allow(EditingTurnJob).to receive(:running_for_revision?).and_return(true)
    message = a_turn_in_flight(progress: STEPS)

    get status_admin_revision_path(revision)

    expect(response.parsed_body["working"]).to be(true)
    expect(message.reload.state).to eq("working")
  end

  # Saying "still working" wrongly costs a spinner. Saying "dead" wrongly closes
  # a turn in the middle of editing the site.
  it "assumes the turn is alive if the queue cannot be asked" do
    allow(SolidQueue::Job).to receive(:where).and_raise("the queue tables are gone")
    message = a_turn_in_flight(progress: STEPS)

    get status_admin_revision_path(revision)

    expect(message.reload.state).to eq("working")
  end

  describe "opening the chat page on yesterday's wreckage" do
    it "says what the stranded turn managed, instead of nothing at all" do
      message = a_turn_in_flight(progress: STEPS,
                                 age: EditingTurnJob::LOCK_DURATION + 1.hour)

      get admin_revision_path(revision)

      expect(message.reload.state).to eq("done")
      expect(message.content).to include("added 51 lines of CSS")
    end
  end
end
