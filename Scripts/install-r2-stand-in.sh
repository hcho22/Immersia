#!/bin/sh
# Builds the R2 stand-in the v2 backend's tests run against (Backend/README.md) into the directory given, as
# `minio`: MinIO's last community release, from source. Point MINIO_BINARY at it. Needs Go 1.21 or later.
#
# MinIO archived its repository and no longer serves its community binaries (dl.min.io answers 410 Gone), and
# Homebrew disables its minio formula on 2027-02-17. Go's module proxy keeps serving a module's versions after its
# repository is gone, and the go command checks every module it fetches against Go's checksum database, so this build
# needs neither. The release is the one Homebrew last bottled and the backend's tests were first run against
# (Evidence/NativeApp/v2-stage1-backend-084.md), stamped with its version as Homebrew's formula stamped it, and built
# with the toolchain MinIO's go.mod names, which the go command fetches and checks the same way
# (Evidence/NativeApp/r2-stand-in-093.md).
set -eu

if [ $# -ne 1 ]; then
    echo "usage: sh Scripts/install-r2-stand-in.sh <directory>" >&2
    exit 64
fi

release="RELEASE.2025-10-15T17-29-55Z"
# The Go module version of that release's tag, as the module proxy resolves it.
module_version="v0.0.0-20251015172955-9e49d5e7a648"
commit="9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a"

mkdir -p "$1"
# GOBIN must be absolute.
directory=$(cd "$1" && pwd)
GOTOOLCHAIN=go1.24.8 CGO_ENABLED=0 GOBIN="$directory" go install -trimpath -ldflags "\
-X github.com/minio/minio/cmd.Version=2025-10-15T17:29:55Z \
-X github.com/minio/minio/cmd.ReleaseTag=$release \
-X github.com/minio/minio/cmd.CommitID=$commit \
-X github.com/minio/minio/cmd.CopyrightYear=2025" \
    "github.com/minio/minio@$module_version"
"$directory/minio" --version
