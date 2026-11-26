# Standalone build stage for the real open-source jeap libraries (see build-jeap-libs.sh).
# Used as a build stage by docker/swiyu-core-business-service/Dockerfile, but also
# buildable on its own for isolated testing:
#   docker build -f docker/jeap-libs/Dockerfile -t jeap-libs-test .
#
# Build context MUST be the repository root. Each jeap-* dependency is a git submodule, so
# `git archive <tag>` needs both repos/<name> (working tree, whatever branch/commit is
# currently checked out - irrelevant, archive re-reads the tag from the object database)
# AND .git/modules/repos/<name> (the actual git object database submodules point to via
# their gitdir file) copied in at the same relative depth so the "../../.git/modules/..."
# pointer in repos/<name>/.git still resolves correctly inside the image.
FROM maven:3.9-eclipse-temurin-25

WORKDIR /pqeid
COPY repos/jeap-internal-spring-boot-parent repos/jeap-internal-spring-boot-parent
COPY repos/jeap-spring-boot-starters repos/jeap-spring-boot-starters
COPY repos/jeap-crypto repos/jeap-crypto
COPY repos/jeap-messaging repos/jeap-messaging
COPY repos/jeap-messaging-outbox repos/jeap-messaging-outbox
COPY repos/jeap-audit repos/jeap-audit
COPY repos/jeap-spring-boot-db-migration-starter repos/jeap-spring-boot-db-migration-starter
COPY repos/jeap-spring-boot-parent repos/jeap-spring-boot-parent
COPY .git/modules/repos/jeap-internal-spring-boot-parent .git/modules/repos/jeap-internal-spring-boot-parent
COPY .git/modules/repos/jeap-spring-boot-starters .git/modules/repos/jeap-spring-boot-starters
COPY .git/modules/repos/jeap-crypto .git/modules/repos/jeap-crypto
COPY .git/modules/repos/jeap-messaging .git/modules/repos/jeap-messaging
COPY .git/modules/repos/jeap-messaging-outbox .git/modules/repos/jeap-messaging-outbox
COPY .git/modules/repos/jeap-audit .git/modules/repos/jeap-audit
COPY .git/modules/repos/jeap-spring-boot-db-migration-starter .git/modules/repos/jeap-spring-boot-db-migration-starter
COPY .git/modules/repos/jeap-spring-boot-parent .git/modules/repos/jeap-spring-boot-parent

COPY docker/jeap-libs/build-jeap-libs.sh /jeap-libs/build-jeap-libs.sh
RUN sh /jeap-libs/build-jeap-libs.sh /pqeid/repos /jeap-repo
