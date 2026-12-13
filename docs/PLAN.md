# Ninth — Plan & status

> Updated at the end of every session. Phases come from CLAUDE.md §14.

## Current status

**Phase 0 — Pipeline & probes: code written, waiting on first CI build + on-device test.**

| Item | Status |
|---|---|
| XcodeGen project (`project.yml`): app + widget extension + unit tests | ✅ written |
| CI: llama.cpp built from source (device + simulator), cached by tag | ✅ written |
| CI: unit tests on iOS Simulator | ✅ written |
| CI: unsigned archive → ad-hoc-signed IPA (+ `-nowidgets` fallback IPA) | ✅ written |
| Release workflow on `v*` tags → GitHub Release with IPA | ✅ written |
| Hello Home screen (placeholder egg, greeting, build status) | ✅ written |
| Capability probe (auto on each new build) | ✅ written |
| Hidden debug screen (Settings › tap Version 7×) | ✅ written |
| Bug report → clipboard + `Files › Ninth › Logs` | ✅ written |
| Rolling file log + crash breadcrumbs + MetricKit crash reports | ✅ written |
| AI Lab: download / import GGUF, SHA256 check, load, run, tokens/sec, RAM | ✅ written |
| Widget (small/medium) + test Live Activity | ✅ written |
| Pin model SHA256s in `ModelCatalog.swift` (run *Model hashes* workflow) | ⏳ next |
| First green CI run | ⏳ next |
| Nines installs + runs the Phase 0 checklist | ⏳ waiting |
| Confirm memory limit + tokens/sec on iPhone 15 under FlareStore signing | ⏳ waiting |

## What's next

1. Get CI green (first run builds llama.cpp from source, ~10–20 min; later runs use the cache).
2. Pin model hashes from the *Model hashes* workflow.
3. Nines installs the build and runs `docs/TESTING_ON_DEVICE.md` → Phase 0 checklist,
   sends screenshots / the bug report.
4. Based on the probe: record what FlareStore grants (App Group, HealthKit, memory limit,
   Live Activities) in `docs/DECISIONS.md`, adjust feature flags.
5. Tag `v0.1.0`.
6. Phase 1 needs answers to CLAUDE.md §15 items 1–4 (starter names/themes, creature style,
   art style, UI vibe) before the creature + Home design work starts.

## Phase checklist (from CLAUDE.md §14)

- [ ] **Phase 0** — Pipeline & probes
- [ ] Phase 1 — Core brain (vault, capture, router, inbox, notifications, briefing, starter + XP)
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
| Starters × stages | not started — waiting on §15.1–3 |
| Moods, widget backgrounds, badges, boss icons | not started |

## Release notes

<!-- release-notes:start -->
### Ninth 0.1.0 — Phase 0: "Is this thing on?"

**What's new**
- Hello screen with Ninth's (still unhatched) egg.
- **Capability check** runs automatically on every new build: notifications, App Group,
  widget, Live Activities, Apple Health, Calendar, speech, GPU, OCR, Face ID, iCloud,
  background refresh, memory limit, AI model.
- **AI Lab**: download Qwen2.5 1.5B (or a smaller model), load it, chat with it, and see
  tokens/sec + RAM use — all on your phone.
- **Report a bug**: one tap copies a full report for Claude Code.
- Hidden **Debug** screen: Settings › tap *Version* 7 times.
- Home-screen widget + test Live Activity.

**What to test:** follow *Phase 0* in `docs/TESTING_ON_DEVICE.md`.
<!-- release-notes:end -->
