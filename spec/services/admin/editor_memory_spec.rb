require "rails_helper"

# YIELDING INSTEAD OF BEING KILLED.
#
# 6 December 2026: a turn ran 29 steps and 15 API calls against draft 73, held
# four photographs in the conversation throughout, and the container was killed
# by Render's 2GB limit at 461 seconds. The person was told "I was interrupted
# part way through" and the rest of their request was gone.
#
# Nothing in the application had any idea it was close. The continuation
# machinery to survive it already existed -- it is how running out of steps is
# handled -- and the reason a new round is genuinely cheaper is that `history`
# rebuilds the conversation from the text in the database, where no photograph
# and no screenshot has ever been stored.
RSpec.describe Admin::Editor, "under memory pressure" do
  let(:revision) { Revision.tap { build_page }.open_sandbox }
  let(:client)   { instance_double(Anthropic::Client) }
  let(:editor)   { described_class.new(revision, client: client) }

  # A model that keeps calling tools, so only the loop can end the round.
  def working_forever
    { "content" => [{ "type" => "tool_use", "id" => "t1", "name" => "add_styles",
                      "input" => { "css" => ".x { color: red }" } }], "usage" => {} }
  end

  before do
    allow(client).to receive(:call).and_return(working_forever)
    allow(editor).to receive(:memory_limit_mb).and_return(2048)
  end

  it "ends the round early and carries on, rather than waiting to be killed" do
    allow(editor).to receive(:memory_used_mb).and_return(1_800)

    result = editor.call("do something with photographs")

    expect(result.unfinished).to be(true)
    expect(result.reply).to include("Carrying on")
  end

  it "says what it got done, so nothing is lost at the seam" do
    allow(editor).to receive(:memory_used_mb).and_return(1_800)

    expect(editor.call("do something").reply).to match(/So far:.*CSS/)
  end

  it "stops after ONE tool call, not after thirty" do
    allow(editor).to receive(:memory_used_mb).and_return(1_800)

    expect(editor.call("do something").tool_calls.count { |t| t["name"] }).to eq(1)
  end

  it "always takes at least one step, rather than yielding having done nothing" do
    # Over the threshold from the very first step, before any tool call. Without
    # the guard the round would end here having made no API call and achieved
    # nothing, and the next round would do the same -- four rounds spent getting
    # nowhere and a person told "carrying on" three times for no reason.
    allow(editor).to receive(:memory_used_mb).and_return(1_900)
    calls = 0
    allow(client).to receive(:call) { calls += 1; working_forever }

    result = editor.call("do something")

    expect(calls).to eq(1)
    expect(result.tool_calls.count { |t| t["name"] }).to eq(1)
    expect(result.reply).to include("So far")
  end

  it "does not yield on the last round, where being killed and stopping are the same" do
    allow(editor).to receive(:memory_used_mb).and_return(1_800)

    result = editor.call("do something", round: EditingTurnJob::MAX_ROUNDS)

    expect(result.unfinished).to be_falsey
    expect(result.reply).to include("as far as I can take this")
  end

  it "runs the whole round when there is memory to spare" do
    allow(editor).to receive(:memory_used_mb).and_return(400)

    expect(editor.call("do something").tool_calls.count { |t| t["name"] })
      .to eq(described_class::MAX_STEPS)
  end

  it "behaves exactly as before where the figure cannot be read at all" do
    # A Mac has neither cgroup file. nil means "do not know", and not knowing
    # must never change what a turn does.
    allow(editor).to receive(:memory_used_mb).and_return(nil)

    expect(editor.call("do something").tool_calls.count { |t| t["name"] })
      .to eq(described_class::MAX_STEPS)
  end

  it "records the high-water mark on the turn, so a death can be read afterwards" do
    allow(editor).to receive(:memory_used_mb).and_return(300, 900, 450)

    editor.call("do something")

    expect(revision.messages.last.usage["peak_mb"]).to eq(900)
  end

  describe "reading the figure" do
    it "prefers the cgroup, which is what the kill is measured against" do
      # Not this process's RSS: the cgroup counts the headless Chromium that
      # check_appearance starts and the ImageMagick that crops a photograph,
      # and neither of those is in Ruby's RSS.
      plain = described_class.new(revision, client: client)
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with("/sys/fs/cgroup/memory.current").and_return(true)
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with("/sys/fs/cgroup/memory.current")
                                   .and_return("838860800\n")

      expect(plain.send(:memory_used_mb)).to eq(800)
    end

    it "treats an unlimited cgroup as no answer rather than as zero" do
      # memory.max reads "max" when nothing is capped, and "max".to_i is 0 --
      # which as a limit would make every turn yield immediately.
      plain = described_class.new(revision, client: client)
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with("/sys/fs/cgroup/memory.max").and_return(true)
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with("/sys/fs/cgroup/memory.max").and_return("max\n")

      expect(plain.send(:memory_limit_mb)).to eq(described_class::MEMORY_LIMIT_MB)
    end
  end
end
