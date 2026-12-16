# R2 Stand-in 093

The v2 backend's tests store pictures in MinIO, the local stand-in for Cloudflare R2, and CI installed it with `brew install minio` in the packages part.
Every packages job since then carried Homebrew's annotation: "minio has been deprecated because it has an archived upstream repository! It will be disabled on 2027-02-17." (jobs 137987642282, 144753901255, 151923188437 and 152400252802).
Once the formula is disabled, `brew install minio` refuses, and the packages part would fail before the backend's tests run, on every pull request and on `main`.
This record says where the stand-in now comes from, why, and what was shown.
Everything below was read or run on 2026-12-16.

## Where MinIO can still come from

| Source | What was found |
| --- | --- |
| Homebrew's `minio` formula | Deprecated, disabled on 2027-02-17 (`brew info minio`). It builds RELEASE.2025-10-15T17-29-55Z from source, at commit `9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a`. |
| A pinned release binary from MinIO | `https://dl.min.io/server/minio/release/darwin-arm64/minio` and its `.sha256sum` answer 410 Gone: "These files are no longer served from this site. This applies to all community releases and to all hotfix builds for them." |
| MinIO's repository | Archived on GitHub, last pushed 2026-04-24. Its README says the community edition is distributed as source only, built with `go install`. |
| A container | GitHub's macOS 26 image lists no container runtime, so the packages part cannot run one. |
| Another S3 stand-in | Not tried. The backend's tests rely on how MinIO checks presigned SigV4 addresses, their expiry, the signed content type and `x-amz-checksum-sha256` (record 084, `Backend/README.md`), and another server could differ in any of them. |
| Go's module proxy | Serves the release as module version `v0.0.0-20251015172955-9e49d5e7a648`, the same commit. The proxy keeps serving a version after its repository goes, and the go command checks every module it fetches against Go's checksum database. |

So `Scripts/install-r2-stand-in.sh <directory>` builds that release through the go command, with the version stamps Homebrew's formula gives it and the toolchain MinIO's `go.mod` names (go1.24.8, which the go command also fetches through the proxy and checks).
It is the release Homebrew bottled and the one record 084 first ran the backend's tests against, so the stand-in's behavior does not change.
CI installs Go with `actions/setup-go` (the runner image keeps Go only in its tool cache, off the `PATH`), runs the script in the packages part and sets `MINIO_BINARY`, which the tests' setup already read.

## What was shown on this Mac

- The script built MinIO from Go's module proxy alone (`GOPROXY=https://proxy.golang.org`, no fallback to GitHub), with empty module and build caches and no Homebrew on the `PATH`, in 38 seconds, at a peak of 1.5 GB.
  `minio --version` printed `RELEASE.2025-10-15T17-29-55Z (commit-id=9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a)` and `Runtime: go1.24.8 darwin/arm64`.
- With `MINIO_BINARY` set to that build and no `minio` on the `PATH`, `npm run --prefix Backend typecheck` passed, `npm test --prefix Backend` passed 182 tests in 14 files and `npm run --prefix Backend test:local-backend` passed 21 tests in 4 files.
- Without `MINIO_BINARY` and with no `minio` on the `PATH`, `npm test` stopped at the setup with "The R2 stand-in could not start (spawn minio ENOENT)" and the command that builds it.

The build's time on CI's runners is read from the packages job of the pull request that made this change.

## Not shown

- That Go's module proxy keeps serving this version for good is its stated policy, not something a test can show.
- MinIO's last community release and the go1.24.8 toolchain get no further fixes.
  The tests start the stand-in on `127.0.0.1` only, with fresh random credentials, for the length of a run.
