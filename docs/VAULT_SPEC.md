# Vault spec

How Ninth lays out and writes the Obsidian vault. The vault is plain Markdown in iCloud Drive;
Nines owns it and can edit anything from Obsidian on his PC or phone.

## Golden rules

1. **Never delete or rewrite what Nines wrote.** Ninth only creates new files, appends to
   shared files (Inbox, Journal, monthly logs), or changes frontmatter keys it owns.
2. **Round-trip safe.** Frontmatter edits change only the keys Ninth sets; every other line
   (comments, lists, unknown keys, the body) is kept byte-for-byte (`MarkdownNote`, unit-tested).
3. **Vault wins for content, app wins for app state.** XP and creature state live in the app;
   `Ninth/Creature/state.md` is a read-only mirror.
4. **Coordinated IO.** All reads/writes go through `NSFileCoordinator` (iCloud-safe), and files
   not yet downloaded from iCloud are fetched first.
5. **No vault linked yet?** Notes go to `Files › On My iPhone › Ninth › NinthVault` with the same
   layout. After linking, Settings › Vault can copy them across (existing files are skipped).

## Layout

Created on first link, only where missing:

```
<Vault>/
├── Ninth/
│   ├── Brain/            Personality.md, About Me.md, Rules.md, Routines.md, Quests.md, Prompts/
│   ├── Creature/         state.md (mirror), Evolution log.md
│   ├── Addons/           (Phase 7)
│   ├── Inbox.md          things Ninth wasn't sure about
│   └── System/           Models/, Logs/, Backups/
├── Tasks/                one note per task
├── Events/               one note per event
├── Notes/                one note per note
├── Uni/
│   ├── Deadlines/        one note per deadline (Phase 2 adds per-trimester folders)
│   └── Archive/
├── Body/Log/             one note per workout capture
├── Food/Places/          places to try (one note each)
├── Food/Log/             what was eaten
├── Money/YYYY-MM.md      monthly spend log (appended)
├── Journal/YYYY-MM-DD.md daily note (appended, one section per entry)
├── People/  Places/  Ideas/  Music/Ideas/
```

## Note format

```markdown
---
ninth_id: n-mxmm949c-atwc
type: deadline
created: 2026-12-14T09:30
updated: 2026-12-14T09:30
status: open
due: 2026-12-18T17:00
subject: DSA
people:
  - "[[Aisyah]]"
source: capture
---
# DSA assignment

DSA assignment due Friday 5pm
```

| Key | Meaning |
|---|---|
| `ninth_id` | Stable ID (`n-<base36 ms>-<4 random>`). Never changes, survives renames/moves. |
| `type` | `task`, `deadline`, `event`, `note`, `idea`, `song_idea`, `place`, `person`, `expense`, `workout`, `food`, `journal`, plus `creature_state`, `spend_log`. |
| `created` / `updated` | Local Malaysia time, `yyyy-MM-ddTHH:mm`. |
| `status` | `open` / `done` / `cancelled` (tasks, deadlines, events). |
| `due` | `yyyy-MM-dd` (all day) or `yyyy-MM-ddTHH:mm`. |
| `done` | When it was finished. |
| `subject` | Course code or short name (`TSE2231`, `DSA`). |
| `people` | Wikilinks to `People/` notes (Obsidian graph friendly). |
| `source` | `capture`, or `calendar:<name>` for bridge-calendar imports. |

Hand-written notes in `Tasks/`, `Events/`, `Uni/Deadlines/` are picked up too: without a
`type` the folder decides, without a title the file name is used, without `status` it's open.

## Appended files

- **Inbox:** `- [ ] <text> _(<time>, guessed <kind>)_ → [[<filed note>]]`. Ticking (`[x]`) in
  Obsidian or in the app clears it.
- **Money/YYYY-MM.md:** `- 2026-12-14 09:30 · RM12 · Spent RM12 on nasi lemak <!-- n-… -->`
- **Journal/YYYY-MM-DD.md:** a `## HH:mm` section per entry. Phase 3 adds Ninth's nightly recap.
