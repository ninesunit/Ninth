# CLAUDE.md — Ninth

> Read this whole file before every session. It is the source of truth for what Ninth is, how it is built, and how you (Claude Code) should work on it.

---

## 0. TL;DR

**Ninth** is a native iPhone app that acts as a **second version of its owner, Nines** — a second brain and daily companion with a **local, on-device AI** (no API keys, no paid backend). It remembers everything Nines gives it, reminds him before he forgets, helps with uni, food, gym/jogging and daily life, learns his patterns over semesters and years, and is fronted by an **evolving creature companion** (3 starters, branching evolutions driven by real progress).

Its long-term memory is an **Obsidian vault in iCloud Drive** (plain Markdown), so Nines owns his data, can edit the brain from his PC, and the app can "evolve" through notes and add-ons without a reinstall.

---

## 1. Who this is for (read this — it drives every design decision)

- **Nines**: second-year Computer Science (Data Science & Analytics) student at Multimedia University (MMU), Malaysia. Timezone `Asia/Kuala_Lumpur` (UTC+8).
- Plays guitar and makes music (bedroom indie pop / indie rock / shoegaze) in Tracktion Waveform.
- Loves games (LoL, Valorant, Roblox; grew up on creature collectors), modding, hacking and pranking friends (built a prank app called **Vexel**). Built a **shared desktop pet companion** with his girlfriend.
- **Problems Ninth must solve:**
  1. Forgets deadlines, tasks, what's on today / tomorrow / later.
  2. Uni info is locked behind Microsoft (Outlook / eBwise) + Authenticator on bad connections — he mostly just needs *which class, when, where* and *what's due*.
  3. Can't decide where to eat (with his girlfriend).
  4. Lost motivation for the gym (uses **Lyfta** with friends) and wants to start jogging again (uses **Strava** but it doesn't motivate him). Wants to lose weight.
  5. Gets bored on his phone.
- **What he does NOT want:** checklists and plain trackers (he abandons them), web apps, API-key AI, limited paid backends, AR.
- **What he DOES want:** a solid, smart, fun, *alive* app he opens daily; AI/automation; wow factor to show friends; something that grows with him across semesters.

### Design principles
1. **Second me, not a to-do app.** Ninth talks like a sharper, more organised version of Nines — casual, Malaysian-English friendly ("lah" is fine occasionally), a bit cheeky, never corporate.
2. **Zero-friction capture.** Anything → Ninth in ≤ 2 taps or one sentence. Ninth does the filing.
3. **Ninth notices, Nines doesn't tick.** Prefer automatic signals (Calendar, Health, time, location, vault) over manual checkboxes.
4. **Never punish absence.** No broken-streak guilt, no sad dying pet. Missing days = missed bonuses, never losses.
5. **Body-positive.** Celebrate showing up and moving. Weight shown only as a gentle weekly trend, hidden by default. No calorie-shaming, no "you look fat" language, no extreme targets.
6. **Local-first, owner-owned.** All data on device + vault. Nothing leaves the phone except iCloud sync of the vault.
7. **Fun is a feature.** Creature, reactions, secret evolutions, pranks, recaps.
8. **Build for years.** Trimesters are chapters; data model and AI must survive new semesters, new phones, new models.

---

## 2. Hard constraints

| Constraint | Detail |
|---|---|
| Device | **iPhone 15 (non-Pro), 6 GB RAM, A16.** No Apple Intelligence / Foundation Models framework. |
| Owner's dev setup | **Phone only, no Mac, no reliable PC.** Nines works through Claude Code on the web/app + GitHub. He cannot run Xcode, simulators or local scripts. |
| Build | **GitHub Actions macOS runner** builds an **unsigned `.ipa`**. |
| Install | **FlareStore** (paid signing service) signs and installs the `.ipa` on his phone. |
| AI | **On-device only.** No OpenAI/Anthropic/Gemini APIs, no API keys anywhere. |
| Backend | **None.** No Firebase/Supabase for v1. Storage = on-device DB + Obsidian vault in iCloud Drive. |
| Cost | Free (beyond FlareStore which he already has). |
| Not allowed | Pokémon names/designs/IP or any other copyrighted characters. All creatures are original. |

**Consequences for you:**
- Every change must be verifiable **by CI**, because Nines can't build locally. Keep the build green.
- Nines can only report bugs via screenshots and words. Build strong **in-app diagnostics** (see §11).
- Any capability that might be blocked by the signing setup (HealthKit, app groups for widgets, increased memory limit, background modes) must be **feature-flagged and degrade gracefully**, and must be verified in an early test build.

---

## 3. Tech stack

- **Language/UI:** Swift 6, SwiftUI, iOS 17.0+ deployment target (iPhone 15 ships with 17; he's on 26 — use `if #available` for newer APIs).
- **Project generation:** **XcodeGen** (`project.yml`). Do **not** commit hand-edited `.xcodeproj` files; CI generates the project.
- **Architecture:** Feature modules as Swift packages under `Packages/` or folders under `Ninth/Features/`. MVVM-ish with `@Observable` models. Dependency container passed via `Environment`.
- **Local database:** **GRDB (SQLite)** — fast index/cache of everything (items, events, health snapshots, creature state, embeddings). The DB is **rebuildable from the vault** (vault = source of truth for notes; DB = index + app state).
- **Local LLM:** **llama.cpp** via a Swift package (e.g. official `llama.cpp` XCFramework / `LLM.swift`-style wrapper) running a **GGUF** model with Metal acceleration.
  - Default model: **Qwen2.5-1.5B-Instruct Q4_K_M** (~1 GB). Fallback: **Llama-3.2-1B-Instruct Q4_K_M** or **Qwen2.5-0.5B** if memory is tight.
  - **Do not bundle the model in the IPA.** Download on first launch (one time, user-confirmed, Wi-Fi recommended) from Hugging Face into `Application Support/Models/`, verify SHA256. Also allow importing a `.gguf` from the vault/Files (`Ninth/System/Models/`) so models are swappable.
  - Abstract behind `protocol LanguageModel` so models can be swapped/upgraded (future iPhone → bigger model, or Apple Foundation Models on a Pro/newer device).
- **Embeddings / semantic search:** small GGUF embedding model (e.g. `nomic-embed-text` / `bge-small` GGUF) via llama.cpp, or Apple `NLEmbedding` as fallback. Stored in SQLite; cosine search in Swift (or `sqlite-vec` if easy).
- **Apple on-device frameworks (free, work on iPhone 15):**
  - `Speech` (on-device speech-to-text), `AVFoundation` (voice notes)
  - `Vision` (text recognition from photos/screenshots, image classification, subject lift for stickers)
  - `NaturalLanguage` (language/date/entity tagging), `NSDataDetector` (dates, links, addresses)
  - `EventKit` (Calendar + Reminders), `HealthKit`, `CoreLocation`, `WeatherKit` *(needs entitlement — fall back to Open-Meteo free API if blocked)*
  - `UserNotifications` (local only), `WidgetKit`, `ActivityKit` (Live Activities), `AppIntents` (Siri + Shortcuts + widget interactivity), `BackgroundTasks`
  - `JavaScriptCore` (sandboxed add-ons, §9)
  - `LocalAuthentication` (Face ID lock)
- **Vault access:** User picks the vault folder once with `UIDocumentPickerViewController` (folder mode); store a **security-scoped bookmark**. Use `NSFileCoordinator` for reads/writes (iCloud-safe). Handle not-yet-downloaded iCloud files (`startDownloadingUbiquitousItem`).
- **Dependencies:** Swift Package Manager only. Keep the list short and justified in `docs/DEPENDENCIES.md`.

---

## 4. Repo layout

```
/
├── CLAUDE.md                  ← this file
├── docs/
│   ├── PLAN.md                ← roadmap + current status (keep updated)
│   ├── DECISIONS.md           ← ADR-style log of decisions
│   ├── DEPENDENCIES.md
│   ├── VAULT_SPEC.md          ← exact vault folder + note formats
│   ├── ADDONS.md              ← add-on API reference
│   └── TESTING_ON_DEVICE.md   ← checklists Nines runs after each build
├── project.yml                ← XcodeGen
├── Ninth/
│   ├── App/                   ← entry, DI container, routing, theme
│   ├── Core/                  ← DB, Vault, AI, Notifications, Diagnostics, Settings
│   ├── Features/
│   │   ├── Home/              ← Ninth screen (creature + briefing + capture)
│   │   ├── Capture/
│   │   ├── Brain/             ← search, ask, memory, linked notes
│   │   ├── Uni/
│   │   ├── Body/
│   │   ├── Food/
│   │   ├── Money/
│   │   ├── Creature/
│   │   ├── Fun/
│   │   ├── Recaps/
│   │   └── Settings/
│   ├── Resources/             ← Assets.xcassets, sounds, fonts, prompts/
│   └── Entitlements/
├── NinthWidgets/              ← WidgetKit + Live Activities extension
├── NinthTests/                ← unit tests (run in CI)
├── Assets-src/                ← raw generated art + prompts used (see §13)
└── .github/workflows/
    ├── build.yml              ← build unsigned IPA + run tests
    └── release.yml            ← on tag: build + GitHub Release with IPA
```

---

## 5. Build & install pipeline (CI is the only build machine)

### `build.yml` (on push to any branch + PR)
1. `runs-on: macos-latest` (pin Xcode version with `maxim-lobanov/setup-xcode` or `xcode-select`).
2. `brew install xcodegen` → `xcodegen generate`.
3. Resolve SPM packages (cache `~/Library/Developer/Xcode/DerivedData` and SPM cache).
4. Run unit tests on an iOS Simulator (`xcodebuild test`).
5. Build for device, unsigned:
   ```
   xcodebuild -scheme Ninth -configuration Release -sdk iphoneos \
     -destination 'generic/platform=iOS' \
     CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
     -derivedDataPath build archive -archivePath build/Ninth.xcarchive
   ```
6. Package: `Payload/Ninth.app` (include the widget extension in `PlugIns/`) → zip → `Ninth-<version>-<shortsha>.ipa`.
7. Upload as an Actions artifact.

### `release.yml` (on tag `v*`)
- Same build, then create a **GitHub Release** with the `.ipa` attached, so Nines can download it directly from his phone and open it in FlareStore.
- Release notes = the "What's new / What to test" section from `docs/PLAN.md`.

### Rules
- Bump `CFBundleShortVersionString` + build number on every release (derive build number from `GITHUB_RUN_NUMBER`).
- Entitlements files must be present in the bundle so FlareStore can sign with them; any entitlement the signing cert can't grant must not crash the app.
- Keep macOS minutes low: cache aggressively, skip tests on docs-only commits (`paths-ignore`).
- If the repo is private, mention build-minute usage in PR summaries.

---

## 6. Ninth: the companion ("second me")

### 6.1 Personality
- Ninth is **Nines' second self**: knows his schedule, habits, people, places and history; speaks casually; teases lightly; is honest (will tell him when he's behind on something) but never mean or guilt-trippy.
- Personality is defined in the vault at `Ninth/Brain/Personality.md` and editable. Ship a good default.
- Ninth can be **ambient** (widget lines, notifications, reactions) or **conversational** (Ask Ninth chat).

### 6.2 The creature

> **Superseded (ADR-0022):** the creature is now a **pixel life RPG where Nines is the hero** — procedural pixel avatar, levels, skills (Study/Fitness/Craft/Spirit = the old Mind/Body/Spark/Bond XP), auto-tracked quests, achievements and gear. The XP sources in §6.3 still apply. The text below is kept for history.

- On first launch Nines picks **1 of 3 original starters** (working names/themes — final names and designs TBD, see §15):
  - **Mind** — planning, uni, learning
  - **Body** — gym, jogging, movement, sleep
  - **Spark** — music, making things, fun, pranks
- **Stats:** Mind XP, Body XP, Spark XP, Bond (how much Nines interacts), plus hidden traits (night owl, explorer, consistent, chaotic…).
- **Evolution:** 4 stages per line (Baby → Teen → Adult → Final). Evolutions **branch** on the *mix* of XP and traits, so the same starter can end in different forms (e.g. Body starter with high Mind → "Scholar-athlete" form). Define the evolution tree as data (`Resources/creatures.json`, overridable from the vault).
- **Pacing:** small visual changes weekly (accessories, colour shifts), stage evolutions at big milestones (end of trimester, big XP thresholds, special events). Must still have things to unlock after years.
- **Secret / rare forms:** weird streaks (lots of 3am notes → night form; rain jogs → storm form; many food spots → foodie form).
- **Moods:** reacts to time of day, weather, sleep, recent activity, upcoming deadlines. Lazy-and-dramatic (never sad/dying) when Nines hasn't moved in a while.
- **Never dies, never loses progress.**
- Creature appears on Home, in widgets, Live Activities, notifications and shareable cards.

### 6.3 XP sources (automatic where possible)
| Action | XP |
|---|---|
| Attending a class (calendar event passes + optional location check) | Mind |
| Finishing a deadline / quest | Mind (+ bonus if early) |
| Workout or jog (from Apple Health) | Body |
| Steps, sleep consistency | Body |
| Capturing a song idea / creative note | Spark |
| Trying a new food spot | Spark |
| Using pranks / fun features | Spark |
| Talking to Ninth / capturing anything | Bond |
| End-of-trimester chapter close | Big bonus + evolution check |

---

## 7. Features (full list, grouped)

> Every feature: works offline, writes its durable data to the vault where it makes sense, indexes into SQLite, and has a Ninth "voice" line.

### 7.1 Home ("Ninth" screen)
- Creature with live mood/animation.
- **Now card:** next class (name, room, time left, "leave by"), next deadline, weather for the walk.
- **Today briefing** (AI-written, cached): classes, due soon, body suggestion, one fun line.
- **Big capture button:** tap = type, hold = talk, swipe = camera.
- Quick actions row (Ask, Eat, Move, Focus, Fun).

### 7.2 Capture (the core loop)
- Inputs: text, voice (on-device transcription), photo, screenshot, share sheet extension, clipboard suggestion, Siri/Shortcuts ("Hey Siri, add to Ninth").
- **AI router:** classify into `task | deadline | event | note | idea | song_idea | place | person | expense | workout | food | journal` + extract dates/times/subjects/people/places. Use `NSDataDetector` + rules first, LLM for the rest, with a JSON schema and a deterministic fallback if the LLM output is invalid.
- Always show a **one-tap confirm/edit card** ("Got it: DSA assignment, due Fri 5pm, remind Thu night?").
- Writes a Markdown note into the right vault folder + creates reminders/notifications.
- **Inbox** for anything Ninth isn't sure about.

### 7.3 Brain (second brain / memory)
- **Ask Ninth:** chat with the local LLM using **RAG** over the vault + DB (semantic search + keyword + recency), with citations to notes ("from `Uni/DSA/Quiz 3.md`").
- **Universal search:** notes, photos (OCR text), voice note transcripts, PDFs in the vault.
- **Linked memory:** auto `[[wikilinks]]` for known people, places, subjects, projects (compatible with Obsidian graph).
- **People & places notes:** lightweight profiles that grow as things are mentioned.
- **Daily note:** Ninth appends a short AI recap each night to `Journal/YYYY-MM-DD.md`.
- **Weekly review:** Sunday night summary (done, missed, body, food, money, highlights) + a question for next week.
- **On this day:** what happened a week / month / trimester / year ago.
- **Pattern insights** (data-science corner): correlations Ninth finds from his own history, e.g. "you skip the gym after 4-hour class days", "DSA assignments take you ~2 days longer than planned", "you sleep later before Valorant nights". Show as cards with small charts; let Nines dismiss or pin them.

### 7.4 Uni
- **Trimester = Chapter.** Create a chapter with dates; add subjects (code, name, lecturer, tutor, sections, rooms).
- **Timetable** with rooms; next class on widget + Live Activity countdown.
- **Calendar import:** read events from iPhone Calendar via EventKit (if he adds his MMU Outlook account to iOS Calendar, Ninth uses it; otherwise manual/OCR).
- **Timetable from screenshot:** OCR a timetable image → proposed timetable to confirm.
- **Deadlines from screenshots/announcements:** OCR → extract due date, subject.
- **Deadline system:** smart reminder ladder (e.g. 7d, 3d, 1d, morning-of), adjusted to his past behaviour.
- **Attendance guard:** tracks attendance per subject, warns before falling under the minimum required (configurable %).
- **Grade calculator:** assessment weights + scores → "need X% in final for A".
- **Lecture vault:** PDFs/slides dropped in `Uni/<Subject>/Materials/` get indexed; ask questions about them.
- **Quiz me:** AI-generated flashcards from notes/slides, spaced repetition.
- **Group projects:** members, who owes what, due dates.
- **Exam boss mode:** exams appear as bosses; prep quests "damage" them; creature reacts.
- **Chapter close:** archive subjects + grades + notes into `Uni/Archive/<Trimester>/`, generate a season recap, evolution check.

### 7.5 Body (gym, jogging, weight)
- **Apple Health import:** workouts (Lyfta and Strava write to Health), steps, active energy, sleep, body weight (optional), resting HR.
- **Readiness:** simple score from sleep + recent load → suggests rest / light jog / full workout.
- **Tiny missions:** daily small, doable move suggestion ("10-min walk after dinner", "just put on shoes and do 5 minutes"). Showing up counts.
- **Jog motivation:** routes remembered (from Health workout routes if available), "good window" suggestion (weather + free time), run-walk intervals.
- **Gentle weight trend:** weekly moving average only, hidden by default, no daily numbers on Home, supportive language only.
- **Meal snaps:** photo log + AI description; lighter-meal suggestions. No calorie targets by default.
- **PC guilt-trip hook** (later, §8.3): desktop pet knows if he skipped.

### 7.6 Food
- **Places list** in vault (`Food/Places/*.md`): name, area, cuisine, price, who liked it, last visited, notes.
- **"Where should we eat?"**: filters (mood, budget, distance, cuisine, "not had recently") + AI pick with reasoning + a spin wheel mode.
- **Swipe mode** (two people on one phone, pass-the-phone): both swipe, show matches.
- **Fridge → meal:** photo or list of ingredients → simple meal ideas (local LLM).
- **Food diary:** visits auto-logged when he captures a place or receipt.

### 7.7 Money (light)
- Quick spend log (one-tap common buys, receipt OCR).
- Weekly "safe to spend" number.
- Spending patterns in weekly review.
- Possible future link to his MeloFlow project (not v1).

### 7.8 Daily helpers
- **Focus mode:** study/gaming timer; creature waits with you; Spark/Mind XP.
- **Routines** (`Ninth/Brain/Routines.md`): morning/night/leaving-for-campus flows, written in plain language and parsed by Ninth.
- **"Leaving for campus" checklist** generated from what's due today (laptop, lab coat, charger…).
- **Location reminders:** "when I get home, remind me…" (CoreLocation region monitoring).
- **Music corner:** quick riff/hum recorder, lyric notes, song-idea tags per song project.

### 7.9 Fun & show-off
- **Creature cards:** shareable images with stats, form, evolution history.
- **Season recap:** animated end-of-trimester story (Wrapped-style), exportable video/images.
- **Monthly recap card.**
- **Mini-games:** 2–3 quick original games starring his creature (endless runner / reaction / memory), daily challenge score.
- **Prank kit (Vexel spirit):** fake "phone hacked" screen, fake glitch, fake notification composer, fake low-battery — all **local, harmless, clearly exit-able**, never sends anything.
- **Secret evolutions & easter eggs.**

### 7.10 Alive-ness
- Widgets (small/medium/large + lock screen): creature + next class / next deadline / today focus. Interactive buttons via AppIntents (quick capture, mark done).
- **Live Activity:** next class countdown, focus timer, jog timer.
- Smart local notifications in Ninth's voice, rate-limited (max N/day, quiet hours).
- Haptics + subtle sounds.

---

## 8. Obsidian vault & sync

### 8.1 Vault structure (create on first link, never overwrite user files)
```
<Vault>/
├── Ninth/
│   ├── Brain/
│   │   ├── Personality.md     ← how Ninth talks
│   │   ├── About Me.md        ← facts Nines wants Ninth to know
│   │   ├── Rules.md           ← if-this-then-that rules
│   │   ├── Routines.md
│   │   ├── Quests.md          ← custom quest types & rewards
│   │   └── Prompts/           ← overridable system prompts
│   ├── Creature/              ← state snapshot, evolution log
│   ├── Addons/                ← *.js add-ons + manifest (§9)
│   ├── Inbox.md
│   └── System/
│       ├── Models/            ← optional .gguf files
│       ├── Logs/              ← diagnostics (§11)
│       └── Backups/
├── Journal/YYYY-MM-DD.md
├── Uni/<Trimester>/<Subject>/...  and Uni/Archive/
├── Body/
├── Food/Places/
├── Money/
├── People/
├── Places/
├── Ideas/
└── Music/
```

### 8.2 Note format
- YAML frontmatter with stable `ninth_id`, `type`, `created`, `updated`, plus type-specific fields (`due`, `subject`, `status`, `place`, …). Body is free Markdown.
- Ninth must **preserve** any content Nines adds by hand. Round-trip safe: parse → modify frontmatter/section → write back without destroying formatting.
- Detect external edits (file modification dates + coordinated reads) and re-index.
- Conflict policy: vault wins for content; DB wins for app-only state (XP, creature). Keep `.conflict` copies rather than overwriting.
- Full spec in `docs/VAULT_SPEC.md` (write it in phase 1).

### 8.3 PC link (later phase)
- Integrate with Nines' existing **desktop pet** (need its repo/tech first). Preferred: both read/write a shared state note in the vault (`Ninth/Creature/state.md` or JSON) via iCloud. Alternative: local Wi-Fi sync (Bonjour) when at home.
- Desktop pet shows Ninth's mood (e.g. lazy if no workout today).

---

## 9. Self-evolution (three levels)

> Features are **modules** (tab / More / hidden, Home cards reorderable) and add-ons install + auto-update from `addons-library/index.json` via the in-app add-on store (ADR-0024). Regenerate the index with `scripts/build-addons-index.py` whenever you add or bump an add-on.


1. **Rules & routines (LLM-written):** Nines says "remind me to stretch after every jog" → Ninth writes a structured rule into `Ninth/Brain/Rules.md` (human-readable Markdown with a fenced YAML block). A rule engine evaluates triggers (time, calendar, health event, capture type, location, creature event) → actions (notify, create task, award XP, run add-on, say line).
2. **Add-ons (no reinstall):** JavaScript files in `Ninth/Addons/<name>/` with `manifest.json` (name, version, permissions, entry points). Run in **JavaScriptCore** with a **capability-based, permissioned API** (`ninth.notes.query`, `ninth.notify`, `ninth.ui.card(...)` rendering a small declarative UI schema, `ninth.ai.complete`, `ninth.creature.xp`, storage). No network, no file access outside the API, time/memory limits, user approval on first run and on permission changes. Nines asks Claude (you) for an add-on → you write it into `addons-library/` in the repo and he copies it to the vault (or you document how).
3. **Native features:** require code changes → normal Claude Code → CI → FlareStore loop.

The local LLM must **not** generate executable add-on code on-device (too unreliable/unsafe). It may only write rules (validated against a schema).

---

## 10. AI design

- **Model service** (`Core/AI`): load/unload model lazily, single inference queue, streaming tokens, cancel support, memory-pressure handling (unload on warning), thermal awareness.
- **Context budget:** small models have short effective context — build prompts tightly: system prompt (personality) + compact "Nines profile" + retrieved snippets (top-k) + task.
- **Structured output:** JSON schemas + grammar-constrained sampling (llama.cpp GBNF) for routing/extraction. Always validate, always have a non-AI fallback.
- **Prompt files** in `Resources/prompts/*.md`, overridable from `Ninth/Brain/Prompts/`.
- **Caching:** briefings, recaps and dex-style lines generated in background (BGProcessingTask / when charging) and cached.
- **Honesty:** Ninth says "I'm not sure" instead of inventing; cite notes when answering from memory.
- **Evaluation:** keep a small test set (`NinthTests/AIFixtures/`) of capture sentences → expected routes, run the deterministic parts in CI; LLM outputs tested on device via a hidden debug screen.

---

## 11. Diagnostics (critical — Nines can't use Xcode)

- **In-app debug screen** (hidden: tap version 7 times in Settings): logs, feature flags, entitlement/permission status (Health, Calendar, Notifications, app group, memory limit), model status (loaded, tokens/sec, RAM), vault status, DB stats, last errors.
- **"Report a bug" button:** generates a Markdown report (device, iOS, app version, build SHA, recent logs, failing feature, steps) → copies to clipboard **and** writes to `Ninth/System/Logs/bug-<timestamp>.md` so he can paste it straight into Claude Code.
- Structured logging (`os.Logger` + rolling file log). Crash breadcrumbs written on next launch.
- **Capability probe** on first launch of each build: tests HealthKit availability, app group container, notifications, Live Activities, model load at chosen size → shows a clear checklist and stores results.

---

## 12. Privacy & safety

- Everything local + his own iCloud. No analytics, no telemetry, no network calls except: model download, optional weather API, iCloud (system), the update/add-on check against this GitHub repo, and the Eat food finder (Apple Maps, OpenStreetMap Overpass, optionally Google Places with Nines' own Keychain-stored key — ADR-0023).
- Optional **Face ID lock** for the app and for sensitive sections (Body weight, Journal, Money).
- Pranks are purely local visuals and always exit with a clear gesture.
- Health language: supportive, no shaming, no extreme diet advice.

---

## 13. Art & assets

- All creature and UI art is **original**, generated with third-party image tools (Nines' choice) and committed to `Ninth/Resources/Assets.xcassets`.
- Keep the **prompts and source images** in `Assets-src/` with a `README.md` per asset set, so the style can be reproduced for new evolutions/forms later.
- Required sets (track in `docs/PLAN.md`):
  - 3 starters × 4 stages × base form, + branch forms (start with 1 branch per stage, expand later)
  - Moods per creature (idle, happy, lazy/dramatic, sleepy, hyped, studying, eating) — or a single sprite + overlay accessories to save art
  - App icon (light/dark/tinted), widget backgrounds, empty states, badges, boss icons
- Use placeholder art (SF Symbols / simple shapes) until real art lands. Never block a feature on art.
- Art style: **TBD** (see §15). Keep a consistent palette in `Theme.swift`.

---

## 14. Roadmap (phases)

Each phase ends with a **tagged release**, release notes, and a "What to test" checklist in `docs/TESTING_ON_DEVICE.md`.

- **Phase 0 — Pipeline & probes**
  - XcodeGen project, CI build + unsigned IPA + GitHub Release.
  - Hello screen + **capability probe** + debug screen + bug report.
  - Download & run the small LLM on device; show tokens/sec. Confirm memory limits under FlareStore signing.
- **Phase 1 — Core brain**
  - Vault linking, VAULT_SPEC, note read/write, indexer, SQLite.
  - Capture (text + voice) → AI router → confirm card → vault note + reminder.
  - Inbox, local notifications, morning briefing.
  - Starter selection + basic creature (placeholder art) + XP.
- **Phase 2 — Uni**
  - Chapters, subjects, timetable, EventKit import, OCR for timetable/deadlines, deadline ladder, attendance guard, grade calculator.
  - Widgets + Live Activity for next class.
- **Phase 3 — Ask Ninth**
  - Embeddings, semantic search, RAG chat with citations, universal search incl. OCR'd images and PDFs.
  - Daily note + weekly review.
- **Phase 4 — Body**
  - HealthKit import, Body XP, readiness, tiny missions, jog windows, gentle weight trend, meal snaps.
- **Phase 5 — Creature for real**
  - Real art, evolution tree, moods, secret forms, creature cards, exam bosses.
- **Phase 6 — Food & Money**
  - Places, eat picker, swipe mode, fridge→meal, spend log, safe-to-spend.
- **Phase 7 — Self-evolution**
  - Rules engine + rules written by Ninth, routines, then JavaScriptCore add-ons + `addons-library/`.
- **Phase 8 — Fun & recaps**
  - Mini-games, prank kit, monthly + season recaps, On this day, pattern insights.
- **Phase 9 — Integrations**
  - Siri/Shortcuts everywhere, share extension, location reminders, focus mode, music corner, desktop pet link.

---

## 15. Open decisions (ask Nines before finalising these)

1. Final names, themes and look of the 3 starters (working: Mind / Body / Spark).
2. Creature style: animals, spirits, robots, something weirder.
3. Art style: pixel / cute 2D / hazy-dreamy shoegaze / other.
4. Overall UI vibe (colours, fonts, dark-first?).
5. Repo public or private (affects free macOS CI minutes).
6. Whether his MMU Outlook account can be added to iOS Calendar.
7. Desktop pet tech + repo, for the PC link.
8. Which image generation tool he'll use for assets.

Record answers in `docs/DECISIONS.md`.

---

## 16. How to work (rules for Claude Code)

1. **Start every session** by reading `CLAUDE.md`, `docs/PLAN.md` and `docs/DECISIONS.md`. End every session by updating `docs/PLAN.md` (status, what's next, what Nines should test).
2. **Ask before assuming** on anything in §15 or anything that changes UX meaningfully — Nines prefers clarifying questions over guesses.
3. **Small, shippable steps.** Every PR must build in CI. Never leave `main` broken.
4. **Write for a phone-only owner.** Explain results in plain language; give exact tap-by-tap test steps; tell him exactly which release to install.
5. **Feature flags** for anything risky or entitlement-dependent; graceful fallbacks always.
6. **Tests:** unit-test parsers, router rules, vault round-tripping, rule engine, evolution logic, grade/attendance maths. Keep them fast.
7. **No secrets, no API keys** in the repo or app.
8. **Don't add dependencies** without noting why in `docs/DEPENDENCIES.md`.
9. **Respect the vault:** never delete or rewrite user-authored content; back up before migrations (`Ninth/System/Backups/`).
10. **Performance:** app launch < 1s to Home (model loads lazily), no UI jank during inference, watch battery/thermals.
11. **Accessibility:** Dynamic Type, VoiceOver labels, sufficient contrast.
12. **Tone of all user-facing text:** Ninth's voice — casual, warm, a little cheeky, never guilt-tripping.
