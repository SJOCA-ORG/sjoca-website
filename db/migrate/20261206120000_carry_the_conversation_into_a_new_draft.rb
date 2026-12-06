# A draft is a sandbox for CONTENT. It was also, accidentally, a sandbox for
# MEMORY: `Revision.open_sandbox` copies templates, promises, theme assets, data
# sources, settings, pages, sections and blocks, and never copied the messages.
# Revision 54 carried 200 messages of established context; revision 70, opened
# the next day, had 16. Everything the admin had been told went with the old
# draft, which is why it kept rediscovering the site from nothing.
#
# `carried` marks a message that happened in an EARLIER draft. It matters
# because block and section ids are not stable across a sandbox -- the rows are
# duplicated and get new ids -- so a sentence like "I updated block 20457" is
# still true about what was decided and false about where it lives now. The
# conversation is shown to the model with a line saying exactly that at the
# boundary; see Admin::Editor#history.
class CarryTheConversationIntoANewDraft < ActiveRecord::Migration[8.1]
  def change
    add_column :revision_messages, :carried, :boolean, default: false, null: false
  end
end
