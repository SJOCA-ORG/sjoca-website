# Open items

Running list of things deferred, with enough context to pick up cold.
Newest decisions at the top of each section.

---

## FIRST PRIORITY — the admin forgets, and that is why it is slow

21 November 2026. Mitch: *"It's gone from being very functional and useable to
almost unuseable. Why?"* Nothing else in this file matters until this is fixed,
because this is the capability the whole project rests on: if he cannot keep the
site updated through the conversation, Phase 2 has not actually been delivered.

### The measurement, which settles what kind of problem this is

Per turn, the admin receives:

```
tool schemas       68 tools   ~8,338 tokens
system prompt                 ~3,457 tokens
─────────────────────────────────────────────
fixed scaffolding            ~11,800 tokens

conversation (rev 70, 16 msgs) ~3,000 tokens
lessons (7,019 bytes)          ~1,900 tokens   ← ONLY if it calls liquid_guide
```

**Roughly 80% of what it reads is generic machinery and 20% is anything about
this parish — and the 20% is the optional part.** It is not suffering from
information overload. It is overloaded with generic surface and starved of
specific history, which is why it can take 48 steps and still not know
something it was told a fortnight ago.

### The incident that proves it

21 November. Vespers was cancelled; it was not in ChurchTrac. Mitch: *"You are
supposed to notice when any regularly scheduled worship events are NOT in the
calendar."*

It did notice. Step 10, verbatim: *"the calendar has the 10:00 Liturgy but no
6:00pm Vespers tonight."* What it could not do was recall the mechanism —
**because there was none.** It built the whole thing from nothing in 48 steps:
a `block/service-watch` template, a band, a block, 152 lines of JavaScript, 49
lines of CSS, promise 12, and lesson 15.

**Lesson 15 was written at 22:46 that night, by that very turn.** No lesson
about cancelled services existed before it. So the behaviour Mitch remembered
was never durable — it lived in a conversation that a new draft discarded.

Inside those 48 steps: **8 × `peek_data`, 6 × `find_script`, 5 × `get_template`.**
That is not confusion. With tool results discarded between turns it was the only
way to find out, and 48 steps is past `MAX_STEPS = 30`, so it ran a second round
and re-sent the whole conversation again. The turn after it died 67 seconds in.

### Why Claude Code does not have this problem

Worth stating plainly, because the fix is to copy it: **`CLAUDE.md` is injected
into every Claude Code turn whether it asks or not.** That is the whole
difference. Mitch's own global rule — keep a durable context file in the repo,
because agent memory does not travel — is exactly what the admin was never
given.

| | Claude Code | The admin |
|---|---|---|
| Project knowledge | `CLAUDE.md`, injected every turn | 7KB of `lessons`, behind an optional tool call |
| What the site looks like now | read once, stays read | re-discovered from scratch every turn |
| Tool results across turns | kept for the session | **discarded** (`editor.rb:668`) |
| Running out of room | summarised | dropped — new draft, new conversation |
| A note that proves wrong | rewritten, old one marked wrong | 14 lessons, **none ever retired**, 11 and 12 contradict |
| Tools to choose between | ~15 | 68 |

Revision 54 carried **200 messages**; revision 70 has 16. `open_sandbox`
(`revision.rb:47`) copies templates, promises, theme assets, data sources, site
settings, pages, sections and blocks into a new draft. It does not copy the
messages.

### The work, in order

**Tier 1 — DONE, 6 December 2026.** All three, with specs.

- [x] **The lessons are in the system prompt** (`Editor#learned_so_far`). They
      are introduced as its own notes, which may be wrong and should be
      corrected rather than obeyed — they have never been reviewed by anybody.
      Removed from `liquid_guide`'s output at the same time, so there is one
      copy and not two.
- [x] **A site map goes out every turn** (`Admin::SiteMap`, ~1,160 tokens):
      every page with its band and block counts, which pages have a template of
      their own and which are off the website, the templates grouped by prefix,
      the standing promises, the data sources with their Liquid tag and refresh
      interval, an outline of what `site.js` defines and selects, the size of
      the photo library, and the parish's own settings. **Measured, never
      maintained** — read off the revision being edited, like `CssConventions`
      beside it, so it cannot describe a site that no longer exists.
- [x] **The conversation travels into a new draft** (`Revision.carry_conversation`,
      called from `open_sandbox`). The last 80 finished messages, in order,
      flagged `carried`. The chat page shows a seam line and fades them; the
      model is told at the seam that **names survived a sandbox and ids did
      not**, because blocks and sections are duplicated and get new ids.

What it cost and what it bought, measured on the real site:

```
system prompt   3,801 → 5,751 tokens   (production, with 15 lessons, ~6,900)
  of which        lessons   788   ← was reachable only through liquid_guide
                  site map 1,160   ← was not reachable at all
a question that needed three facts about the site:
  3 tool calls, 22s, 59,889 cache_read — and the answers were right
```

Two bugs fell out of doing it, both older than this work:

- **`system_prompt` was recomputed on every step of the loop.** It is the
  SECOND of three cache breakpoints, so a turn that edited the stylesheet at
  step four threw away the cached conversation as well, and every remaining
  step paid full price for the whole prefix. It is computed once per turn now.
- **`has_many :messages` carries `order(:created_at)`,** which is applied first
  and wins. `order(created_at: :desc).limit(80)` therefore handed back the
  OLDEST eighty messages. `reorder` fixes it. Anything else chaining `order`
  onto that association is wrong in the same way.

Tier 2 is now the next thing, and the tool surface is the biggest single item
left: 68 definitions is ~8,600 tokens, which is still more than everything
specific to this parish put together.

**Tier 2 — the actual fix.**

- [ ] **Compact, do not discard.** When the conversation gets long, summarise it
      into a standing "what we have established about this site" document. This
      is the mechanism that keeps Claude Code useful across months.
- [ ] **Curate the lessons.** 14 rows, none retired, two contradicting. An
      append-only pile of notes degrades into noise; a maintained document does
      not. Needs a human in the loop. See the mechanisms-menu entry below.
- [ ] **Shrink the tool surface.** Five separate styles tools; twelve image
      operations. 68 → ~30 would halve the scaffolding and the decision load.

**Tier 3 — already recorded below, now urgent rather than nice.**

- [ ] The planning turn. It would have caught 21 November's duplicate notice —
      it would have had to say "there is already a watch at the foot saying
      Vespers is cancelled; do you want a second one at the top?"
- [ ] A dead turn should say so instead of spinning.

### The counter-intuitive part, so nobody "optimises" it back

Tier 1 makes every request bigger, which looks like it should cost more. It will
not. **48 steps is 48 separate API requests, each re-sending the whole
conversation.** With caching a stable prefix is nearly free; an extra tool call
never is. Knowledge up front buys fewer steps, and fewer steps is the dominant
lever on cost, on wall-clock, and on the container deaths — a short turn does
not live long enough to be killed.

---

## PROVEN: the container is killed by the 2GB memory limit

6 December 2026. Render reported **"exceeded memory limit"**. Four occurrences
— 12 Nov (×3), 21 Nov, 6 Dec — and until now the cause was only ever inferred.
It is settled: not a Ruby fault, not Chrome being killed inside a healthy
container. The container is over 2GB and is killed.

The 6 December turn, measured from the database:

```
19:29:26  turn starts (message 485, draft 72)
19:33:46  last heartbeat — "Process was found dead and pruned"
19:34:13  all four Solid Queue processes start fresh = new container
19:41:27  the LOCK_DURATION sweep marks the message done, with NO content
```

**260 seconds of work; 721 seconds of spinner.** The turn had written 51 lines
of CSS, changed the palette, cropped a photograph and built three bands, and
what reached Mitch was an empty message twelve minutes later. `job 1295` is in
`solid_queue_failed_executions` with `ProcessPrunedError`.

### Where 2GB was going, and what was done about it

Four changes, all free, all in one deploy. Not guesses — each is a thing nobody
had ever decided:

- [x] **`config/queue.yml` threads 2 → 1.** Solid Queue ran two worker threads
      inside Puma, so **two editing turns could run at once**, each able to hold
      four photographs as base64 in a conversation it re-serialises on every
      one of up to thirty API calls, each able to shell out to ImageMagick and
      launch Chromium. **Nobody chose 2; it was the default.** The parish has
      one editor.

      *Corrected after the deploy:* this is NOT multiplied by `WEB_CONCURRENCY`.
      `plugin :solid_queue` runs once from the Puma **master**, so there is one
      supervisor and one worker process however many web workers exist — the
      process table shows a single `Worker` row whose `pool_size` matches this
      file. The first write-up said four concurrent turns; it was two. Puma's
      workers cost a full copy of the app each, which is its own good reason to
      run one, but they do not multiply the turns.
- [x] **`WEB_CONCURRENCY` pinned in `render.yaml`.** It said 2. It was
      changed to 1 **by hand in the dashboard** on 12 November — and that
      variable has no `sync: false`, so the blueprint owns it and a re-sync puts
      it back silently. The 6 December kill came eighteen minutes after a
      deploy. Whether or not that is what did it, **a setting that can be
      reverted by deploying is not a setting.**

      ***And 1 was the wrong number — it turned the job queue off.*** Pinning it
      to 1 was the fix above; it is now **0**, and 1 is refused by a guard in
      `config/puma.rb`. See the next section, which is the whole story.
- [x] **jemalloc.** The image is `ruby:3.4.7-slim` on plain glibc malloc, whose
      free-page retention makes RSS ratchet upwards across a long turn and never
      come back down. Usually a fifth to two-fifths off a Rails process.
      Two traps handled: the path is resolved by a **build-time glob into a
      symlink**, because a wrong `LD_PRELOAD` is silent and would be
      indistinguishable from jemalloc not helping; and it is **cleared for the
      browser** (`tools.rb`, `promise_runner.rb`), because Chromium brings its
      own allocator and a sandbox, and the editor losing its eyes is not worth
      risking for a saving the browser does not need.
      `config/initializers/malloc.rb` prints which allocator is actually live.
- [x] **A dead turn now says so within 45 seconds**, instead of animating for
      twelve minutes. `#status` read "working" off the message row, and the row
      says whatever the last process wrote — which after a memory kill is
      "working", for ever. It now asks the queue, and `finished_at IS NULL` is
      explicitly **not** the test: all three dead jobs have a null `finished_at`
      and sit in `failed_executions`. A job is live only if it has somewhere to
      run — ready, scheduled, blocked, or claimed by a process still
      heartbeating.

      Matched **per revision, not per message**, because a continuation round
      is enqueued with `placeholder_id` nil and makes its own placeholder, so
      matching on a message id would declare a healthy round two dead. There is
      a 45-second grace period, because the message row is written before the
      job is enqueued. If the queue cannot be asked at all, the answer is
      "alive": a wrong spinner costs patience, a wrong death closes a turn in
      the middle of editing the site.

      And the reply is **recovered**: `progress` is written after every tool
      call, so the work survives even though the turn cannot report it.
      `RevisionMessage#close_as_interrupted!` is now the one copy of that
      wording, shared by the job's `ensure` and by both places the web app
      discovers wreckage. `#show` previously swept with
      `update_all(state: "done")` and wrote **no content** — that is why 6
      December came back blank.

### WEB_CONCURRENCY=1 silently turns the job queue off (6 December 2026)

**Fixed.** `WEB_CONCURRENCY` is **0** — single mode — and `config/puma.rb`
refuses to boot on 1. Written down because the failure is invisible and the
cause is in neither file.

Puma preloads the Rails app in the master **only when there is more than one
worker** — `puma-8.0.2/lib/puma/configuration.rb:499`:

```ruby
@_options.default_options[:preload_app] = !@_options[:prune_bundler] &&
  (@_options[:workers] > 1) && Puma.forkable?
```

And `plugin :solid_queue` runs **in the master**. So:

| `WEB_CONCURRENCY` | master | the queue |
|---|---|---|
| 2 | has Rails (preloaded) | starts |
| **1** | **bare Puma, no Rails** | **dies at boot** |
| 0 (single mode) | is the app | starts |

At 1, the plugin forks, calls `SolidQueue::Supervisor.start`, and raises
`uninitialized constant SolidQueue`
(`solid_queue-1.7.0/lib/puma/plugin/solid_queue.rb:81`). Its monitor thread dies
in the same breath on `solid_queue_pid.present?` — `NoMethodError: undefined
method 'present?' for nil`, because ActiveSupport is not loaded either
(`…/solid_queue.rb:123`).

**Nothing announces any of this.** Puma serves the site perfectly, `/up` returns
200, and the admin simply never answers: every editing turn is enqueued and
waits behind a queue that does not exist. On 6 December it was dead for ninety
minutes before anyone understood why.

**0, not 2.** Single mode runs one Ruby process instead of a master and a
worker, so it holds one copy of the app rather than two — a larger memory saving
than the change that caused this, which was the point of that change. Puma says
so itself at boot: *"Running Puma in cluster mode with a single worker is often
a misconfiguration. Consider running Puma in single-mode (workers = 0) in order
to reduce memory overhead."* Verified locally: `bin/rails server` is single mode
and registers Supervisor, Worker and Dispatcher normally.

**Two things worth keeping from this.**

1. **The gem has a watchdog, and it is not enough.** The monitor thread exists
   to kill Puma when the queue fork dies, so that Render restarts the service.
   But it only asks whether the child has *exited*, via
   `Process.waitpid(pid, WNOHANG)` — a supervisor that is still a live process
   and has merely stopped heartbeating is invisible to it. That is the shape of
   the 6 December death, and it is the argument for moving the queue to its own
   Render service rather than relying on this.
2. **`/up` is a lie about the queue.** The health check observes Puma only, so a
   dead queue shows green. Any watchdog worth having must read
   `solid_queue_processes.last_heartbeat_at`, not the health check.

### A round that yields instead of being killed (6 December 2026)

**Done.** Three changes, and one proposed change deliberately NOT made.

- [x] **A turn stops and carries on when the container gets close to its
      limit.** `Admin::Editor` reads `/sys/fs/cgroup/memory.current` between
      steps — the figure the kill is actually measured against, not Ruby's RSS,
      because the cgroup counts the headless Chromium `check_appearance` starts
      and the ImageMagick that crops a photograph. Over 70% of
      `/sys/fs/cgroup/memory.max` it ends the round and lets
      `EditingTurnJob#continue` start the next one.

      **Why a new round is genuinely cheaper, and not just a restart:**
      `Editor#history` rebuilds the conversation from the text stored in
      `revision_messages`, and no image was ever stored there. So a fresh round
      begins with every photograph and every screenshot gone. The continuation
      machinery already existed for running out of steps, including the
      "Carrying on." the person reads; this is the same exit for a different
      reason.

      Two guards: never yield before a single tool call has run (four rounds
      achieving nothing is worse than one round killed), and never on the last
      round (where being killed and stopping report the same thing, and
      stopping at least reports).

- [x] **Each photograph is sent to the model once per round.**
      `describe_photo`'s comment claimed "a photograph is sent at most once per
      call", which is true and beside the point: the image block stays in the
      conversation and is re-sent on every later call. Asking twice does not
      show it twice, it carries a second permanent copy. The second ask now
      gets the facts, `already_shown: true`, and a pointer back up. Nothing is
      withheld that has not been shown, so the reason the tool exists survives
      — alt text written by someone else can be wrong, and only the picture
      settles it. A different VERSION counts as a different picture, because it
      is one.

- [x] **The high-water mark is recorded on every turn** as `usage.peak_mb`, so
      the next death can be read rather than guessed at. `Admin::Cost` reads
      named keys, so an extra one is free.

- [ ] **NOT done: shedding images from the conversation mid-round.** This was
      proposed and is a bad trade as stated. Rewriting an earlier message
      invalidates the prompt cache from that point on, and every later call in
      the round then re-pays full price for the whole prefix. Message 504 read
      589,181 cached tokens; at Opus rates, throwing that away to reclaim a few
      megabytes of base64 is the wrong direction. Shedding at a ROUND boundary
      costs nothing, because the cache is rebuilt there anyway — which is
      exactly what the yield above does.

      **And the premise is unproven.** Four photographs are perhaps 6MB of
      base64 against a 2GB limit. The cgroup also counts Chromium (300–600MB
      per launch) and ImageMagick working on 32MB originals, and those are the
      far likelier culprits. `peak_mb` is in place to settle it with a
      measurement rather than another guess. Do not shed images mid-round until
      the numbers say images are the problem.

### If it still dies

In order, and both cost money, so they are the parish's decision:

- [ ] **2GB → 4GB** (`plan: standard` → `pro`). One line.
- [ ] **Solid Queue in its own worker service.** `config/puma.rb:42` says a
      second service would be "cost and complexity for nothing", and that was
      right *about throughput* — the parish runs a handful of jobs an hour. It
      is wrong *about memory*: sharing a process with the web server means an
      editing turn can take **www.sjoca.org** down with it, which is what
      happened three times on 12 November for about seven minutes of public
      downtime. The reason the decision was made is not the reason it now fails.

### Still not done, and cheaper than either

- [ ] **Stop base64 photographs accumulating in the conversation.** Four
      `describe_photo` calls keep four images in the request for the whole
      turn, re-serialised on every call. Replacing a seen image with a text
      placeholder on later steps would cut both memory and tokens. The cost is
      that the model can no longer re-examine a photograph it has already
      looked at, so this needs thought rather than just doing.
- [ ] **`Photo.newest` selects every column, bytes included.** `Photo.listing`
      exists precisely for this and `metadata_version` was added after the 9
      November kill, but `newest` is still used by `tag_photo`,
      `add_photo_version` and `describe_photo`. Audit the call sites.

---

## `bin/rails db:migrate` runs against the WRONG database on this laptop

6 December 2026, found by doing it. There are three local databases:

| database | what it is |
|---|---|
| `sjoca_main_development` | **this project.** Matches the repo. Real content, 273 photographs. What the dev server is started against. |
| `sjoca_development` | what `config/database.yml` calls development — and it has **drifted**: `revisions.organization_id NOT NULL`, no `calendar_events`. A multi-tenant schema, so almost certainly SayourSite work that was never committed. |
| `sjoca_test` | maintained from `db/schema.rb` by `rails_helper`. Fine. |

So a bare `bin/rails db:migrate` migrates `sjoca_development` **and then dumps
that database over `db/schema.rb`** — a 143-line diff deleting `calendar_events`,
`calendar_syncs`, `class_recordings` and adding `organization_id`. It is silent,
and the next person to load the test database from schema.rb gets a schema this
project cannot run against.

**Always pass the database:**

```bash
DATABASE_URL=postgres:///sjoca_main_development bin/rails db:migrate
```

And check `git diff db/schema.rb` after any migration. It should be two lines:
the version, and the column.

Two things to decide, neither of them urgent:

- [ ] What is `sjoca_development` and does anything still need it? If it is an
      abandoned multi-tenant experiment, drop it. If it is the start of
      SayourSite, it belongs in SayourSite's own repo and database.
- [ ] Point `config/database.yml`'s development entry at the database this
      project actually uses, so the documented command in `CLAUDE.md` is the
      safe one. Not done unilaterally: it changes the default for every
      contributor, and the answer depends on the question above.

---

## Before the AGM (15 November 2026)

- [x] **The container runs out of memory and Render restarts it, taking the
      parish site down with it.** 11 and 12 November, **three times in one
      afternoon**, every one of them with Chrome running for
      `check_appearance`. Mitigated 12 November by setting `WEB_CONCURRENCY=1`;
      left open because the fix is not yet proven and the software half of it is
      not done. See "What was actually changed" below.

      **This is not only an editing problem, which is how it was first written
      up here.** When the container goes, nothing serves -- the admin, and
      `www.sjoca.org` with it. The 12 November restarts left roughly **two and a
      half minutes of public downtime each, about seven minutes in the
      afternoon**, four days before the AGM, while council members had every
      reason to be clicking around the new site. The editing turn that dies is
      the symptom you notice; the parish seeing a 502 is the one that matters.

      What 12 November looked like in the database. Message 427 asked for three
      words to be removed from the AGM agenda:

      ```
      17:28:23  job 733 created, claimed by worker process 266
      17:28:25  process 266 writes its last heartbeat
      17:28:33  update_block lands -- the three words are gone
                view_page, then check_appearance
      17:30:49  FOUR BRAND NEW queue processes register (267-270)
      17:33:25  the new supervisor prunes 266, job 733 fails
                ProcessPrunedError, semaphore released
      ```

      **The supervisor, dispatcher, scheduler and worker all stopped
      heartbeating within two seconds of each other and were replaced
      wholesale.** That is not Chrome being killed inside a healthy container
      and it is not a slow tool; it is the container itself going away and Render
      starting a new one. Nothing was deployed, so a deploy did not cause it.

      Why 2GB is not enough: `WEB_CONCURRENCY=2` on `plan: standard`, so the
      service runs a Puma master, two web workers, and -- because Solid Queue
      runs inside Puma (`config/puma.rb:43`) -- a supervisor fork, a dispatcher,
      a scheduler and a worker. Six or seven Ruby processes before any work
      happens. `check_appearance` then launches real Chrome, forces every image
      on the page to load, and screenshots the whole page at 390px and 1280px
      with `captureBeyondViewport` (`script/visual_check.mjs:330`) -- so the full
      bitmap of a 3,000px page exists in memory twice. Same shape as the 9
      November OOM, which `Photo.metadata_version` was written to fix.

      **The cost does not scale with the size of the edit.** Removing three words
      is one `update_block` and about a second. The screenshot pass after it is
      identical whether three words changed or thirty paragraphs did, and the
      editor runs it after every visible change -- so the cheapest possible edit
      still carries the most expensive tool in the box.

      **The third one, 19:18, is the most useful of the three**, because it
      shows what the software defect costs even when the memory holds out long
      enough. Revision 68, asked for a verse-number toggle on the daily
      lectionary page. The turn ran twenty-two steps, wrote `site.css` at
      19:20:08 and `site.js` at 19:20:19 -- 68 lines, cookie and all -- ran
      `check_appearance` twice so it could press its own button, ran
      `check_promises`, and **composed its closing reply**. The container died
      about thirty seconds later.

      Every byte of that work survived, because it had been committed as it
      went. The reply did not: it was sitting in `progress` as a `say` entry and
      was never copied into `content`, so the page had a finished turn with an
      empty answer and showed a spinner. Pressing Stop then discarded it for
      good. **The answer existed in the database the whole time and the only
      copy reached the user by being read out of `progress` by hand.** Three
      browser launches in one turn is also the plainest statement of where the
      memory goes.

      Three mitigations, cheapest first:

      1. Say "no need to check the appearance" in the request. Works today,
         costs nothing, and for a text correction the check was never worth it.
      2. **`WEB_CONCURRENCY=1`.** One web worker is ample for parish traffic and
         it gives back roughly 400MB -- the difference between Chrome fitting and
         not. Settable in the Render dashboard, which means no commit, no deploy
         from `main`, and a restart at a moment of your choosing. Reversible.
         This is the recommended one.
      3. A bigger instance. Real money and a council conversation; do not reach
         for it before trying 2.

      **What was actually changed.** Mitch set `WEB_CONCURRENCY=1` in the Render
      dashboard on 12 November; the service restarted at **20:18:08 UTC** and
      queue processes 275-278 held unbroken heartbeats for the next four hours.

      **That is not yet evidence the fix works.** No editing turn has run since
      the restart, and an idle Rails process is not what was killing it --
      Chrome was. The change is proven when a turn with two `check_appearance`
      calls completes on the new configuration, and until then this entry stays
      open. If one dies anyway, the next lever is the browser rather than Puma:
      one viewport instead of two, or `captureBeyondViewport` traded for a
      scrolling capture, both in `script/visual_check.mjs`.

      And the software fix, still entirely undone, and now the fifth instance
      this week of the same defect -- **the page reporting something it inferred instead of something
      it knows**:

      - A failed execution is knowable the instant it appears in
        `solid_queue_failed_executions`. `EditingTurnJob` should mark its message
        failed and say what it had completed, instead of leaving `state` at
        `working` until the twelve-minute `stranded` sweep runs on a page load.
      - While the job sits claimed by a dead process the concurrency semaphore
        stays at 0, so the next message queues behind a turn that is already
        over. The user is blocked for five minutes with no indication why.
      - `SolidQueue.process_alive_threshold` (5 minutes by default) is shorter
        than a long editing turn and shorter than `LOCK_DURATION` (12 minutes).
        Even without the OOM, a turn that goes quiet for six minutes can be
        pruned while it is still working -- which is what 11 November was: lesson
        12 was written at 22:26:57, **49 seconds after** the heartbeat the
        supervisor later called the process's last.
      - `update_columns(progress:)` does not touch `updated_at`, so `updated_at`
        is useless as a liveness signal for a `working` message. Anything built
        to detect a stall must read the heartbeat, not the message.

- [ ] **Deploy to a server at a private URL.** Not sjoca.org — that switch comes
      only if the parish approves at the AGM.
- [ ] **Seed the photos into production from a developer machine.** The image
      bytes live in `reference/current-site/images/`, which is gitignored, so a
      fresh clone on the server has the manifest but no pixels:
      `DATABASE_URL=<production> bin/rails db:seed`. After that production holds
      them and ordinary deploys skip the step.
- [ ] **Schedule the ChurchTrac sync** — `bin/rails churchtrac:sync`, a few times
      a day. See `docs/churchtrac-integration.md`.
- [ ] **Bulletin builder.** The only work non-technical volunteers do today, so
      it is the parity milestone and the heart of the AGM demonstration.
      *Waiting on:* how the bulletin is produced now, who makes it, whether it
      goes out by email through ChurchTrac, and whether past issues are kept.
- [ ] **Page-by-page visual comparison** against the old site, desktop and phone.
- [ ] **Rehearse the AGM demo** against the real deployment.

## After the AGM, before SayourSite resumes

Everything here came out of the 9-10 November cutover. None of it blocked going
live; all of it was deferred deliberately rather than forgotten, and it should
be cleared before attention moves to the product.

**The rule for the rest of the week (Mitch, 10 November):** nothing else is
deployed before the AGM. Anything found goes on this list, or into the
SayourSite design notes if it is about the product rather than the parish. Four
restarts in one day was three too many, and two of them stranded a turn he was
in the middle of.

- [ ] **The chat page calls a healthy turn dead, and tells you to kill it.**
      `Admin::RevisionsController#status` decides a turn is stalled with a timer:
      no progress steps after sixty seconds. Its comment states the premise --
      "A turn with no steps after a minute is not thinking, it is waiting" --
      and the premise is wrong. On Opus, with a large cached prompt and fifty-odd
      tool definitions, more than a minute before the first tool call is
      ordinary. On 10 November a turn running perfectly well was labelled
      "Nothing has started yet. If this stays here, press Stop" at 128 seconds;
      pressing Stop would have destroyed it.

      Solid Queue already knows the answer, so stop guessing: a job **claimed by
      a live process** is running, however quiet -- say "Working". **Ready or
      blocked** is genuinely queued -- "Waiting its turn". **Claimed by a process
      with no recent heartbeat** is the only true stranding, and the only case
      that should ever suggest Stop. Same class of bug as the stranded-message
      one fixed in `10a7bd6`: the page reporting something inferred instead of
      something known.

- [ ] **Photographs within one event come out in the wrong order, and nothing
      checks.** Reported 10 November, after it happened repeatedly while
      building `/events-services/recent-events`. Mitch asked the editor to fix
      it in conversation and it did -- revision 66 renders correctly now. The
      defect is that a person had to notice.

      **The first diagnosis here was wrong and is kept only as a warning.** It
      said the AI had lost track of which photograph belonged to which event,
      and prescribed naming. Mitch rejected it: the editor plainly knew the
      grouping. Reading the actual rows confirms he was right -- every
      `alfred-first-liturgy-*` sits together in sections 6197-6201, DDB in
      6182/6181, the Assembly in 6183/6184, Iveron in 6185-6187. Grouping was
      never the problem. Order *within* a group was.

      **The cause is that rendering has three coordinates and the model reasons
      in one.** A page renders by

          section.position, block.column, block.position, block.id

      while the model is thinking "the next picture". Three symptoms, all in
      what it produced on 10 November:

      1. *It interleaves insertions across two sections.* The DDB dinner, in
         insertion order: `20126`->6182 (heading), `20127`->6182 (text),
         `20128`->**6181**, `20129`->6182, `20130`->**6181**, `20131`->6182. It
         was building two sections in parallel, alternating, holding two cursors
         at once.
      2. *Section position inverts insertion order.* Iveron was inserted
         clergy-nave, procession, bishop-reading, veneration; it renders
         clergy-nave, **bishop-reading, procession**, veneration, because the
         middle two landed in different sections whose positions reverse them.
      3. *Position numbers are inconsistent across columns.* Section 6184 holds
         `col0 pos0 id20113` beside `col1 pos1 id20112`. For a two-across row
         both should be `pos0`. Note the ids: the photograph added first renders
         second. Ask for blessing-then-greeting and you get exactly that swap.

      **It is not the ordering code.** `Section#blocks` is
      `order(:column, :position, :id)` -- fully deterministic -- and `add_block`
      places by `after_block`/`before_block` with `make_room` shifting the rest.
      Given the coordinates it was handed, the page rendered exactly as asked.

      **So the fix is a closing check, not a caution.** The prompt already says
      CHECK YOUR WORK TWO WAYS and even warns about a block that "shared a
      position number and rendered after both" -- the hazard is known and stated,
      and it still happened. What is missing is a step that reads the page back
      **in render order** and compares that sequence against the intended one:
      a flat, ordered list of what is on the page with its
      `section.position / column / position`, so "procession is second" becomes
      something seen rather than assumed. `get_page` is close to this already.
      `check_page` cannot catch it (it looks for breakage, and nothing is
      broken) and neither can `check_appearance` (a scattered gallery looks
      entirely plausible).

      **Worth keeping from the wrong diagnosis:** every photograph uploaded that
      week already carried alt text written at upload by `DescribePhotoJob`, and
      both listing tools return it -- `list_photos` gives `shows:`, `find_photos`
      searches over `human_name + alt_text`. Opening 39 pictures with
      `describe_photo` at five seconds each to re-derive what the database
      already holds is wasteful even when it reaches the right answer, and
      renaming a photograph the moment it is identified makes any later check
      readable. Good hygiene. Not the cause.

- [ ] **The chat page describes tool calls in the machine's vocabulary.** A step
      reading "looked at describe photo" prompted "what does this mean" on 10
      November, and fairly. `Admin::Editor#run` (`editor.rb:652`) falls back,
      when a tool returns no summary of its own, to the tool's internal name with
      underscores turned into spaces:

          { "name" => use["name"],
            "summary" => "looked at #{use['name'].tr('_', ' ')}",
            "read" => true }

      Two problems. It never says **which** photograph, page or block -- the one
      detail anybody reading the transcript wants -- although it is sitting right
      there in `use["input"]`; most of these tools take exactly one argument
      worth naming (`name`, `slug`, `human_name`, `id`). And the tool names were
      written for the model, not for a reader: `describe_photo` does not write a
      description, it loads a photograph and hands the pixels to the model so it
      can SEE the picture (`tools.rb:1545`). "Looked at the photograph
      ddb-dinner-2026-tables" is both truer and more useful.

      **The part that is not cosmetic:** that same fallback sets `read: true`,
      which is what draws the grey "·" meaning "only looked, changed nothing". So
      any tool returning no summary is reported as a read whether it is one or
      not -- a tool that CHANGED something could be shown as merely looking.
      Audit which tools return no summary before touching the wording.

- [ ] **A superseded revision cannot be viewed at all.** `previewable` is
      `revision&.editable?`, and `editable?` is `state == "draft"`, so there is
      no way to look at what the site used to be. Wanted on 10 November to check
      whether particular people had been featured on the original site; the
      answer was to open the old Google Sites at
      `https://sites.google.com/sjoca.org/sjtb`, which still works and needs a
      sjoca.org sign-in. That only helps while Google Sites survives. Previewing
      a superseded revision is read-only, admin-only and session-scoped, so
      relaxing the check costs nothing.

- [ ] **Move the admin to `claude-opus-5-5`.** It runs `claude-opus-5` today.
      Opus 5.5 is newer *and* cheaper -- $4/$20 per MTok against $5/$25, cache
      reads $0.20. Checked on 10 November: `Anthropic::Client#call` sends only
      model, max_tokens, system, messages and tools, and `tool_choice` appears
      nowhere in `app/` or `lib/`, so none of the breaking changes apply. One
      catch -- Opus 5.5 defaults to **medium** effort where Opus 5 defaults to
      high, so set `output_config: {effort: "high"}` explicitly or the editor
      quietly thinks less. Deferred only because the admin is the tool needed to
      fix anything before the AGM.

      Fable 5.2 (`claude-fable-5-2`) exists and is the tier above. Editing parish
      pages is not what it is for; its vision improvements might matter to
      `check_appearance`, which would be a measured experiment, not a swap.

- [ ] **Photographs are not cached at Cloudflare's edge.** After `b7e85db` the
      versioned addresses are `immutable` with a year's max-age and browsers
      honour it, but `cf-cache-status` is still `DYNAMIC` on every image:
      Cloudflare in front of Render does not cache extensionless paths by
      default, whatever the headers say. Repeat visitors are fine; every first
      view of the forty-photograph page still comes out of Postgres.

- [ ] **Uploading a zip of photographs.** Asked for on 10 November while placing
      the last pictures. Genuinely small -- `rubyzip 3.7.0` is already present
      (via `selenium-webdriver`; promote it to an explicit Gemfile entry),
      multi-file upload already works, and everything funnels through one seam in
      `Admin::PhotoIntake.call`. Not done before the AGM because it is a new
      parser for untrusted input on a 2GB instance that had just run out of
      memory. Needs: a cap on entry count and total uncompressed size enforced
      **while** reading, `__MACOSX/` and `.DS_Store` filtered out, and a spec with
      a real zip bomb proving the cap holds.

- [ ] **The editor carries out a structural plan nobody approved.** 11 November.
      Mitch asked for "an announcement button that goes to a hidden page with
      details of the announcement". In one unattended turn the editor created a
      page `events-services/announcements` **visible in the navigation** at
      position 1, moved five sections and seven photographs off Recent Events
      onto it, destroyed the heading and text blocks that opened the item,
      renumbered four sibling pages, added a `block/announcement` template, and
      added a standing promise with a seventeen-line browser script. It built no
      button and hid nothing. Then it reported all of it, accurately, after the
      fact.

      Repairing it took an hour of reading the database, and the only reason it
      was repairable is that the sections were **moved** rather than rebuilt --
      same section ids, same block ids, a new `page_id`. Had it copied and
      deleted, the alt text alone would have been gone.

      **Mitch's diagnosis, and it is the right one:** it should say what it is
      going to do and wait. Two designs, and one architectural fact decides
      which is cheap.

      **The fact:** tool results are not persisted between turns.
      `Admin::Editor#history` (`editor.rb:668`) rebuilds the conversation from
      what a person said and what the model replied -- *"not the intermediate
      tool traffic, which would grow without bound"*. Within-turn tool traffic
      lives in memory and is discarded at the end.

      **Cheap, and do this one first: a planning turn.** A turn already *is*
      "instruction in, reply out", so planning needs no new state at all -- it
      is an ordinary turn forbidden from changing anything. Needs: an explicit
      list of the mutating tools in `Admin::Tools`; a `planning: true` flag that
      makes each of them raise `ToolError("This is a planning turn -- say what
      you intend to do; you cannot change anything yet")` while leaving every
      read tool working; a *"Plan first, change nothing"* checkbox by the chat
      box; and an **Approve and do it** button that sends a canned go-ahead as a
      normal turn. Write that tool list **by hand** -- do not derive it from the
      `read: true` flag, which `editor.rb:652` sets as a *fallback* when a tool
      returns no summary, so a tool that changed something can be labelled read.
      That mislabelling is its own item below.

      Honest limit: **a plan is not a contract.** Nothing binds the execution
      turn to the plan it just wrote. This makes surprises rare; it does not
      make them impossible.

      **Precise, and later: confirmation per structural tool.** Gate about ten
      -- `add_page`, `delete_page`, `update_page` when it touches slug, parent,
      nav or visibility, `move_section`, `delete_section`, `delete_block`,
      `set_template`, the promise tools, `add_data_source`. Calling one pauses
      the turn and asks. This is the design that *prevents* the problem rather
      than making it visible, and it is the expensive one, because pausing means
      persisting the in-flight tool traffic the design deliberately throws away.
      There is already a home for it: `revision_messages.tool_calls` exists and
      is **empty in every row** -- checked on production, 11 November.

- [ ] **124 of the parish's 324 photographs cannot be reached in the library.**
      Found 11 November, when Mitch uploaded 38 pictures and reported them
      missing. They were all present. Two things hid them at once:

      1. `Admin::PhotosController#index` (`photos_controller.rb:19`) ends the
         query with **`.limit(200)`**, with no pagination, no "showing 200 of
         324", and nothing on the page admitting it. The default order is
         `uploaded_at: :desc`, and his batch ranked **182-213**, so thirteen of
         his own uploads were not in the list at all.
      2. The "recently uploaded" strip is `recently_uploaded(1.day.ago)`. His
         batch was stamped `uploaded_at 2026-11-10 20:00:55`; the moment that
         passed twenty-four hours old, all thirty-two left the strip together.

      So the library silently stops at 200 and the escape hatch -- the recent
      strip -- empties itself on a timer. Searching `20261107` found them
      instantly, which is the only reason we knew they were there. Needs paging,
      or at the very least a count and a "there are more" line. A photograph you
      cannot find is a photograph you re-upload.

- [ ] **Every intermediate image is stored as a permanent published asset.**
      `Admin::ImageTools#store` (`image_tools.rb:239`) ends every operation with
      `Photo.create!(..., status: "published")`. There is no scratch space, so a
      four-step chain -- crop, lighten, convert, resize -- leaves three
      throwaway pictures in the parish library forever, and the model has
      nowhere disposable to put them.

      Measured on production 11 November: **35 rows, 38 MB, 15% of the photo
      table**, named `-tmp` by the model because it understood perfectly well
      they were disposable. Nothing referenced a single one -- not a block, a
      hero, a template, a theme asset, a setting or any block's text, in any
      revision. Deleted that day; 261 MB down to 222 MB.

      This is not only clutter. The photo table **is** the backup -- a `pg_dump`
      is the complete copy, which is the whole reason the bytes live there -- so
      every intermediate inflates every dump the parish keeps. Fix: an
      unpublished or expiring status for working images, reaped when the turn
      ends. Until then it recurs on every image job.

- [ ] **A menu of named mechanisms, derived from the notes the editor already
      keeps.** 11 November, and it is for SayourSite as much as for this parish.

      Mitch asked the editor to set up an announcement mechanism, carefully this
      time, and it did it well: a `block/notice` template, a detail page kept out
      of the navigation, an end date after which the notice takes itself down,
      `?show-expired=1` to see it anyway. Then he asked it to take a note so the
      next announcement would not need explaining again, and it did that too.

      So there are now two mechanisms in this site -- "to-do" and
      "announcements" -- and no way to see that, ask for a third, or start one
      without describing it from scratch. The ask is a menu: each button starts
      the conversation for that mechanism, which makes what you are doing
      unambiguous and skips the turns the editor would otherwise spend
      rediscovering its own convention.

      **Where it lives, and the proposal that was wrong.** The first idea here
      was a `mechanism/<name>` template convention. That is unnecessary: the
      `lessons` table already exists, `record_lesson` already writes to it, and
      `subject` is already the mechanism's name --

      ```
      id 11  subject "announcements"  learned_in 67   22:23
      id 12  subject "announcements"  learned_in 67   22:26
      ```

      -- so the menu is `Lesson.active` grouped by `subject`, and it has two
      entries today with nothing new stored. Lesson 11 is the whole recipe (the
      notice block, the order of its lines, the end date, the detail page under
      `/announcements/<slug>` with `show_in_nav: false`, the "← Back to home"
      button); lesson 12 refines it: when nothing is running there must be **no**
      band at all, so the section goes as well as the block, or it renders as a
      white stripe.

      Two gaps to design around, both visible in those two rows:

      - **Lessons are not revision-scoped.** `learned_in` is a label, not a
        foreign key, and `open_sandbox` does not copy them. Roll a revision back
        and the words return without the note that explains them. Either scope
        them or accept, in writing, that the notes are site-wide and outlive any
        revision.
      - **They accumulate and they contradict.** Lesson 12 corrects lesson 11
        rather than replacing it. Two rows is readable; ten will not be, and a
        stale lesson that contradicts a newer one is worse than no lesson,
        because the editor will act on it. Either the menu hands over every
        lesson for a subject in order and says plainly that later ones win, or
        something consolidates them -- and consolidating by model is itself a
        judgement nobody reviews.

      Two constraints Mitch was explicit about:

      - The seeded sentence is **editable before sending**. The button fills the
        box; it does not submit it.
      - A mechanism button still goes through the planning turn. A known recipe
        is not a licence to act unattended -- see the announcement entry above
        for what that costs.

## Leadership page — open questions

Council changed over and the page is updated as far as it can be. Still needed:

- [ ] **Parish email addresses for everyone who needs one.** Volunteering
      enquiries currently go to `mitch@catprint.com`, a work address on a public
      parish page: it ties parish business to an employer's mail system, breaks
      if he changes jobs, and gets scraped alongside the parish ones. The
      pattern already exists — Dn Sean has `deacon@`. Role addresses that
      outlive the people holding them, for Dn Mitch and anyone else listed.
- [ ] **Alec's surname.** Listed as "Alec" alone, which is the only entry on the
      page without a full name.
- [ ] **Confirm the email addresses follow the office, not the person.**
      warden@, asstwarden@, secretary@ and treasurer@ look like role addresses,
      so the page now assumes Heather takes warden@ on becoming President rather
      than carrying asstwarden@ with her. If they are actually personal
      aliases, three entries are wrong.
- [ ] **Two domains are in use.** warden@, asstwarden@, secretary@ and
      frdavid@ are all @sjoca.org; treasurer@ and deacon@ are
      @stjohnthebaptistorthodox.org. Probably historical, worth settling.
- [ ] **What happened to Steve F.?** Removed as President. Off the council, or
      in another role?
- [ ] **Does Heather keep "Matushka" in a lay office?** The page used it when
      she was Vice President, so it is kept, but it is the parish's call.
- [ ] **Photographs needed:** Heather (hers is a 271x233 family snapshot that
      cannot be cropped usefully), Alec (none at all), and eventually the
      Buildings & Grounds pair. Ten minutes at coffee hour would settle all of
      them.

## The domain, and getting live

Established by inspection on 2026-10-12 — no account access needed:

| | |
|---|---|
| Registrar | **Amazon Registrar** (registrar.amazon.com) |
| DNS | **AWS Route 53** (ns-118.awsdns-14.com and three others) |
| Registered | 21 January 2021 |
| **Expires** | **21 January 2027** |
| Web | `www.sjoca.org` → CNAME → `ghs.googlehosted.com` (Google Sites) |
| Mail | Google Workspace (`aspmx.l.google.com`) |

So somebody holds an **AWS account** containing the domain and Route 53, and a
**Google Workspace** account for @sjoca.org mail. Both are needed before
cutover, and neither is in our hands yet.

- [x] ~~Find who holds the AWS account~~ — **in progress with AWS Support**,
      case opened 12 October 2026. Mitch is already the registrant contact: the
      January 2026 "confirm your contact information" email for sjoca.org was
      sent to mitch@catprint.com. But the domain does not appear under the
      account he can log into, so AWS is being asked which account holds it.
      (Worth re-checking the region while waiting — the Registered Domains
      screen only renders in us-east-1 and shows an empty list everywhere else.)
- [x] ~~Find who holds Google Workspace admin.~~ **Answered 26 October 2026:
      `itmanager@sjoca.org` can reach admin.google.com.** Mitch has it. That
      also unblocks DKIM — see [`dns.md`](dns.md). Mail must keep working through
      and after the move; it is independent of the website, but only if nobody
      edits the MX records by accident.
- [ ] **Renewal is 21 January 2027**, roughly two months after the AGM. Confirm
      it is on auto-renew with a card that has not expired. Parishes lose
      domains this way.

### Clearing pre-flight findings — before DNS cutover

A pre-flight run over a draft (render every page, resolve every photo
reference, check the data sources) reports things that are *latent* rather than
broken. Two came up against draft 54 on 20 October, both invisible on screen:

- **`/education-resources` renders 3 bytes.** A real page with a nav entry, no
  hero, no sections, no blocks. Nothing on the site links to it — the header
  template routes a childed parent with a blank `self_nav_title` straight to
  `item.children.first.path`, so the menu points at
  `/education-resources/adult-education` instead. It is reachable only by
  typing the address. **But `sitemap.xml` lists every page unconditionally**, at
  priority 0.8 for a top-level one, so publishing hands Google a blank page as a
  high-priority URL. That cuts against "Being found in a search" below.
- **A hero reference pointing at nothing.** `/education-resources/daily-lectionary`
  carries `hero_asset_name = ""` with `hero_asset_version = 54`. The *name* does
  the lookup, so `hero_photo` is nil, the `{% if page.hero_photo %}` guard drops
  the `style` attribute, and the hero falls back to the default gradient —
  which looks deliberate. The orphan is the version number with no name beside
  it.

Neither matters while the site is on a machine or a preview URL. Both matter
the day `sjoca.org` points here. What needs deciding:

- [ ] **A page with no content should not reach the sitemap.** Either skip
      empty pages when building `sitemap.xml`, or make "empty + in nav" a thing
      the editor must resolve before publishing. Leaning towards the first:
      a nav-only parent is a legitimate shape, it just isn't a destination.
- [ ] **`hero_asset_version` without a `hero_asset_name` should not be
      storable.** Clear it when the name is cleared, or validate the pair. Right
      now it survives as a reference that every future check will report.
- [ ] **Pre-flight needs a way to say "known, accepted."** Otherwise the same
      two findings are read and re-reasoned about on every publish, and the
      real one gets lost among the ones already judged harmless. A suppression
      list keyed by page and finding, recorded with *who* accepted it and
      *when*, is probably enough — the point is that a finding either gets
      fixed or gets a signature, never just ignored.

### sjoca.org does not resolve without the www

A live fault on the current site, not something we introduced:

```
http://sjoca.org        no response
https://sjoca.org       no response
http://www.sjoca.org    301 → https://www.sjoca.org/   ✓
```

There is a CNAME on `www` and nothing on the apex. Anyone who types
`sjoca.org` — which is how it is said aloud, and probably how it is printed —
reaches nothing at all. Worth fixing in Route 53 now, independent of this
project, and must be right at cutover.

- [ ] **Make the bare domain work**, redirecting to www (or the other way).

### Getting live on a temporary URL

- [x] ~~Choose a host~~ — **Render**, decided 12 October 2026.
- [ ] **Deploy it.** Blueprint is written (`render.yaml`) and the steps are in
      `docs/deployment.md`. Needs a Render account, the repo connected, and
      `RAILS_MASTER_KEY` set by hand. Roughly $14/month for web plus database —
      the figure the council is being asked to approve.
- [ ] **Seed production from a machine that has the photo library.** The image
      bytes are not in git, so the server cannot do this itself:
      `DATABASE_URL=<production> bin/rails db:seed`.
- [ ] **Schedule the three syncs** once deployed: `churchtrac:sync`,
      `classes:sync`, `lectionary:sync`.

## Developer environment

Nothing here is urgent, but all of it bites the *second* contributor rather than
the first, which is exactly the person this project needs.

- [x] **Pin the language versions.** Done 14 Oct 2026 — `.ruby-version` was the
      literal word `system`, which pins nothing. Now `3.4.7`, with a matching
      `ruby` directive in the Gemfile and `.node-version` at 24.

- [x] **Write `docs/development.md`.** Done 14 Oct 2026. Covers the previously
      undocumented `magick` / `potrace` / `rsvg-convert` / Chrome dependencies,
      both routes to getting content, and the Postgres version trap.

- [ ] **A `.devcontainer/` falls out of that work nearly free**, and then
      Codespaces becomes a valid environment without anything being designed
      around it — which is the point: tier-2 environment choice is the
      developer's, not the architecture's.

- [x] **Postgres 18 locally.** Done 14 Oct 2026 — was 14.19, client and server.
      `postgresql@18` installed and linked, 14 stopped and unlinked, local data
      dumped first and restored into 18 intact. Docker was considered and set
      aside; cross-platform work is theoretical for now.

- [x] **Write `bin/pull-production-db`.** Done 14 Oct 2026 and tested end to end
      against production (40MB, 13 pages / 122 blocks / 122 photographs). Needed
      to build Phase 2 at all, not
      just at the first tier-2 change — revision, preview and template work all
      want realistic content and real photographs. A `pg_dump` is a complete
      copy precisely because photo bytes live in the table, so this is one
      script against Render's external connection string.

      **The dump is the most sensitive artifact this project produces.** It
      contains every parish photograph, children included, and it lands on
      developer laptops. It must default to a gitignored directory, and the
      docs must say plainly what the file is. (`.gitignore` now covers `*.sql`
      as well as `*.dump` and `*.sql.gz` — plain `.sql` was missed, and this
      repo is public.)

## From the ai-admin.md review (14 Oct 2026)

- [x] **Rename `legacy_assets` to `photos`.** Done 14 Oct 2026. Table, model,
      controller, route helper, seed file and specs. The `asset_name` /
      `hero_asset_name` columns were deliberately left alone — they do not say
      "legacy", and renaming them would mean rewriting 30 keys in `content.yml`.
      The public URL `/media/:human_name` is unchanged, so no links broke.

- [ ] **Image tools for the admin.** Crop, resize, rotate, feather or mask edges,
      convert format, generate responsive sizes — each producing a *new* photo
      record rather than overwriting. Same operations used throughout this
      project's own image work. Without these an editor has to find someone with
      Photoshop before they can use a photograph.

- [ ] **The AI opens a GitHub issue when it cannot do something**, quoting the
      request verbatim. Turns unmet needs into a prioritised list written by the
      people who hit them, instead of a developer guessing. A pull request is the
      natural next step and a bigger job; the issue is most of the value.

- [ ] **Derive the minimum Liquid macro set** from the current site, for review
      *before* the replay test begins. Minimum is the point — a large vocabulary
      proves nothing. This list is the design of what must exist before the test
      can start.

## A general way to pull in outside data

Mitch's idea, 14 October 2026. **Built 17 October 2026.**

- [x] **One server-side fetch primitive, instead of per-feed Ruby.** Done:
      `DataSource` (a revision row: a name and one or more https addresses),
      `FetchedPage` (the cache, keyed by URL and shared across revisions), and
      `site.data.<name>.json_tag`, which writes the payload into the page as
      `<script type="application/json">`. JavaScript and CSS written through the
      admin do the rest. `add_data_source`, `peek_data`, `list_data_sources`
      and `remove_data_source` are the tools.

      `site.calendar`, `site.upcoming`, `site.recordings` and `site.lectionary`
      were deleted along with their templates and 231 lines of CSS. The reason
      was sharper than "less Ruby": `site.upcoming` silently excluded every
      regularly scheduled service, its entire description to the AI was
      "notable events in the coming week", and a home-page box got built on it
      with no Vespers and no Divine Liturgy. Judgement buried in Ruby cannot be
      read, questioned or rolled back.

- [ ] **The claim that this covers all three mirrors is WRONG, and that
      matters.** Checked 17 October, after the primitive was built:

      | mirror | what it actually serves |
      |---|---|
      | ChurchTrac | plain JSON — covered, verified against the live feed |
      | YouTube | an HTML page, with `var ytInitialData = {...}` brace-matched out of ~1MB of markup |
      | OCA lectionary | HTML pages, one per day — an index plus a crawl 30 days ahead |

      Only ChurchTrac is a clean fit. The other two need the fetched bytes
      PARSED before there is any JSON to hand over, and the lectionary is not
      one URL at all. Two routes, neither built:

      - the page's own JavaScript parses the raw bytes — `DOMParser` on the
        readings pages, a brace match on the playlist. Works, but ships ~1MB of
        HTML to every visitor on that page.
      - a server-side transform: AI-written JavaScript, a pure function of
        bytes to JSON, run once per refresh in a sandbox with **no network and
        no filesystem**. Keeps the payload small and keeps every outbound
        request inside the one guard.

      The second is better and is more work. Until one of them exists,
      `ClassRecording` and `LectionaryDay` keep their importers. The ChurchTrac
      mirror and its cron job are now redundant (the cache's serve-stale covers
      the argument that justified mirroring) but are left in place until the
      replay test has actually rebuilt the calendar.

- [x] **The SSRF guard.** `Site::OutboundFetch`. HTTPS only; every address the
      host resolves to checked against the private, loopback, link-local,
      carrier-NAT and reserved ranges; re-checked after each redirect; no
      cookies or credentials; size and time caps; text and data content types
      only. 17 specs, one per attack — including the redirect-to-127.0.0.1
      bypass, which is the one people ship.

- [x] **Domain policy: open, but surfaced at review.** `Revision#new_domains`
      drives a panel on the approval screen naming any domain this revision
      fetches from that the live site does not.

- [ ] **Decide whether to serve a stale payload silently.** Today a fetch
      failure with a cached copy serves the copy and sets `.stale`, and nothing
      makes a template mention it. Right for a brief outage, wrong if a feed
      moves and the site shows last month's services for a month. Wants a
      staleness bound, and something visible past it.

## Binaries the admin needs, which the server may not have

- [ ] **ffmpeg and ImageMagick are not in Render's native Ruby runtime, as far
      as we know.** Both are used by the admin and neither is a gem:
      ImageMagick for every photo operation, ffmpeg to take a still out of an
      uploaded video.

      Both fail gracefully rather than crashing -- the upload is refused with
      "video cannot be read on this server" and photo editing says what it
      cannot do -- but on a server without them half the admin is quietly
      unavailable, which is worse than it sounds because nobody would know why.

      This is the same decision as the browser checks: `runtime: ruby` cannot
      install system packages, so it means the Docker runtime, which Mitch has
      already noted needs 2GB. Worth settling once for all three rather than
      three times.

      Until then: a developer machine has them, and the replay test runs there.

## Being found in a search

Built 20 October 2026 — see [`docs/seo.md`](seo.md) for what the site now does
and why. These are the parts that need somebody other than a developer.

- [ ] **Claim and keep the Google Business Profile.** This outranks everything
      the website can do. For "near me" the map pack sits above the ordinary
      results and is populated from that listing, not from any markup. A parish
      with an accurate, photographed listing and a mediocre site is found ahead
      of a parish with an excellent site and no listing. Address, service times,
      photographs, and parishioner reviews.

- [ ] **Set `SJOCA_LATITUDE` and `SJOCA_LONGITUDE`.** The structured data omits
      coordinates rather than guessing them — coordinates nobody checked put the
      pin in the wrong street and no one notices for a year. They are already
      correct on the Business Profile; copy them from there.

- [ ] **Put a telephone number on the site.** There is none anywhere today. For
      a local search it is a strong signal, and for a visitor deciding whether
      to come on Sunday it is often the thing they actually want.

- [ ] **Find the parish's other addresses for `sameAs`** — Facebook, the
      YouTube channel, the Business Profile listing. These tell a search engine
      that the website, the listing and the social accounts are one
      organisation. The YouTube playlist is already known; the rest are not.

- [ ] **The home page title says "Saint John the BaptistOrthodox Church"** — no
      space, and that is the parish's own page title rather than anything the
      code does. Left alone deliberately: it is content, not a bug, and not
      mine to rewrite silently. One sentence to the admin fixes it.

- [ ] **Twenty-five findability problems are listed on the editing page**
      before every publish, most of them pages with no description of their own.
      `Site::SeoCheck` reports and does not fix, because a description is parish
      writing. "Give every page its own description" is a sentence that works.

## The picture lives in the same row as its name

`photos.data` holds the image bytes, which is deliberate and settled — a
`pg_dump` is then a complete copy of the site, with no second artifact to keep
in step. See CLAUDE.md.

The cost showed up on 27 October, the first day the database was not on the
same machine as the application: `/admin/photos` took **a minute** to appear,
because listing 200 photographs to print their names pulled **147 MB** out of
Postgres in Oregon. `Photo.listing` now selects every column but that one, and
the three tool listings use it too.

- [ ] **Move the bytes to their own table** (`photo_blobs`, one row per photo,
      joined when the picture is actually wanted). Then nothing has to remember
      to avoid a column, `.count` works on any relation, and a mistake costs a
      missing picture rather than a minute of silence. A migration for a
      quieter week — the scope is correct in the meantime.
- [ ] Until then, **`.count` on a `listing` relation raises**: Postgres is
      asked for `COUNT(id, human_name, ...)`, which is not a function. Use
      `.count(:id)`. The comment on the scope says so.

## Secrets, and a public repository

`config/credentials.yml.enc` is committed, and this repository is **public**.
That is the ordinary Rails arrangement and it is safe as long as
`config/master.key` stays off the internet — but it has one property worth
naming: the ciphertext is published permanently, in git history. If the master
key ever leaks (a laptop, a backup, a screen share), every historical version
of every secret in that file becomes readable by anyone who has ever cloned
it, and none of it can be unpublished.

Currently in there: the Anthropic API key, and the SMTP user and password.

- [ ] **Decide whether the Anthropic key and SMTP password should move to Render
      environment variables instead.** The application is the only thing that
      reads them, so credentials is a defensible home and the server already
      holds the master key. Environment variables would mean nothing is
      published at all, and rotation without a commit. Not urgent; worth a
      decision rather than a drift.
- [ ] **Rotate both if `master.key` is ever exposed** — and assume exposure if
      a laptop is lost, since the history cannot be recalled.
- [x] ~~Operator credentials in the repository~~ — the Render database URL now
      lives in `.env`, which is gitignored, with `.env.example` committed to
      explain it. The application never reads it; only tooling does, which is
      the line between the two files.

## Before the parish sees the admin

- [ ] **Take the cost meter off the admin page.** Added 17 October while the
      question was "can a parish afford to edit its own website". A volunteer
      editor should not be watching a till run while they fix a typo, and a
      price per change is an invitation to hesitate over small corrections,
      which is the opposite of what this is for.

      Only the display comes out. The usage is kept on every message either
      way, every turn writes a line to the Rails log, and `Admin::Cost` adds up
      a revision — so whoever is answering to the council can still get a
      figure without anyone having to watch one.

## The admin chat window

Noted by Mitch during the replay test, 17 October 2026. Not urgent.

- [x] **The progress box should be a fixed size and scroll inside itself.**
      Done 17 October, along with the two-pane workbench below.
      Today it grows as the turn goes on, so the page gets longer and longer
      and the useful parts leave the screen.

      It should fill the available height and stay there, with the transcript
      scrolling within it, so that two things stay visible without the reader
      chasing them:

      - **the newest messages, pinned to the bottom** — that is where the turn
        actually is, and it is what you want to read
      - **the bar at the top showing that work is in progress** — scrolled off,
        there is no sign anything is happening

      A long turn is thirty steps. Watching one at the moment means scrolling
      down to find the end and losing the "working" indicator on the way.

- [x] **Two panes: controls and conversation left, the actual page right.**
      Also Mitch, same day. The left column is 27rem and holds the buttons, the
      review cards, the conversation and the input; the right is an iframe of
      the draft with a page selector and a Desktop/Phone toggle. Phone is 390px
      — the same width the automatic browser check uses, so what you see is what
      it saw.

      Which page and which width are remembered per revision in localStorage,
      because a finished turn reloads the page and losing your place on every
      reply would make the pane useless. The preview iframe is loaded with
      `bare=1`, which drops the "you are looking at a draft" banner: the pane
      already says so, and at phone width the banner was a sixth of the screen
      you are trying to judge.

- [x] **The preview pane follows the conversation.** When a reply says which
      page it changed, the pane goes there -- once. The reply's id is
      remembered as followed, so you can click elsewhere afterwards and stay
      there. The page selector is gone: you navigate by clicking the site, as a
      visitor would, and the bar just says where you are.

## Known gaps

- [ ] **No browser specs, so the mobile-menu class of bug is still invisible.**
      `capybara` and `selenium-webdriver` are in the Gemfile and unused. The
      responsive checks `docs/ai-admin.md` calls for — every page at 390px and
      1280px, no horizontal overflow, every nav item reachable — need them.
      This is the largest gap in the suite; see `docs/testing.md`.

- [ ] **`legacy_assets.byte_size` and `calendar_events.synced_at` are NOT NULL
      at the database but neither defaulted nor validated by their models.**
      Every current caller sets them by hand, so nothing is broken today — but
      a programming error surfaces as a `PG::NotNullViolation` 500 rather than
      a validation failure, and `byte_size` is just `data.bytesize`, computed
      in two seed files that could drift apart. Phase 2 will have the CMS (and
      the AI) creating assets, so a `before_validation` that derives it would
      remove the footgun. Found while writing the specs.

- [ ] **No specs for the YouTube or lectionary importers.** They share the
      ChurchTrac importer's fail-closed shape, so the pattern is proven, but
      their own parsing is not — and `Oca::LectionaryFeed` does brace-matched
      JSON extraction off a page we do not control.

- [ ] **`FORCE_CONTENT_RESEED` orphan pruning is untested**, and it deletes
      pages.

- [ ] **The jurisdiction appears only on the home page.** "A parish of the
      Orthodox Church in America (OCA), Diocese of New York and New Jersey" is
      in the mission statement and the maroon band, and nowhere else — so
      anyone landing on Contact, Adult Education or Leadership sees no
      jurisdiction at all. The footer is the obvious home for it, since it
      appears on every page and already carries the address.

- [ ] **Move the photo library to shared storage** (Google Drive), and point
      `SJOCA_PHOTO_LIBRARY` at it. Today it exists on one laptop, is not backed
      up, and a second developer cloning the repo gets "missing" for every
      curated asset. Agreed approach; not yet done.
- [ ] **The admin preview must bypass the image cache.** Asset URLs are stable
      by design, so a five-minute cache window means a parishioner can replace a
      photo and not see the change — which reads as a broken CMS rather than a
      cache. Caught by looking for exactly that.

- [ ] **Allow embedding on the YouTube classes.** The Adult Education page is
      built to play the class recordings inline, but all three videos refuse:
      *"Playback on other websites has been disabled by the video owner."*
      Confirmed — YouTube's oEmbed endpoint returns `Unauthorized` for every one.
      Fix is in YouTube Studio, per video or as a channel default: Edit →
      Advanced settings → **Allow embedding**. Until then the page links out to
      the playlist instead, which works but sends people away from the site.
      Playlist: `PLQsSPU5CSGtY` ("Catechumen Classes 2026-2027").

- [ ] **Site search.** Google Sites gives the parish a search box today and the
      rebuild does not. A regression, not a missing feature — nobody will notice
      until after cutover, when they cannot find the bulletin.
- [ ] **Redirects.** `/events-services/miter-ceremony` now 404s. No redirect
      mechanism exists yet; it is a Layer 1 requirement in
      `docs/cms-capabilities.md`. Moving a page must leave a redirect behind, or
      every inbound link breaks invisibly — and this parish prints QR codes.
- [ ] **Image dimensions.** `<img>` tags carry no width/height, so the browser
      cannot reserve space. Causes layout shift, and with lazy loading can stop
      images loading at all on long pages.
- [ ] **Service times are duplicated** — home page, Events & Services hero, and
      the footer's address. Exactly the duplication the Settings resource is
      meant to end. One place, rendered everywhere.

## Decisions to revisit

- [ ] **Scheduling: Render cron now, Solid Queue later.** The three syncs run as
      Render cron jobs defined in `render.yaml`. Rails 8's own answer is Solid
      Queue with recurring tasks in `config/recurring.yml`, which this app does
      not have — the app was generated with `--skip-solid` to stay lean, and by
      the time scheduling came up the Rails option no longer existed. The choice
      followed from that rather than being made.

      For three independent, idempotent, six-hourly syncs external cron is a
      reasonable fit: it costs pennies, nothing runs between times, and failures
      show in Render's dashboard where a volunteer will actually see them.
      Retries buy little when the next run is hours away and each job already
      refuses to apply bad data.

      **What changes the answer:** the bulletin builder needs background jobs
      regardless — it generates a PDF and an email, neither of which belongs in
      a web request. So Solid Queue is coming. When it does, move the three
      syncs into `config/recurring.yml`: one place for all scheduled work, and
      a schedule that survives leaving Render.

## Worth doing, not urgent

- [ ] **Decide where the daily readings go.** The mechanism is built and
      syncing (`bin/rails lectionary:sync`) — today plus three weeks, with full
      verse text and the day's commemorations. Nothing displays them yet. The
      obvious homes are the home page, a page of their own, and the weekly
      bulletin, whose readings section this fills in automatically.
- [ ] **Schedule `lectionary:sync`** with the other two syncs.

- [ ] **Schedule `bin/rails classes:sync`** alongside the calendar sync, so new
      classes appear without anyone touching the site.
- [ ] **Class thumbnails are Zoom stills of named parishioners in their homes.**
      Already public on YouTube, so this is not new exposure — but the parish
      website gives them far more prominence than a playlist does. Worth a
      glance from Fr David, and the same question the photo consent work asks.

- [ ] **Consistency checks** — page copy against the calendar, duplicated facts,
      dead links, orphaned assets, sync freshness. Designed in
      `docs/cms-capabilities.md`; every check corresponds to something that
      actually went wrong while building this.
- [ ] **Replace the placeholder icons.** The Daily Lectionary rotates a
      different icon each day, currently four public-domain images from
      Wikimedia Commons (each licence checked individually; credits in the
      photo library at `icons-of-the-day/CREDITS.tsv`). A photographer is
      booked to shoot the parish's own icons — drop those into
      `icons-of-the-day/` as `icon-of-the-day-NN` and the rotation lengthens on
      its own. These are placeholders: replace them rather than adding more.
- [ ] **"Our Icons" page under About Us**, once those photographs exist.
- [ ] **Photo archive page.** 81 photos sit in the database unreferenced.
      `db/seeds/photo_archive.yml` groups 76 of them by the event they belonged
      to — St Nicholas Day 2023, Youth Day at Seabreeze, Volunteer Weekends, the
      Miter Ceremony. Without that file their names say nothing.
- [ ] **iCal feed**, so people can subscribe to parish services in their own
      phone calendars. Nearly free now the events are rows in our database.
- [ ] **"Next service" on the home page**, drawn from the calendar rather than
      typed.
- [ ] **Recent event photographs** to replace the 2023 ones. The parish is
      looking.
- [ ] **Photo rotators** — agreed, but never auto-advancing.
- [ ] Apply the outstanding edits to `IMPLEMENTATION-PLAN.md`: the 15 November
      date, the consent table design, and removing the staging section.

---

## Parish archive — not a website concern

A distinction worth keeping: **the website is for someone deciding whether to
visit this Sunday. The archive is for whoever writes the centenary history.**
Different audiences, different lifetimes, different storage. Material does not
belong on the site merely because it is important.

- [ ] **Miter Ceremony document.** The page we retired was not a photo album. It
      carried a biography of Fr Ken James Stavrevsky including his marriage to
      Natalie Eskoff, an explanation of what a miter is and its history, and an
      account of Archbishop Michael presenting it during Divine Liturgy.
      Produce a document from that content and the 23 photographs, store it in
      Google Docs, and print a copy. This is the sort of thing that is
      impossible to find in forty years when somebody is assembling the
      hundred-year anniversary.
      *Source:* `db/seeds/photo_archive.yml`, and the full text in git at
      `git show 0b9ce70^:db/seeds/content.yml`.

- [ ] **Proto-Deacon Stephen.** Removed from the Leadership roster, having
      died, and so currently leaves no trace on the site. The parish clearly
      felt his loss — the photo library holds three photographs from his funeral
      and one captioned "in memory of". Whether he is commemorated on the site,
      in the archive, or both is for Fr David to say; the point is that a
      deletion should not be the whole answer.
      *Source:* `~/sjoca-photo-library/historical/historical-*-dn-steven*.jpg`

Candidates for the same treatment as they come up: anything retired from the
site that records who was here and what happened.
