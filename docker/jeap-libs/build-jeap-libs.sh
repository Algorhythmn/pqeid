#!/bin/sh
# Builds the real, open-source jeap libraries (https://github.com/jeap-admin-ch, Apache-2.0)
# from source at the exact historical tags that swiyu-core-business-service (and the
# registry-*-data-service repos) were built against, and installs them into a local Maven
# repository. This replaces hand-written stand-ins with the genuine article.
#
# Build order matters (verified via `git show <tag>:pom.xml` on each repo - no cycles):
#   1. jeap-internal-spring-boot-parent  (only inherits from public spring-boot-dependencies)
#   2. jeap-spring-boot-starters         (needs #1 only)
#   3. jeap-crypto                       (needs jeap-spring-boot-vault-starter from #2)
#   4. jeap-messaging                    (needs jeap-crypto from #3)
#   5. jeap-messaging-outbox             (needs jeap-messaging from #4)
#   6. jeap-audit                        (needs #4, #5, #2)
#   7. jeap-spring-boot-db-migration-starter (needs #1 only)
#   8. jeap-spring-boot-parent           (needs #1 only; reinstalled as plain 33.11.0,
#                                          not 33.11.0-SNAPSHOT, to match what swiyu pins)
#
# Usage: build-jeap-libs.sh <repos-root-dir-containing-jeap-clones> <target-repo-dir>
#
# NB: checks out the tag *in place* (git checkout, not `git archive`) so each module keeps
# a real, resolvable .git directory - some jeap build plugins (git-commit-id-maven-plugin)
# hard-fail without one, even with tests/checks skipped.
set -eu

REPOS_DIR="$1"
REPO_DIR="$2"

checkout() {
    repo="$1"; tag="$2"
    git -C "$REPOS_DIR/$repo" checkout --quiet "$tag"
}

mvn_install() {
    dir="$1"; shift
    # maven.gitcommitid.skip: git-commit-id-maven-plugin's relative gitdir resolution
    # breaks on nested submodule .git files under multi-module reactors (off-by-one on
    # the "../../" prefix once it walks up to find a parent .git) - we don't need embedded
    # git metadata for these third-party libs anyway.
    # maven.test.skip (not just -DskipTests, which some of these poms override/ignore):
    # skips compiling AND running tests - some test suites need testcontainers/real Docker
    # (e.g. LocalStack for AWS KMS), which isn't available inside this build stage, and we
    # don't need these libraries' own test suites to pass, just to install cleanly.
    # maven.javadoc.skip: javadoc generation (attach-javadocs) fails on delombok'd sources without
    # jakarta.servlet on its classpath - we only install these libs, docs aren't needed.
    (cd "$dir" && mvn --no-transfer-progress -Dmaven.repo.local="$REPO_DIR" -Dmaven.test.skip=true -Dmaven.javadoc.skip=true -Dspotless.check.skip=true -Dcheckstyle.skip=true -Dmaven.gitcommitid.skip=true "$@" install)
}

checkout jeap-internal-spring-boot-parent v6.0.7
mvn_install "$REPOS_DIR/jeap-internal-spring-boot-parent"

checkout jeap-spring-boot-starters v21.8.0
mvn_install "$REPOS_DIR/jeap-spring-boot-starters"

checkout jeap-crypto v7.8.0
mvn_install "$REPOS_DIR/jeap-crypto"

checkout jeap-messaging v13.11.0
mvn_install "$REPOS_DIR/jeap-messaging"

checkout jeap-messaging-outbox v13.11.0
mvn_install "$REPOS_DIR/jeap-messaging-outbox"

checkout jeap-audit v6.11.0
mvn_install "$REPOS_DIR/jeap-audit"

checkout jeap-spring-boot-db-migration-starter v17.67.0
mvn_install "$REPOS_DIR/jeap-spring-boot-db-migration-starter"

checkout jeap-spring-boot-parent v33.11.0
(cd "$REPOS_DIR/jeap-spring-boot-parent" && mvn --no-transfer-progress -Dmaven.repo.local="$REPO_DIR" versions:set -DnewVersion=33.11.0 -DgenerateBackupPoms=false)
mvn_install "$REPOS_DIR/jeap-spring-boot-parent"
