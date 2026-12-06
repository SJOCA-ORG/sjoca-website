require "rails_helper"

# A PICTURE PUT INTO THE CONVERSATION STAYS THERE.
#
# describe_photo's own comment says "a photograph is sent at most once per
# call", which is true and beside the point: the image block it adds is part of
# the conversation from then on, and the conversation is re-sent on every later
# call in the round. So asking to see the same photograph twice does not show it
# twice -- it carries a second permanent copy of it for the rest of the turn.
#
# On 6 December 2026 a turn held four photographs through fifteen calls and the
# container was killed by the memory limit.
#
# The second ask therefore gets the facts and a pointer back up the page.
# Nothing is ever withheld that has not already been shown, which is what keeps
# the reason describe_photo exists at all: the alt text was written by someone
# else and may be wrong, and only the picture settles it.
RSpec.describe Admin::Tools, "showing a photograph twice" do
  let(:revision) { Revision.tap { build_page }.open_sandbox }
  let(:tools)    { described_class.new(revision) }

  # A genuine PNG -- describe_photo resizes the bytes it is handed, and the
  # model refuses anything a browser could not display. See image_tools_spec.
  let(:png) { Rails.root.join("spec/fixtures/sample.png").binread }

  before { build_asset(human_name: "nicholas-children", bytes: png, alt_text: "Children at a feast") }

  it "sends the picture the first time" do
    expect(tools.call("describe_photo", { "name" => "nicholas-children" })[:screenshots])
      .to be_present
  end

  it "does not send it a second time" do
    tools.call("describe_photo", { "name" => "nicholas-children" })

    expect(tools.call("describe_photo", { "name" => "nicholas-children" })[:screenshots])
      .to be_blank
  end

  it "still hands back everything that is NOT the bytes" do
    tools.call("describe_photo", { "name" => "nicholas-children" })
    again = tools.call("describe_photo", { "name" => "nicholas-children" })

    expect(again[:alt_text]).to eq("Children at a feast")
    expect(again[:name]).to eq("nicholas-children")
    expect(again[:versions]).to eq([1])
  end

  it "says why, so it does not read as a failure or as the photograph being gone" do
    tools.call("describe_photo", { "name" => "nicholas-children" })
    again = tools.call("describe_photo", { "name" => "nicholas-children" })

    expect(again[:already_shown]).to be(true)
    expect(again[:note]).to match(/earlier in this turn/)
  end

  it "counts a different VERSION as a different picture, because it is one" do
    # Several versions of one name can be quite different photographs -- which
    # is the other half of why describe_photo exists.
    # Padded so the bytes differ: a photograph's sha256 is unique per name, and
    # trailing bytes after IEND leave it a PNG that identifies normally.
    build_asset(human_name: "nicholas-children", bytes: png + ("\0" * 16), version: 2,
                alt_text: "A different crop")
    tools.call("describe_photo", { "name" => "nicholas-children", "version" => 1 })

    expect(tools.call("describe_photo", { "name" => "nicholas-children", "version" => 2 })[:screenshots])
      .to be_present
  end

  it "sends it again in a fresh round, where the conversation has no pictures in it" do
    # A new round rebuilds the conversation from the text written down in the
    # database, and no image was ever stored there. So the memory really is
    # released, and the photograph is worth sending again.
    tools.call("describe_photo", { "name" => "nicholas-children" })
    next_round = described_class.new(revision)

    expect(next_round.call("describe_photo", { "name" => "nicholas-children" })[:screenshots])
      .to be_present
  end
end
