#!/bin/sh
# jeap-oauth-mock-server needs a DIFFERENT (newer) jeap-spring-boot-parent version than
# swiyu-core-business-service (37.6.0 vs 33.11.0), so it needs its own small local Maven
# repo rather than reusing docker/jeap-libs (same technique though, see that directory and
# memory pqeid-jeap-real-libs for the pitfalls already worked out: real `git checkout`
# in-place, not `git archive`; -Dmaven.gitcommitid.skip=true; -Dmaven.test.skip=true).
#
# Build order: jeap-internal-spring-boot-parent (root) -> jeap-spring-boot-starters (only
# needs #1) -> jeap-spring-boot-parent (only needs #1, reinstalled as plain 37.6.0 not
# 37.6.0-SNAPSHOT to match what jeap-oauth-mock-server's pom pins).
#
# Usage: build-jeap-libs.sh <repos-root-dir-containing-jeap-clones> <target-repo-dir>
set -eu

REPOS_DIR="$1"
REPO_DIR="$2"

checkout() {
    repo="$1"; tag="$2"
    git -C "$REPOS_DIR/$repo" checkout --quiet "$tag"
}

mvn_install() {
    dir="$1"; shift
    (cd "$dir" && mvn --no-transfer-progress -Dmaven.repo.local="$REPO_DIR" -Dmaven.test.skip=true -Dspotless.check.skip=true -Dcheckstyle.skip=true -Dmaven.gitcommitid.skip=true "$@" install)
}

checkout jeap-internal-spring-boot-parent v8.5.4
mvn_install "$REPOS_DIR/jeap-internal-spring-boot-parent"

checkout jeap-spring-boot-starters v24.3.0
mvn_install "$REPOS_DIR/jeap-spring-boot-starters"

checkout jeap-spring-boot-parent v37.6.0
(cd "$REPOS_DIR/jeap-spring-boot-parent" && mvn --no-transfer-progress -Dmaven.repo.local="$REPO_DIR" versions:set -DnewVersion=37.6.0 -DgenerateBackupPoms=false)
mvn_install "$REPOS_DIR/jeap-spring-boot-parent"
