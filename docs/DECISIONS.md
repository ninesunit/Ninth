# Decisions (ADR log)

Newest first. Format: context → decision → consequences.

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

**Open (ask Nines):** §15.1 starters, §15.2 creature style, §15.3 art style, §15.4 UI vibe,
§15.6 MMU Outlook in iOS Calendar, §15.7 desktop pet repo, §15.8 image tool.
