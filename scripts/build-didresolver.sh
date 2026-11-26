#!/usr/bin/env bash
# Rebuilds repos/didresolver (Rust) from source, regenerates its Kotlin/JNA bindings into
# repos/didresolver-kotlin, and installs the result into ~/.m2 (mavenLocal) under the exact
# coordinates already pinned by swiyu-did-resolver-adapter's pom.xml
# (ch.admin.swiyu:didresolver:<version>) - so no other repo's pom.xml needs to change.
#
# Run this after any change to repos/didresolver's Rust source (e.g. did_sidekicks::Jwk,
# the did_webvh JSON schemas) to pick it up in issuer/verifier/swiyu-core-business-service
# builds. Requires: cargo/rustc (host), a JDK 21 (for the Gradle build - JDK 25 is too new
# for the pinned Gradle wrapper version), network access for the first Gradle run (downloads
# the wrapper + dependencies from Maven Central).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

DIDRESOLVER_DIR="${DIDRESOLVER_DIR:-$REPO_ROOT/repos/didresolver}"
DIDRESOLVER_KOTLIN_DIR="${DIDRESOLVER_KOTLIN_DIR:-$REPO_ROOT/repos/didresolver-kotlin}"

# Only x86_64 Linux is built/replaced - matches this project's Docker containers. The other
# platform natives (win32-x86-64, darwin-x86-64/aarch64, linux-aarch64) shipped in
# didresolver-kotlin are left untouched (unused here, and NOT rebuildable from this host
# without cross-compilation toolchains).
JNA_DIR="${JNA_DIR:-linux-x86-64}"
NATIVE_LIB_NAME="${NATIVE_LIB_NAME:-libdidresolver.so}"

# JDK 21 is what didresolver-kotlin's build.gradle.kts targets (jvmToolchain(21)); it's also
# required to run the Gradle 8.9 wrapper itself, which doesn't support JDK 25+.
GRADLE_JAVA_HOME="${GRADLE_JAVA_HOME:-/usr/lib/jvm/java-21-openjdk-amd64}"

echo "== 1/4: cargo build --release (did crate, produces the combined 'didresolver' cdylib) =="
( cd "$DIDRESOLVER_DIR" && cargo build --release -p did )

BUILT_LIB="$DIDRESOLVER_DIR/target/release/$NATIVE_LIB_NAME"
if [ ! -f "$BUILT_LIB" ]; then
  echo "ERROR: expected built library not found at $BUILT_LIB" >&2
  exit 1
fi

echo "== 2/4: cargo run --bin uniffi-bindgen generate (Kotlin bindings) =="
BINDINGS_OUT="$(mktemp -d)"
trap 'rm -rf "$BINDINGS_OUT"' EXIT
( cd "$DIDRESOLVER_DIR" && cargo run --bin uniffi-bindgen generate \
    --library "$BUILT_LIB" \
    --language kotlin \
    --out-dir "$BINDINGS_OUT" )

echo "== 3/4: copying regenerated bindings + native lib into didresolver-kotlin =="
# The four .kt files below mirror the crates in Cargo.toml's [workspace] members - if a new
# crate/UDL is ever added to didresolver, add its generated file here too.
for kt in \
  ch/admin/eid/didresolver/did.kt \
  ch/admin/eid/didtoolbox/did_tdw.kt \
  ch/admin/eid/did_sidekicks/did_sidekicks.kt \
  ch/admin/eid/did_webvh/did_webvh.kt \
; do
  src="$BINDINGS_OUT/$kt"
  dst="$DIDRESOLVER_KOTLIN_DIR/src/main/kotlin/$kt"
  if [ ! -f "$src" ]; then
    echo "ERROR: expected generated binding not found at $src" >&2
    exit 1
  fi
  cp "$src" "$dst"
done

cp "$BUILT_LIB" "$DIDRESOLVER_KOTLIN_DIR/src/main/resources/$JNA_DIR/$NATIVE_LIB_NAME"

echo "== 4/4: ./gradlew publishToMavenLocal =="
( cd "$DIDRESOLVER_KOTLIN_DIR" && JAVA_HOME="$GRADLE_JAVA_HOME" ./gradlew publishToMavenLocal --console=plain )

echo "Done. Installed into ~/.m2/repository/ch/admin/swiyu/didresolver/ - rebuild any Maven"
echo "project depending on it (issuer, verifier, swiyu-generic-java-lib, ...) to pick it up."
