require "rails_helper"

# A draft is a sandbox for CONTENT. It was also, without anybody deciding so, a
# sandbox for MEMORY: open_sandbox copied templates, promises, theme assets,
# data sources, settings, pages, sections and blocks, and never the messages.
# Revision 54 carried 200 messages of established context; revision 70, opened
# the next day, had 16, and the admin spent 48 steps rebuilding what it had been
# told the day before.
RSpec.describe "Carrying the conversation into a new draft" do
  let(:live) { test_revision.tap { build_page } }

  def say(revision, role, text, **attrs)
    revision.messages.create!(role: role, content: text, **attrs)
  end

  it "brings what was said in the last draft along with the content" do
    say(live, "user", "Vespers is at six on Saturdays, always.")
    say(live, "assistant", "Noted — six o'clock on Saturdays.")

    draft = Revision.open_sandbox

    expect(draft.messages.map(&:content)).to include(/six on Saturdays/)
    expect(draft.messages.map(&:content)).to include(/Noted/)
  end

  it "marks them as carried, and keeps them in the order they were said" do
    say(live, "user", "First thing", created_at: 2.hours.ago)
    say(live, "assistant", "Second thing", created_at: 1.hour.ago)

    draft = Revision.open_sandbox

    expect(draft.messages.map(&:carried)).to all(be true)
    expect(draft.messages.map(&:content)).to eq(["First thing", "Second thing"])
  end

  # A row still "working" would arrive in the new draft as a turn in flight: a
  # spinner over a job that does not exist. That is the 9 November failure, and
  # it poisoned every turn after it for fourteen hours.
  it "leaves behind a turn that never finished" do
    say(live, "user", "Do the thing")
    say(live, "assistant", "", state: "working")
    say(live, "assistant", "Half way through", state: "stopping")

    draft = Revision.open_sandbox

    expect(draft.messages.map(&:state)).to all(eq("done"))
    expect(draft.messages.map(&:content)).not_to include(/Half way/)
  end

  # Unbounded growth is the real problem and summarising is the real answer.
  # The cap is what stops this change from becoming the next one.
  it "carries the most recent window, not the whole history" do
    stub_const("Revision::CARRY_FORWARD", 4)
    6.times { |i| say(live, i.even? ? "user" : "assistant", "message #{i}",
                      created_at: (10 - i).minutes.ago) }

    draft = Revision.open_sandbox

    expect(draft.messages.count).to eq(4)
    expect(draft.messages.map(&:content)).to eq(["message 2", "message 3",
                                                 "message 4", "message 5"])
  end

  describe "the seam between the two drafts" do
    let(:client) { instance_double(Anthropic::Client) }

    def history_for(revision)
      Admin::Editor.new(revision, client: client).send(:history)
    end

    # Block and section ids are NOT stable across a sandbox -- the rows are
    # duplicated and get new ones -- so "I moved block 20457" is still true
    # about what was decided and false about where it now lives.
    it "tells the model that the ids up there are no longer the ids down here" do
      say(live, "user", "Move the photo to the top")
      say(live, "assistant", "Moved block 20457 to position 0.")
      draft = Revision.open_sandbox
      say(draft, "user", "Now make the heading bigger")

      content = history_for(draft).map { |m| m[:content] }.join("\n")

      expect(content).to include("EARLIER DRAFT")
      expect(content).to match(/have new ids/)
      expect(content).to match(/Names .*did not change/m)
    end

    it "says it once, on the first thing said in the new draft" do
      say(live, "user", "Something earlier")
      draft = Revision.open_sandbox
      say(draft, "user", "Something now")
      say(draft, "assistant", "Done.")
      say(draft, "user", "And another thing")

      expect(history_for(draft).count { |m| m[:content].include?("EARLIER DRAFT") }).to eq(1)
    end

    it "says nothing at all when there is no earlier draft to speak of" do
      draft = live && Revision.create!(state: "draft", title: "from nothing")
      say(draft, "user", "Hello")

      expect(history_for(draft).map { |m| m[:content] }.join).not_to include("EARLIER DRAFT")
    end

    # The API refuses a conversation that opens on a reply, and a window onto
    # the last N messages of an older draft can easily begin mid-exchange.
    it "never opens the conversation on something the admin said" do
      stub_const("Revision::CARRY_FORWARD", 2)
      say(live, "user", "The question", created_at: 3.minutes.ago)
      say(live, "assistant", "The answer", created_at: 2.minutes.ago)
      say(live, "assistant", "And a second answer", created_at: 1.minute.ago)
      draft = Revision.open_sandbox
      say(draft, "user", "Carry on")

      expect(history_for(draft).first[:role]).to eq("user")
    end
  end
end
