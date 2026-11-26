#!/usr/bin/env bash
# Cross-compile the pqeid-didresolver Rust lib for Android + generate the
# UniFFI Kotlin bindings, entirely inside Docker on Ubuntu.
#
# Usage:
#   ./docker-build.sh <path-to-didresolver-rust-repo> [output-dir]
#
# Example:
#   ./docker-build.sh ../pqeid-didresolver ./bindings-repo
#
# Output layout (mirrors the CI workflow):
#   <output-dir>/didresolver-android/src/main/jniLibs/{armeabi-v7a,arm64-v8a,x86,x86_64}/libdidresolver.so
#   <output-dir>/didresolver-android/src/main/kotlin/...

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE_TAG="didresolver-android-builder:latest"

SRC_REPO="${1:-}"
OUT_DIR="${2:-${SCRIPT_DIR}/bindings-repo}"

if [ -z "${SRC_REPO}" ]; then
    echo "Usage: $0 <path-to-didresolver-rust-repo> [output-dir]" >&2
    exit 1
fi

SRC_REPO="$(cd "${SRC_REPO}" && pwd)"
mkdir -p "${OUT_DIR}"
OUT_DIR="$(cd "${OUT_DIR}" && pwd)"

echo ">> Rust source repo : ${SRC_REPO}"
echo ">> Output directory : ${OUT_DIR}"

echo ">> Building Docker image (cached after first run)..."
docker build -t "${IMAGE_TAG}" "${SCRIPT_DIR}"

echo ">> Running build in container..."
docker run --rm \
    -v "${SRC_REPO}:/workspace/src" \
    -v "${OUT_DIR}:/workspace/out" \
    -e SRC_DIR=/workspace/src \
    -e OUT_DIR=/workspace/out \
    "${IMAGE_TAG}"

echo ">> Done. Generated bindings are under: ${OUT_DIR}/didresolver-android/src/main"
