# Dependencies

Keep this list short. Every entry says why it exists.

## Runtime

| Dependency | Version | How | Why |
|---|---|---|---|
| [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT) | tag in `scripts/llama-version.txt` (currently `b13209`) | Built from source in CI into `Vendor/llama.xcframework` (iOS device + simulator), embedded as a dynamic framework | On-device LLM inference with Metal. No API keys (CLAUDE.md §3). |
| [GRDB.swift](https://github.com/groue/GRDB.swift) (MIT) | 7.12+ (SPM) | Swift package | SQLite index + app state (CLAUDE.md §3): notes + full-text search (FTS5), embeddings, attendance, grades, health days, places, spends, flashcards, XP history. Rebuildable from the vault. |

Apple frameworks only otherwise (SwiftUI, Vision, HealthKit, EventKit, Speech, ActivityKit,
WidgetKit, MetricKit, CryptoKit…).

Semantic search uses Apple's on-device `NLEmbedding` (no extra model download).

## Build-time (CI only)

| Tool | Why |
|---|---|
| XcodeGen (Homebrew) | Generates `Ninth.xcodeproj` from `project.yml`; no hand-edited project files. |
| `maxim-lobanov/setup-xcode` | Selects the latest stable Xcode on the runner. |
| `actions/cache`, `upload-artifact`, `download-artifact` | Cache llama.cpp + SPM, ship the IPA. |
| `softprops/action-gh-release` | Creates GitHub Releases with the IPA attached. |

## Updating llama.cpp

1. Change the tag in `scripts/llama-version.txt`.
2. Push; CI rebuilds the framework (cache key includes the tag).
3. If the build fails in `LlamaEngine.swift`, the C API changed: compare against
   `include/llama.h` for the new tag. (At `b13209`, `llama_decode` / `llama_batch_get_one`
   are deprecated in favour of `llama_process` + `llama_batch_ext_*`; still working, so
   Phase 0 uses them. Migrate when they're removed.)

## sherpa-onnx 1.13.8 + onnxruntime 1.28.2 (Nyx's voice)

- **What:** on-device neural text-to-speech (Piper/VITS models) — runs Nyx's trained voice offline.
- **How:** prebuilt static iOS xcframeworks, downloaded by `scripts/fetch-sherpa.sh` (SHA-256 pinned, same as
  upstream's Package.swift), wrapped by the local package `Packages/SherpaKit` (upstream `SherpaOnnx.swift`, Swift 5 mode).
- **Licences:** sherpa-onnx Apache-2.0, onnxruntime MIT, espeak-ng data GPL-3.0 (shipped only inside the user's own
  voice zip, not the app).
- **Why not SPM from GitHub:** the sherpa-onnx repo is huge to clone in CI; the binary zips are small and cacheable.
- **Fallback:** without her voice installed, `AVSpeechSynthesizer` with the best female iOS voice.

## Bundled data (no code)

- Anatomy outlines: react-native-body-highlighter 3.2.0 (MIT) — see `Assets-src/anatomy/`.
- Exercise photos + instructions: free-exercise-db (public domain) — see `Assets-src/exercise-guides/`.
