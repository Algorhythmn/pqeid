#!/bin/sh
# Populates a local Maven repository with POC stand-ins for the internal-only
# ch.admin.bit.jeap:* artifacts, so `mvn package` for the official swiyu-registry-*
# data-service sources works without access to the FOITT-internal Nexus. See
# docker/maven-stubs/poms/*.pom and docker/maven-stubs/monitoring-starter/ for what
# each stub actually provides.
#
# Usage: build-stub-repo.sh <maven-stubs-dir> <target-repo-dir>
set -eu

STUBS_DIR="$1"
REPO_DIR="$2"
POMS_DIR="$STUBS_DIR/poms"

install_pom_only() {
  group_id="$1"; artifact_id="$2"; version="$3"; pom_file="$4"
  mvn --no-transfer-progress -Dmaven.repo.local="$REPO_DIR" install:install-file \
    -Dfile="$pom_file" -DpomFile="$pom_file" \
    -DgroupId="$group_id" -DartifactId="$artifact_id" -Dversion="$version" -Dpackaging=pom
}

install_empty_jar() {
  group_id="$1"; artifact_id="$2"; version="$3"; pom_file="$4"
  work="$(mktemp -d)"
  mkdir -p "$work/META-INF"
  printf 'Manifest-Version: 1.0\nImplementation-Title: %s (POC stub, no real code)\n' "$artifact_id" \
    > "$work/META-INF/MANIFEST.MF"
  (cd "$work" && jar cfm "$artifact_id-$version.jar" META-INF/MANIFEST.MF)
  mvn --no-transfer-progress -Dmaven.repo.local="$REPO_DIR" install:install-file \
    -Dfile="$work/$artifact_id-$version.jar" -DpomFile="$pom_file" \
    -DgroupId="$group_id" -DartifactId="$artifact_id" -Dversion="$version" -Dpackaging=jar
  rm -rf "$work"
}

install_pom_only ch.admin.bit.jeap jeap-spring-boot-parent 33.11.0 \
  "$POMS_DIR/jeap-spring-boot-parent.pom"

# monitoring-starter is a real, small Maven module (not just a pom aggregating deps) -
# it carries an actual auto-configuration class. Build and install it normally.
mvn --no-transfer-progress -f "$STUBS_DIR/monitoring-starter/pom.xml" \
  -Dmaven.repo.local="$REPO_DIR" clean install

install_empty_jar ch.admin.bit.jeap jeap-spring-boot-logging-starter 33.11.0-poc-stub \
  "$POMS_DIR/jeap-spring-boot-logging-starter.pom"

install_empty_jar ch.admin.bit.jeap jeap-spring-boot-swagger-starter 33.11.0-poc-stub \
  "$POMS_DIR/jeap-spring-boot-swagger-starter.pom"
