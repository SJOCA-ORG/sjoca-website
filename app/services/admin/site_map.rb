module Admin
  # What this site is made of, right now, in one page of text — handed to the
  # model every turn whether it asks or not.
  #
  # WHY THIS EXISTS. On 21 November 2026 the admin was asked to put up a notice
  # that Vespers was cancelled. It took 48 steps, of which 8 were peek_data, 6
  # were find_script and 5 were get_template: it was not confused, it was
  # looking the site up from nothing, because tool results are discarded
  # between turns (see Editor#history) and a new draft starts a new
  # conversation. Every one of those 48 steps is a separate API request that
  # re-sends the whole conversation, so hunting is the single most expensive
  # thing it can do.
  #
  # This is the admin's CLAUDE.md. Claude Code does not have this problem
  # because CLAUDE.md is injected into every turn whether it is asked for or
  # not; nothing else about the two situations is different.
  #
  # DERIVED, NEVER MAINTAINED. Measured from the revision being edited each
  # turn, like CssConventions beside it, so it cannot describe a site that no
  # longer exists. A hand-written site map would be wrong within a week and
  # confidently wrong, which is worse than absent.
  #
  # It is a map, not the territory: names, counts and shapes, so the model
  # knows WHAT exists and which tool to reach for. get_page, get_template,
  # get_styles and peek_data remain the way to see inside any of it.
  class SiteMap
    # Everything here is cheap except the JavaScript, and that is one row.
    def self.call(revision) = new(revision).to_s

    def initialize(revision) = @revision = revision

    def to_s
      sections = [pages, templates, promises, data_sources, script, library, settings]
                 .compact_blank

      <<~MAP
        WHAT THIS SITE IS MADE OF TODAY — measured from the draft you are editing,
        every turn, so you do not have to go looking for it.

        This tells you what EXISTS and what it is called. To see inside any of it:
        get_page for a page's real ids and order, get_template for a template's
        Liquid, get_styles for the stylesheet, find_script for the JavaScript,
        peek_data for the shape of a feed.

        #{sections.join("\n\n")}
      MAP
    end

    private

    attr_reader :revision

    # Home first, then by slug. NOT by `position`, which is the order within one
    # level of the menu and reads as shuffled when every level is printed
    # together -- the first version of this listed our-story, home, leadership,
    # about-us, which tells a reader nothing about how the site is arranged.
    # Sorting by slug puts each parent immediately above its children.
    def pages
      ordered = revision.pages.sort_by { |p| p.slug == "home" ? "" : p.slug }
      rows = ordered.map do |p|
        notes = []
        notes << "own template #{p.layout}" unless p.layout.to_s.in?(["", "page"])
        notes << "for #{p.dated_on.strftime('%-d %b %Y')}" if p.dated_on
        notes << "NOT on the website" unless p.on_website
        notes << "not in the menu" unless p.show_in_nav
        blocks = p.sections.sum { |s| s.blocks.size }
        "  /#{p.slug} — #{pluralise(p.sections.size, 'band')}, " \
          "#{pluralise(blocks, 'block')}#{" — #{notes.join(', ')}" if notes.any?}"
      end
      return nil if rows.empty?

      "PAGES\n#{rows.join("\n")}"
    end

    def pluralise(n, word) = "#{n} #{word}#{'s' unless n == 1}"

    # Grouped by prefix, because the useful question is "is there a block kind
    # for this already" and a flat alphabetical list buries the answer.
    def templates
      names = revision.templates.order(:name).pluck(:name)
      return nil if names.empty?

      grouped = names.group_by { |n|
        n.include?("/") ? "#{n.split('/').first}/" : "whole-page and shared" }
      lines = grouped.map { |prefix, list|
        "  #{prefix}: #{list.map { |n| n.split('/').last }.sort.join(', ')}" }
      "TEMPLATES (Liquid, stored as rows — call liquid_guide before writing any)\n" +
        lines.join("\n")
    end

    # The summary only. The script and the intent are what list_promises is
    # for; what belongs here is the fact that the promise exists at all, so a
    # change that would break one is recognised before it is made.
    def promises
      rows = revision.promises.map { |p| "  #{p.id} — #{p.summary}" }
      return "STANDING PROMISES: none yet." if rows.empty?

      "STANDING PROMISES — these must still hold after anything you do\n#{rows.join("\n")}"
    end

    def data_sources
      rows = revision.data_sources.order(:name).map { |d|
        "  #{d.name} — {{ site.data.#{d.name.tr('-', '_')}.json_tag }}, " \
        "refreshed every #{d.refresh_minutes} min" \
        "#{" — #{d.note.to_s.squish.truncate(200)}" if d.note.present?}" }
      return "OUTSIDE DATA: none set up. add_data_source adds one." if rows.empty?

      "OUTSIDE DATA (fetched by the server, written into the page as JSON)\n#{rows.join("\n")}"
    end

    # An outline, not the file. find_script was called six times in one turn
    # looking for something that was already there; a list of what is defined
    # and what it hangs off answers that in no steps at all.
    def script
      js = ThemeAsset.js_for(revision)
      return "JAVASCRIPT: none yet." if js.blank?

      defined = js.scan(/^\s*(?:function\s+([A-Za-z_$][\w$]*)|(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:function|\([^)]*\)\s*=>|async))/)
                  .flatten.compact.uniq
      # A fragment, not an id: getElementById("data-" + name) scans as "data-".
      ids = js.scan(/getElementById\(\s*["']([^"']+)["']\s*\)/).flatten.uniq
               .grep_v(/[-_]\z/)
      selectors = js.scan(/querySelector(?:All)?\(\s*["']([^"']+)["']/).flatten.uniq

      lines = ["  #{(js.bytesize / 1024.0).round(1)}KB, #{js.lines.count} lines"]
      lines << "  defines: #{defined.first(30).join(', ')}" if defined.any?
      lines << "  reads element ids: #{ids.first(25).join(', ')}" if ids.any?
      lines << "  selects: #{selectors.first(20).join(', ')}" if selectors.any?
      "JAVASCRIPT (one row, site.js — find_script to read it, edit_script to change it)\n" +
        lines.join("\n")
    end

    # Names only, and never the bytes: Photo.listing exists precisely because
    # loading 200 rows to print 200 names once pulled 147MB across the Atlantic.
    def library
      total = Photo.published.count
      return nil if total.zero?

      recent = Photo.recently_uploaded.listing.limit(8).map { |p| "#{p.human_name} v#{p.version}" }
      lines = ["  #{total} photographs. list_photos to search them, describe_photo to SEE one."]
      if recent.any?
        lines << "  uploaded in the last couple of hours: #{recent.join(', ')} " \
                 "— these names are provisional and want renaming."
      end
      "PHOTO LIBRARY\n#{lines.join("\n")}"
    end

    def settings
      rows = revision.site_settings.order(:key).map { |s| "#{s.key}=#{s.value}" }
      return nil if rows.empty?

      "THE PARISH'S OWN FACTS (templates read these as {{ site.settings.<key> }})\n  " +
        rows.join(" · ")
    end
  end
end
