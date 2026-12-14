# Ninth — Plan & status

> Updated at the end of every session. Phases come from CLAUDE.md §14.

## Current status

**All phases built (version 0.2.0), CI green.** Next: Nines tests on the phone, then polish.
Branch `claude/adoring-cray-qyj5uo`, draft PR into `main`. Every green build is a test release.

| Phase | What's in | Status |
|---|---|---|
| 0 Pipeline & probes | CI, IPA, test releases, capability probe, debug, bug report, AI Lab | ✅ tested on device |
| 1 Core brain | Vault link + spec, capture (text/voice) → router (+LLM fallback) → confirm → note + reminders, Inbox, briefing, starters + XP + evolutions, living creature | ✅ built |
| 2 Uni | Chapters, subjects from calendar, timetable, auto attendance + guard, grades + needed-on-final, exam bosses, flashcards (SM-2, AI or heuristic), screenshot OCR import, chapter close, bridge calendar, next-class Live Activity | ✅ built |
| 3 Ask Ninth | SQLite + FTS5 index, NLEmbedding semantic search, RAG chat with citations, universal search, daily recap, weekly review | ✅ built |
| 4 Body | HealthKit sync (workouts, steps, sleep, RHR, weight), Body XP, readiness, tiny missions, jog window (Open-Meteo), Face-ID-gated weekly weight trend | ✅ built |
| 5 Creature | 12 sprites, moods, living animations, evolutions, creature card, exam bosses | ✅ built (branch/secret forms: later) |
| 6 Food & Money | Places, picker, spin wheel, two-person swipe, fridge→meal, spend log, receipt OCR, safe-to-spend | ✅ built |
| 7 Self-evolution | Rules.md engine + “teach Ninth” (patterns or grammar-constrained AI), JavaScriptCore add-ons with permissions + `addons-library/` | ✅ built |
| 8 Fun & recaps | Hop Run, Quick Draw, Echo; prank kit; month card, season story; On this day; pattern insights | ✅ built |
| 9 Integrations | Siri/Shortcuts (Add, What's next, Log spend, Focus), location reminders, focus mode + Live Activity, music corner recorder | ✅ built (desktop pet link: later) |

### Known limits

- **App Group isn't granted by FlareStore** → the home-screen widget can't show Ninth's data and
  there's no share extension. Live Activities + Siri/Shortcuts cover those jobs (ADR-0018).
- Branch / secret evolution forms need art; the data model is ready.
- Desktop pet link (ADR-0010) waits on Nines.

## What's next

1. Nines installs the latest test release and runs the **full checklist** in
   `docs/TESTING_ON_DEVICE.md`; sends screenshots + bug reports.
2. Polish pass from his feedback and the CI screenshots (`screenshots.zip` on each test release).
3. Tag `v1.0.0-beta` once the daily loop feels right.

## Notes from the CI bring-up

- llama.cpp `b13209`'s `build-xcframework.sh` forgets `libvendor-wuffs.a`; `scripts/build-llama.sh`
  patches it in (no-op once fixed upstream). The framework is cached right after it builds.
- CI timings: first build ~25 min (llama.cpp from source), cached builds ~12 min.
- In the simulator test run, the probe reported "Missing com.apple.developer.healthkit
  entitlement" and carried on — the graceful-degradation path works.

## Phase checklist (from CLAUDE.md §14)

- [x] **Phase 0** — Pipeline & probes (CI green; device test pending)
- [ ] **Phase 1** — Core brain (1a built, 1b next) (vault, capture, router, inbox, notifications, briefing, starter + XP)
- [ ] Phase 2 — Uni
- [ ] Phase 3 — Ask Ninth (RAG)
- [ ] Phase 4 — Body
- [ ] Phase 5 — Creature for real
- [ ] Phase 6 — Food & Money
- [ ] Phase 7 — Self-evolution
- [ ] Phase 8 — Fun & recaps
- [ ] Phase 9 — Integrations

## Art tracking (CLAUDE.md §13)

| Set | Status |
|---|---|
| App icon | placeholder (`Assets-src/app-icon-placeholder`) |
| Starters × stages | ✅ 12/12 in the app (Gemini sheet, v2 cool direction) |
| Moods, widget backgrounds, badges, boss icons | not started |

## Release notes

<!-- release-notes:start -->
### Ninth 0.2.0 — the whole app

**What's new**
- **Five tabs:** Ninth (home), Brain, Uni, Body, More.
- **Your creature is alive:** breathes, hops, looks around, reacts to taps, loves pets (hold),
  sleeps at night with Zzz, flops dramatically when you haven't moved. Pixel sprites for all 12 forms.
- **Brain:** search everything, **Ask Ninth** (answers from your notes with sources), journal with
  nightly recaps, weekly review, On this day, pattern insights.
- **Uni:** chapters, subjects found in your calendar, timetable, automatic attendance + "you can
  miss N more", grades + "need X% in the final", exam bosses, flashcards, scan a screenshot for deadlines.
- **Body:** Apple Health (Lyfta/Strava workouts, steps, sleep), readiness, tiny missions, jog windows,
  focus timer with lock-screen countdown.
- **More:** where-to-eat picker + spin wheel + two-person swipe, money with safe-to-spend + receipt
  scan, music corner recorder, 3 mini-games, prank kit, month/season recaps, creature card,
  rules ("remind me to stretch after every jog") and add-ons, place reminders.
- **Siri/Shortcuts:** "Add to Ninth", "What's next", "Log a spend", "Start focus".

**What to test:** follow the *Full app checklist* in `docs/TESTING_ON_DEVICE.md`.
<!-- release-notes:end -->
