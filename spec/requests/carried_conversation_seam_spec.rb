require "rails_helper"

# The model is told where the previous draft ended (Admin::Editor::BOUNDARY).
# The person has to be able to see it too: without the line, opening a brand new
# draft shows a conversation already in progress, and a reply that refers to
# something they appear never to have said.
RSpec.describe "The seam in a carried conversation", type: :request do
  let(:live) { test_revision.tap { build_page } }

  # Signed in automatically by the request-spec hook; see spec/support/sign_in.rb.

  it "marks where the previous draft ended" do
    live.messages.create!(role: "user", content: "Said in the earlier draft")
    draft = Revision.open_sandbox
    draft.messages.create!(role: "user", content: "Said in this one")

    get admin_revision_path(draft)

    expect(response.body).to include("Said in the earlier draft")
    expect(response.body).to include("started from")
    expect(response.body).to include('class="msg user carried"')
  end

  it "says nothing when the whole conversation happened in this draft" do
    draft = live && Revision.create!(state: "draft", title: "from nothing")
    draft.messages.create!(role: "user", content: "Only thing said")

    get admin_revision_path(draft)

    expect(response.body).not_to include("started from")
  end
end
