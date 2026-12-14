# Ninth — Plan & status

> Updated at the end of every session. Phases come from CLAUDE.md §14.

## Current status

**Phase 0 — done in CI** (`main`); waiting on Nines' on-device test, then tag `v0.1.0`.
**Phase 1a — built** on branch `claude/adoring-cray-qyj5uo` (draft PR into `main`), version 0.2.0.

| Phase 1 item | Status |
|---|---|
| Vault linking (Files folder picker, bookmark), on-phone fallback vault | ✅ 1a |
| `docs/VAULT_SPEC.md`, round-trip-safe frontmatter (`MarkdownNote`) + tests | ✅ 1a |
| Capture: text + voice (on-device) → router → confirm card → vault note | ✅ 1a |
| Router fixtures (`NinthTests/AIFixtures/capture_routes.json`, 25 sentences) | ✅ 1a |
| Reminder ladder (7d/3d/1d/morning/3h) with quiet hours | ✅ 1a |
| Inbox (`Ninth/Inbox.md`) + Coming up list, swipe to finish (+XP) | ✅ 1a |
| Starter picker, XP, permanent evolutions, moods, vault snapshot | ✅ 1a |
| New Home: creature card, Now card (next class), capture button, quick actions | ✅ 1a |
| Morning briefing notification (templated) | ✅ 1a |
| Calendar (EventKit) + "Ninth" bridge calendar → deadlines | ✅ 1a |
| Creature sprites (12) | ⏳ blocked — see below |
| GRDB/SQLite index of the whole vault + re-index on external edits | ⏳ 1b |
| LLM fallback for low-confidence routing (GBNF JSON) | ⏳ 1b |

### Sprites

Names, concepts and prompts are done (`Assets-src/creatures/README.md`). ForgeGUI rendered
Wickling, but the image host (`*.supabase.co`) isn't reachable from Claude's sandbox, so the
render can't be pulled in yet. Either allow that host in the cloud environment's network
settings, or generate the sheet with the one-shot Gemini prompt and send it. Until then the
app shows coloured pixel placeholders.

## What's next

1. Nines tests Phase 0 + 1a on the phone (`docs/TESTING_ON_DEVICE.md`), sends screenshots /
   a bug report.
2. Sprites in (ForgeGUI or Gemini) → pixelize → asset catalog.
3. Phase 1b: GRDB index, LLM routing fallback, external-edit re-indexing.
4. Phase 2 — Uni: chapters/subjects from the calendar, attendance guard, grade calculator,
   next-class widget + Live Activity.

## Ideas waiting for Nines' OK

- **Desktop pet link** (ADR-0010): later; Nines wants to think about it.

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
| Starters × stages | names + prompts done (ADR-0012); 1/12 rendered, not imported yet |
| Moods, widget backgrounds, badges, boss icons | not started |

## Release notes

<!-- release-notes:start -->
### Ninth 0.2.0 — Phase 1a: "It remembers"

**What's new**
- **Pick your starter:** Wickling (Mind), Pebblit (Body) or Fuzzlet (Spark). It earns XP from
  what you do and evolves at 600 / 2,500 / 8,000 XP. Never dies, never loses progress.
- **Tell Ninth anything:** tap the big button to type, hold it to talk. Ninth works out whether
  it's a deadline, task, event, spend, workout, song idea… and shows a card to confirm.
- **Reminders that don't nag:** deadlines get a 7-day / 3-day / 1-day / morning / 3-hours ladder,
  never between 11:30pm and 7:30am.
- **Your Obsidian vault:** link it in Settings › Vault; every capture becomes a Markdown note.
- **Now card:** your next class straight from the iPhone Calendar (eBwise + Outlook).
- **Ninth calendar bridge:** anything added to a Google Calendar called "Ninth" becomes a deadline.
- **Morning briefing** at 8:00, **Inbox** for things Ninth wasn't sure about, new widget text.

**What to test:** follow *Phase 1a* in `docs/TESTING_ON_DEVICE.md`.
<!-- release-notes:end -->
