# Ninth

A second version of its owner: an on-device second brain + daily companion for iPhone,
with a local AI (llama.cpp, no API keys) and an evolving creature. Memory lives in an
Obsidian vault in iCloud Drive.

- **What & why:** [`CLAUDE.md`](CLAUDE.md) (source of truth)
- **Roadmap & status:** [`docs/PLAN.md`](docs/PLAN.md)
- **Decisions:** [`docs/DECISIONS.md`](docs/DECISIONS.md)
- **Testing a build on the phone:** [`docs/TESTING_ON_DEVICE.md`](docs/TESTING_ON_DEVICE.md)

## Build

There is no local build. GitHub Actions (`.github/workflows/build.yml`) builds llama.cpp,
generates the Xcode project with XcodeGen, runs unit tests on a simulator and produces an
unsigned `.ipa` (downloadable from the run's **Artifacts**). Pushing a `v*` tag runs
`release.yml`, which attaches the `.ipa` to a GitHub Release. Install with FlareStore.
