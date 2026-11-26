# Local build of the official swiyu-core-business-service source, using the REAL
# open-source jeap libraries (see docker/jeap-libs/ and memory pqeid-jeap-real-libs) instead
# of the internal-only Nexus. Same multi-stage pattern as the other services.
#
# Build context MUST be the repository root (see docker/swiyu-core-business-service/compose.yml).

FROM maven:3.9-eclipse-temurin-25 AS jeap-libs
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

# Installs ch.admin.swiyu:didresolver (repos/didresolver-kotlin) into the local Maven repo
# under the exact coordinates (2.8.2) this service's own pom.xml pins - same idea as
# docker/swiyu-issuer/Dockerfile: without this, DidUtil.getDidDoc()'s did.resolveAll(...)
# call resolves the published (EC-only) jar from Maven Central instead of the local
# ML-DSA (AKP publicKeyJwk) patch, and rejects any DID log with an ML-DSA verification
# method. No Rust toolchain needed here - see docker/swiyu-issuer/Dockerfile for why.
FROM eclipse-temurin:21-jdk AS didresolver-build
WORKDIR /didresolver-kotlin
COPY repos/didresolver-kotlin/ ./
RUN ./gradlew --console=plain publishToMavenLocal

# Builds nimbus-jose-jwt FROM SOURCE (repos/nimbus-jose-jwt) under the "10.8" alias this
# service's own pom.xml pins - same idea/pattern as docker/swiyu-issuer/Dockerfile. Without
# this, DidPublicKeyLoader's MLDSAVerifier (used to validate ML-DSA-signed status-list/
# identifier JWTs against a resolved DID) resolves against the published (classical-only)
# nimbus-jose-jwt jar from Maven Central instead of the local ML-DSA fork, and fails to
# compile (MLDSAVerifier doesn't exist there).
FROM maven:3.9-eclipse-temurin-21 AS nimbus-build
WORKDIR /pqeid
COPY repos/nimbus-jose-jwt repos/nimbus-jose-jwt
COPY .git/modules/repos/nimbus-jose-jwt .git/modules/repos/nimbus-jose-jwt
WORKDIR /pqeid/repos/nimbus-jose-jwt
RUN mvn --no-transfer-progress -Dgpg.skip=true versions:set -DnewVersion=10.8 -DgenerateBackupPoms=false \
 && mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install


# Builds swiyu-generic-java-lib FROM SOURCE so core can use the shared SignatureVerifiers
# (swiyu-jwt-util) instead of its own key-type dispatch (same stage as docker/swiyu-issuer/Dockerfile).
FROM maven:3.9-eclipse-temurin-21 AS generic-lib-build
WORKDIR /generic-lib
COPY --from=nimbus-build /root/.m2/repository /root/.m2/repository
COPY --from=didresolver-build /root/.m2/repository /root/.m2/repository
COPY repos/swiyu-generic-java-lib/ ./
RUN mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install

FROM maven:3.9-eclipse-temurin-25 AS build
COPY --from=jeap-libs /jeap-repo /root/.m2/repository
COPY --from=didresolver-build /root/.m2/repository /root/.m2/repository
COPY --from=nimbus-build /root/.m2/repository /root/.m2/repository
COPY --from=generic-lib-build /root/.m2/repository /root/.m2/repository
COPY repos/swiyu-core-business-service /src
WORKDIR /src
# --add-opens: lombok patches javac internals at compile time; needed on newer JDKs.
ENV MAVEN_OPTS="--add-opens jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.jvm=ALL-UNNAMED"
RUN mvn --no-transfer-progress -Dmaven.repo.local=/root/.m2/repository -Dmaven.test.skip=true -Dspotless.check.skip=true -Dcheckstyle.skip=true -Dmaven.gitcommitid.skip=true package

FROM eclipse-temurin:27_35-jre
WORKDIR /app
COPY --from=build /src/swiyu-core-business-service-app/target/swiyu-core-business-service-app*.jar /app/app.jar
EXPOSE 8200
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
