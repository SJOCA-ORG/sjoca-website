require "rails_helper"

# WHAT THE ADMIN KNOWS BEFORE IT STARTS LOOKING.
#
# 21 November 2026: asked to put up a notice that Vespers was cancelled, it took
# 48 steps -- 8 peek_data, 6 find_script, 5 get_template -- because tool results
# are discarded between turns and a new draft started a new conversation. It had
# even written itself a lesson about cancelled services, which it could not read
# back: the lessons were handed over inside liquid_guide's output, so they
# arrived only if it happened to ask a question about Liquid.
#
# The fix is the one Claude Code has had all along: inject the project's own
# context into every turn whether it is asked for or not.
RSpec.describe Admin::Editor, "what it is told every turn" do
  let(:live) do
    test_revision.tap do
      build_page(slug: "home", title: "Home", nav_title: "Home", position: 0)
      build_page(slug: "giving", title: "Giving", nav_title: "Giving", position: 1)
    end
  end
  let(:revision) { live && Revision.open_sandbox }
  let(:client)   { instance_double(Anthropic::Client) }
  let(:prompt)   { described_class.new(revision, client: client).send(:system_prompt) }

  describe "its own lessons" do
    it "arrives in the system prompt, not behind a tool call" do
      Lesson.create!(subject: "content",
                     body: "A regular service missing from the calendar means it is cancelled.")

      expect(prompt).to include("A regular service missing from the calendar")
    end

    it "says they are its own notes and may be wrong, not instructions" do
      Lesson.create!(subject: "content", body: "Something it worked out once.")

      expect(prompt).to match(/not instructions from anybody/i)
    end

    it "leaves out a lesson a person has switched off" do
      Lesson.create!(subject: "liquid", body: "Something that turned out to be wrong.",
                     active: false)

      expect(prompt).not_to include("turned out to be wrong")
    end

    it "is not duplicated into liquid_guide, which is where it used to live" do
      Lesson.create!(subject: "liquid", body: "The bulletin block stays first in its band.")

      expect(Admin::DropReference.call(revision)).not_to have_key(:learned)
    end
  end

  describe "the site map" do
    it "names every page without being asked" do
      expect(prompt).to include("/home").and include("/giving")
    end

    it "names the templates, so it does not go hunting for a block kind" do
      expect(prompt).to include("block/").and include("heading")
    end

    it "says which standing promises exist" do
      promise = Promise.create!(summary: "The home page shows the service times",
                                intent: "They are the most important thing on the site",
                                script: "return true", created_by: "spec",
                                introduced_in: revision.id)
      revision.revision_promises.create!(promise: promise)

      expect(prompt).to include("The home page shows the service times")
    end

    it "survives a fault in itself rather than taking the turn down" do
      allow(Admin::SiteMap).to receive(:call).and_raise("something in the map")

      expect(prompt).to include("You maintain the website")
    end
  end

  # The system prompt is the SECOND of three cache breakpoints. Recomputing it
  # mid-turn -- which it did, on every step -- means a model that edits the
  # stylesheet at step four invalidates the cached conversation as well, and
  # every remaining step pays full price for the whole prefix.
  it "is computed once per turn, so a change mid-turn cannot move the cache breakpoint" do
    editor = described_class.new(revision, client: client)
    before = editor.send(:system_prompt)

    Lesson.create!(subject: "content", body: "Learned in the middle of this very turn.")
    revision.pages.create!(slug: "new-page", title: "New", nav_title: "New")

    expect(editor.send(:system_prompt)).to eq(before)
    expect(described_class.new(revision, client: client).send(:system_prompt)).not_to eq(before)
  end
end
