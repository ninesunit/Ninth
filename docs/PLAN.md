# Nyx (formerly Ninth) — Plan & status

> Updated at the end of every session. Phases come from CLAUDE.md §14.

## Current status

**0.2.x "automate everything" update, CI-built.** Branch `claude/adoring-cray-qyj5uo`, draft PR into
`main`. Every green build is a test release and appears in FlareStore through the source
(`https://github.com/ninesunit/Ninth/releases/download/source/apps.json`).

| Area | What's in | Status |
|---|---|---|
| **Nyx** | Rename, personality, female pixel avatar, Nyx app icon, talk mode, her voice (Colab → on-device), vault `Ninth/`→`Nyx/` | ✅ built — voice needs Nines to run the notebook once |
| Train (Lyfta-style) | Anatomy body map, recovery %, weekly muscle heat map, calendar, routine detail, exercise guides with photos + steps | ✅ built |
| Run (Strava-style) | Feed with maps, pace-coloured routes, km markers, heatmap, Strava routes from Health | ✅ built |
| Eat | Food map with pixel pins, auto search, hidden gems | ✅ built |
| Fixes | Folder picker (vault + uni), creator layout | ✅ built |
| Updates | FlareStore source, in-app update check, vault backup of DB/settings/models (no re-download after reinstall) | ✅ built |
| Hero (pixel life RPG) | Procedural pixel you, creator, levels, 4 skills, auto quests, 17 achievements, gear, level-up screen, new pixel app icon | ✅ built |
| Train | Gym log (library, programs, PRs, rest timer, plates, CSV import), GPS run tracker (splits, PBs, voice, intervals), Health write | ✅ built |
| Uni | iCloud trimester folder import (PDF/Office/images), auto subjects + assessments, calendar class-change alerts, timetable grid + room map | ✅ built |
| Eat | Auto search on open (Apple Maps + OpenStreetMap, optional Google key in Keychain), hidden gems, budget/cuisine/distance, auto visit logging | ✅ built |
| Modules | Choose tabs, hide modules, reorder Home; add-on store with auto-update | ✅ built |
| Briefings + sound | Custom morning time, night "tomorrow" briefing, chiptune SFX | ✅ built |
| Earlier phases 0–9 | Brain/RAG, capture, Body, Money, rules, add-ons, fun, integrations | ✅ built |

### Known limits

- **App Group isn't granted by FlareStore** → the home-screen widget can't show Ninth's data and
  there's no share extension. Live Activities + Siri/Shortcuts cover those jobs (ADR-0018).
- Branch / secret evolution forms need art; the data model is ready.
- Desktop pet link (ADR-0010) waits on Nines.

## What's next

1. Nines adds the FlareStore source once, installs the newest test release and runs
   **"Automate-everything update"** in `docs/TESTING_ON_DEVICE.md`.
2. Nines sets the repo's default branch to `main` (GitHub → Settings → General) after merging the PR,
   so the add-on store reads `main`.
3. Polish from his screenshots; more add-ons in `addons-library/` on request; hero art polish
   (more hair/outfits, seasonal gear).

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
