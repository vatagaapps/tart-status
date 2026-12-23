# TartStatus versioning and builds

[На русском](versioning.ru.md)

We use semantic versioning: MAJOR.MINOR.PATCH, a stable tag such as `v1.0.3`, and prerelease tags such as `v1.0.3-alpha.1`, `v1.0.3-beta.1`, and `v1.0.3-rc.1`.

Each base version and prerelease stage has an independent counter. When PATCH/MINOR/MAJOR changes, the first build of a new series starts at 1. Returning to an existing series continues its counter. `versions.json` records reserved numbers; `VERSION` stores the currently selected full version.

- PATCH: bug fixes and small changes.
- MINOR: new backwards-compatible features.
- MAJOR: breaking changes.
- Alpha: development; beta: ready for broader testing; rc: release candidate; stable: accepted release.
- Never present a test build as stable or reuse a reserved version after source changes.

## Reserve the next version

```sh
./scripts/next-version.py 1.0.3 alpha
./build-local.sh
```

After `1.0.3-alpha.1`, the next reservation creates `1.0.3-alpha.2`. A new patch series, `1.0.4 alpha`, starts at 1. Stable tags have no prerelease counter.

By default, the local build is placed in `builds/TartStatus-v<version>-macos-arm64/TartStatus.app` two levels above the repository root; provide an explicit output path for a different layout. Existing artifacts are not overwritten. The menu displays full SemVer. Apple metadata uses the numeric base version for `CFBundleShortVersionString`, the numeric stage/counter pair for `CFBundleVersion` (alpha 1, beta 2, rc 3, stable 4), and the full SemVer for `TartReleaseVersion`. This preserves stage ordering and compatibility with macOS.

A Git tag matches the full SemVer prefixed with `v`. Tag only the corresponding verified commit; publish only after validation. The reservation script does not create commits or contact GitHub.
