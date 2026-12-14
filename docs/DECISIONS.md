# Decisions (ADR log)

Newest first. Format: context → decision → consequences.

---

## 2026-12-14 — ADR-0025: Ninth becomes Nyx (Jarvis-style assistant with her own voice)

**Context.** Nines revived his old project **Nyx** (old name Niki): "a jarvis on my phone" with its own
local AI and its own trained voice, a female avatar, same features. He confirmed the voice clips come from
a real person who agreed, chose **friendly, not flirty**, **Nyx on Home while he levels up**, and a **free
Colab notebook** for voice training.

**Decision.**
- App name **Nyx** everywhere a person sees it (display name, all strings, notifications, Siri, FlareStore source).
  Bundle id, Xcode target and repo stay `ninth` so updates install over the old app and data is kept.
- Vault folder `Ninth/` is moved to `Nyx/` once (coordinated move, never merged or overwritten).
- Nyx's personality: playful, warm, curious, cosmic/cozy metaphors, "quick, clear, no fluff"; never flirty.
  Her idle/poke lines are her own dataset lines (friendly subset).
- Avatar: procedural pixel Nyx (6 hair styles, 3 outfits, colours, accessories); RPG progress stays Nines'.
- Voice: Piper (VITS) fine-tuned in Colab on her clips (+ Whisper-split extra recordings), run on-device by
  sherpa-onnx; installs itself from `Nyx/System/Voices/*.zip`. Fallback: best female iOS voice.
  Voice audio and trained voices never go in the public repo.
- Talk mode: hold-to-talk on Home → on-device speech recognition → capture (tasks, deadlines, spends…) or
  Ask (questions) → answer spoken aloud.

---

## 2026-12-14 — ADR-0026: Lyfta/Strava-style visuals with open assets

**Decision.** Muscle maps use MIT-licensed body outlines (react-native-body-highlighter) recoloured in Nyx's
palette; exercise guides use public-domain photos + steps from free-exercise-db for all 93 exercises (Lyfta's own
art is proprietary). Muscle recovery = per-set fatigue fading linearly over 30–56 h by muscle group. Runs get a
Strava-style feed, pace-coloured routes with km markers, a heatmap, and routes of Strava runs read from Apple
Health. Eat gets a map with pixel pins.

---

## 2026-12-14 — ADR-0024: Modules + add-on store

**Context.** Nines wants Ninth "very modular" and to change it often without sideloading.

**Decision.** Every feature is an `AppModule`: it can be a tab (up to 3 between Ninth and More),
live under More, or be hidden (data kept). Home cards can be reordered/hidden. New behaviour ships
as JavaScriptCore add-ons through an in-app **add-on store** that reads
`addons-library/index.json` from the repo's default branch (raw.githubusercontent.com), installs
into `Ninth/Addons/` and auto-updates library add-ons every 6 h. Approval is per permission set
(CLAUDE.md §9.2): updates with the same permissions run straight away, new permissions ask again.
Add-ons Nines writes himself are never touched. `scripts/build-addons-index.py` regenerates the index.

**Consequences.** Native features still need a build, but those arrive through the FlareStore
source automatically (ADR-0020).

---

## 2026-12-14 — ADR-0023: Eat finds places by itself (Maps + OpenStreetMap, optional Google)

**Context.** "I don't want to manually kick in stuff… find places on Google or other sources…
niche places." Google Places has the most complete, current data but needs an API key with billing.

**Decision.** The Eat screen searches automatically on open: Apple Maps (`MKLocalSearch`) +
OpenStreetMap Overpass (free, strong on small local spots), merged and de-duplicated, chains hidden by
default, "Hidden gems" ranking (high rating, few reviews, not a chain, close). Google Places (New) is
an **optional provider** when Nines pastes his own key; it is stored only in the Keychain — a
deliberate, user-entered exception to "no API keys" (CLAUDE.md §2/§16.7: nothing in the repo or app
binary). Visits log themselves via `CLVisit` (≥15 min at a food POI; needs "Always" location).

**Privacy.** Searching sends approximate location to Apple, the Overpass server and (if keyed)
Google — an addition to CLAUDE.md §12's network list, explained in the Food finder settings.

---

## 2026-12-14 — ADR-0022: Pixel life RPG replaces creature taming

**Context.** Nines: creature taming felt "lame… no wow"; chose **Pixel life RPG (you)**.

**Decision.** Nines is the hero: a procedural 26×30 pixel sprite (skin, hair style + colour,
hoodie, gear) drawn by `Shared/HeroSprite.swift`, so Live Activities draw the same hero from an
appearance code (`hero:…`). Old XP carries over (stats become skills: Mind→Study, Body→Fitness,
Spark→Craft, Bond→Spirit). Levels use a growing curve (years of headroom); gear unlocks from skill
levels; ~17 achievements; daily + weekly **quests are derived from XP events Ninth already records**,
so they track and pay out by themselves — nothing to tick (CLAUDE.md principle 3). Evolutions are
retired; level-ups get the celebration. Games stay but are hidden by default (Customize).

---

## 2026-12-14 — ADR-0021: Train tab = gym log + run tracker

**Decision.** Built-in Lyfta/Hevy-style gym logging (93-exercise library, programs, prefilled
progression, PRs + e1RM, rest timer Live Activity, plates, CSV import from Hevy/Strong/Lyfta) and a
Strava-style GPS run tracker (splits, PBs, voice cues, run-walk intervals, route map). Both save to
Apple Health and the vault (`Body/Workouts`, `Body/Runs`) and award Fitness XP.

---

## 2026-12-14 — ADR-0020: Updates through a FlareStore source

**Decision.** Every green build publishes a test release and updates a permanent `source` release
holding `apps.json` (AltStore-style). Nines adds
`https://github.com/ninesunit/Ninth/releases/download/source/apps.json` in FlareStore once; new
builds then show up as updates. Version = `0.2.<run number>`. The DB, settings and models are backed
up to the vault so a reinstall restores everything and never re-downloads the model.

---

## 2026-12-14 — ADR-0019: Uni from a folder, briefings, sounds

**Decision.** Nines links his iCloud trimester folder once; Ninth reads PDFs/Office files/images
(teaching plans, timetables), auto-creates subjects and assessments, and re-scans for new
trimesters. Calendar changes (replacement/cancelled classes) are detected per occurrence and
announced. Morning + night briefing times are configurable. Chiptune sound effects are synthesized
at runtime (no audio assets).

---

## 2026-12-14 — ADR-0018: What FlareStore signing grants (from the Phase 0 capability check)

**Evidence.** Nines' capability check on build 0.2.0 (14), iPhone 15, iOS 27.2.1:
memory limit ≈ 4.0 GB (increased-memory-limit granted), HealthKit entitlement OK, Live
Activities enabled, on-device speech, Metal (Apple8), OCR, Face ID, iCloud signed in, background
refresh — all OK. **App Group: not granted.**

**Decision.**
- Health features (Phase 4) are fully on. The 1.5B model has plenty of headroom.
- Without an App Group, the home-screen widget can't read Ninth's data, and a share extension
  couldn't hand captures to the app. So: the widget stays simple, and the rich glanceable
  surface is **Live Activities** (data is passed directly by the app — next class, focus, jog,
  with the creature sprite bundled in the extension). Capture from anywhere goes through **App
  Intents** (Siri / Shortcuts / Action Button), which run in the app process.
- Re-check if FlareStore's signing changes; the probe reports App Group on every new build.

---

## 2026-12-14 — ADR-0017: Building the whole app before polishing

**Context.** Nines: "finalize the entire app and then we'll iron out the kinks".

**Decision.** Phases 1b–9 were built in one pass (core services → screens), each layer
green in CI with unit tests for all pure logic. Navigation became five tabs (Ninth, Brain,
Uni, Body, More). CI now takes demo-data screenshots of every main screen and attaches them to
each test release, so the UI can be reviewed and polished without a device.

**Consequences.** Next sessions are polish + fixes driven by Nines' on-device feedback.

---

## 2026-12-14 — ADR-0016: Search, embeddings and weather

- **Index:** GRDB/SQLite with FTS5 (porter) for keywords; incremental by file mtime, so edits
  made in Obsidian are picked up on the next refresh.
- **Semantic search:** Apple `NLEmbedding` sentence vectors (on-device, no download) stored per
  ~400-char chunk; brute-force cosine is fine at personal-vault scale.
- **Ask Ninth:** retrieval (keyword + meaning + recency) → top passages numbered in the prompt →
  answer must cite `[n]`; without a model it shows the matching notes instead.
- **Weather:** Open-Meteo (free, no key), behind `flag.weather`, used only for jog windows.

---

## 2026-12-14 — ADR-0015: Automatic test releases

**Context.** Getting the IPA from Actions artifacts on a phone means Safari, a zip and unzipping.

**Decision.** `build.yml` has a `test-release` job: every successful build from a push (or a manual
run) publishes a GitHub **pre-release** tagged `v<version>-beta.<run number>` with both IPAs and
notes (latest change + the PLAN release notes). Pull-request runs and tag builds don't. Only the 5
newest test releases are kept (older ones and their tags are deleted). `release.yml` ignores
`-beta.` tags; real phase releases stay `v0.1.0`, `v0.2.0`, …

---

## 2026-12-14 — ADR-0014: Phase 1 build order and the on-phone vault

**Decision.**
- Phase 1 ships in two steps. **1a** (this PR): vault layer, capture → router → confirm card →
  note + reminders, Inbox, starter + XP + evolution, Home, morning briefing, calendar + bridge.
  **1b**: GRDB/SQLite index of the whole vault, LLM fallback for low-confidence routing (GBNF),
  re-indexing on external edits. Until 1b, a light frontmatter scan of `Tasks/`, `Events/`,
  `Uni/Deadlines/` and `Ninth/Inbox.md` drives Home.
- Without a linked vault Ninth still works: notes go to `Documents/NinthVault` with the same layout
  (zero-friction capture beats a setup step). Linking later can copy them across.
- The morning briefing is template-written in 1a; the local model rewrites it in Phase 3.

---

## 2026-12-14 — ADR-0013: Calendar bridge accepted

**Context.** Nines' assistant can read his email and write to Google Calendar.

**Decision.** Events on a calendar named **Ninth** (name editable in Settings › Calendar) are
imported once each as deadline notes (`source: calendar:Ninth`) with the reminder ladder.
Imported event keys are remembered so nothing is imported twice. Feature-flagged
(`flag.calendarBridge`).

---

## 2026-12-14 — ADR-0012: Starters and names

**Context.** §15.1. Nines asked for made-up, Pokémon-style names.

**Decision.** Three original lines, four stages each. Every name was checked against the full
Pokémon species list (PokeAPI): none matches, none is within 2 letters of a real one.

| Line | Stage 1 | Stage 2 | Stage 3 | Stage 4 | Concept |
|---|---|---|---|---|---|
| Mind | Wickling | Lumoth | Inklume | Archivoth | arcane ninja moth: wick-flame chick → rune-winged ninja → spellbook-winged lantern warrior |
| Body | Pebblit | Dashdillo | Strydillo | Bouldash | magma titan armadillo: cracked-shell kid → ember sprinter → molten brawler → volcanic titan |
| Spark | Fuzzlet | Riffolotl | Ampolotl | Hazelotl | spectral sound-knight axolotl: spark-gill kid → pick-blade tail → cable-whip warrior → violet-flame knight |

Evolution thresholds (total XP): 600, 2500, 8000. Data in `Ninth/Resources/Data/creatures.json`.
Branch forms and secret forms come in Phase 5.

**Revised 2026-12-14:** Nines wants the designs cooler — sleek, powerful, battle-ready (think the
best modern starter final forms) while staying original. Sprites move to a ~64 px grid with glowing
elemental accents; babies are confident rather than cute. Prompts describe the qualities, never
existing characters.

---

## 2026-12-14 — ADR-0011: One aesthetic, pixel creatures

**Context.** §15.4. Nines: only the creatures are pixel art, but the same aesthetic throughout.

**Decision.** Creatures: ~48 px native sprites, Long Distance's shared palette (35 colours incl.
outline `#231a2e`), 1 px dark outline, nearest-neighbour scaling. UI: normal system fonts for
readability, but the same palette, flat fills, 2 pt dark outlines and a hard offset "pixel" shadow
on cards and buttons (`Theme.swift`, `.card()`, `PixelButtonStyle`). Light and dark mode both
supported (not dark-only).

Art pipeline: ForgeGUI render (style *Ninth creatures — minimalist pixel*) →
`Assets-src/tools/pixelize.py --palette ninth` → asset catalog. Prompts in
`Assets-src/creatures/README.md`.

---

## 2026-12-14 — ADR-0010: Desktop pet = Long Distance (for the PC link, Phase 9)

**Context.** CLAUDE.md §15.7. The desktop pet is `ninesunit/long-distance-app`: an Electron app
(Windows) with a shared pixel-art cat. It runs peer-to-peer over an embedded Tailscale node,
keeps a local-first store with hybrid-logical-clock writes, and has no server.

**Decision (direction, not built yet).** Ninth does not join that peer-to-peer network
(no VPN on the phone, no extra network calls). The link goes through the vault instead:
Ninth writes a small state file (`Ninth/Creature/state.json`) to iCloud Drive, and Long Distance
reads it through iCloud for Windows. Open questions for Nines before Phase 9: does Ninth's mood
show only on his PC or on both computers, and does anything flow back to the phone.

---

## 2026-12-14 — ADR-0009: Uni calendar comes from the iPhone Calendar

**Context.** CLAUDE.md §15.6. Nines' eBwise and Outlook calendars already sync into Google
Calendar and into the iPhone's Calendar app.

**Decision.** Phase 2 reads classes and deadlines through EventKit (the iPhone Calendar), so
there's no Microsoft login, no Authenticator and no network. Building a timetable from a
screenshot (OCR) stays as a fallback, not the main path. Phase 2 needs a way to tell which
calendar is which (classes, eBwise deadlines, personal), picked once in settings.

---

## 2026-12-14 — ADR-0008: Creature and art style

**Context.** CLAUDE.md §15.2 and §15.3.

**Decision.**
- **Creatures:** creature-collector monsters in the spirit of the games Nines grew up with,
  but every design and name is original. No Pokémon names, designs or look-alikes (CLAUDE.md §2).
- **Art:** minimalist 2D pixel art, readable at a glance: small native sprites drawn on a true pixel
  grid, a small shared palette, a clear dark outline, and integer scaling with nearest-neighbour
  filtering (never blurry). Long Distance's art pipeline (`scripts/art/pixelize.py`: render →
  snap to pixel grid → fixed palette → transparent background) is the reference for producing
  sprites, so both apps can look like the same world.

**Still open:** sprite size and palette, whether the whole UI goes pixel or only the creatures,
the starter names and concepts (§15.1), the image tool (§15.8).

---

## 2026-12-13 — ADR-0007: Model integrity check (pinned hash, header fallback)

**Context.** CLAUDE.md asks for a SHA256 check after the model download. The session that
wrote Phase 0 couldn't reach huggingface.co to read the official hashes.

**Decision.** `ModelSpec.sha256` is optional. When it's nil, the downloader trusts the
`X-Linked-Etag` header Hugging Face sends on the `/resolve/` redirect (that header is the
LFS SHA256). If neither exists the file is kept and logged as "unverified". A manual
*Model hashes* workflow prints the official hashes so they can be pinned.

**Consequences.** The workflow has run and all three catalog models now have pinned
hashes (pinned always wins). The header fallback only matters for models added later
without a pinned hash. Re-run *Model hashes* when adding a model.

---

## 2026-12-13 — ADR-0006: Unit tests run on the simulator; llama.cpp built from source

**Context.** The official llama.cpp release XCFramework only has macOS + iOS-device slices,
so the app couldn't be built for the simulator to run unit tests.

**Decision.** CI builds `llama.xcframework` from source for `ios-device` + `ios-sim` with
llama.cpp's own `build-xcframework.sh`, at the tag pinned in `scripts/llama-version.txt`,
and caches it by tag + Xcode version. The framework is linked directly (not via SPM).

**Consequences.** The first build after a tag bump is slower (~10–20 min); others are
cached. Upgrading llama.cpp = edit `scripts/llama-version.txt` and fix any API changes in
`LlamaEngine.swift`. Recorded in `docs/DEPENDENCIES.md`.

---

## 2026-12-13 — ADR-0005: IPA is ad-hoc signed with its entitlements; a no-widget IPA too

**Context.** FlareStore re-signs the app. Re-signers read the requested entitlements from
the binary, but `CODE_SIGNING_ALLOWED=NO` builds carry none. Also unknown: whether
FlareStore handles the widget extension.

**Decision.** `scripts/package-ipa.sh` ad-hoc signs (`codesign -s -`) the frameworks, the
widget extension (App Group entitlement) and the app (App Group, HealthKit, increased
memory limit). It also writes a `-nowidgets.ipa` without `PlugIns/` as a fallback.

**Consequences.** If FlareStore refuses an entitlement, the probe shows it and the feature
degrades. If the main IPA won't install, use the `-nowidgets` one and report it.

---

## 2026-12-13 — ADR-0004: Identifiers

**Decision.** Bundle ID `com.ninesunit.ninth`, widget `com.ninesunit.ninth.widgets`,
App Group `group.com.ninesunit.ninth`. FlareStore may rewrite these when signing; the probe
reports whether the App Group actually works.

---

## 2026-12-13 — ADR-0003: Logs and bug reports go to Documents until the vault exists

**Decision.** Rolling log, bug reports and MetricKit crash reports are written to
`Documents/Logs` (visible in *Files › On My iPhone › Ninth*). Phase 1 moves bug reports to
the vault's `Ninth/System/Logs/` as CLAUDE.md §11 specifies.

---

## 2026-12-13 — ADR-0002: Repo is public

**Context.** CLAUDE.md §15.5 (affects free macOS CI minutes).

**Decision.** `ninesunit/Ninth` is public, so GitHub-hosted macOS minutes are free.
No secrets live in the repo (CLAUDE.md §16.7).

---

## 2026-12-13 — ADR-0001: Phase 0 placeholders for open design decisions

**Context.** CLAUDE.md §15 items 1–4 and 8 (starters, creature style, art style, UI vibe,
image tool) are not decided yet.

**Decision.** Phase 0 uses a neutral placeholder: an "egg" built from an SF Symbol with a
Mind/Body/Spark gradient, system colours, and a generated "9" app icon. Everything visual
goes through `Theme.swift` so the real look is a one-file change.

**Open (ask Nines):** none of §15.1–4 any more (ADR-0011/0012); §15.8 → ForgeGUI, Gemini as backup.
(§15.2/15.3 → ADR-0008, §15.6 → ADR-0009, §15.7 → ADR-0010.)
