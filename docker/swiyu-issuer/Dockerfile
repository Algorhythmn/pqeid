# Local build of the official swiyu-issuer source, using public base images only.
# Content mirrors what used to live as repos/swiyu-issuer/Dockerfile.pqeid before it was
# reverted out of the submodule (see docker/README.md) - relocated here so the official
# repo stays untouched, matching the pattern used for the registry data services.
#
# Build context MUST be the repository root (see docker/swiyu-issuer/compose.yml).

# Builds nimbus-jose-jwt FROM SOURCE (repos/nimbus-jose-jwt) instead of letting downstream
# builds pull the published jar from Maven Central. This is currently the "ml-dsa-work"
# branch of the snazy/nimbus-jose-jwt fork (https://bitbucket.org/snazy/nimbus-jose-jwt) -
# NOT the official Connect2id repo - which has ML-DSA (post-quantum) signature support
# merged in on top of upstream 10.9.
# Its own pom.xml says version 10.9-SNAPSHOT, which matches neither of the two versions
# actually pinned across this project's consumers, so it's installed under BOTH:
#   - 10.8    (swiyu-generic-java-lib, swiyu-core-business-service)
#   - 10.9.1  (swiyu-issuer, swiyu-verifier, direct dependency)
# Both .git copies below are needed because these are git submodules (gitdir indirection
# to ../../.git/modules/repos/<name>) - buildnumber-maven-plugin (bound at validate) reads
# real git metadata. The relative directory structure (repos/<name> + .git/modules/repos/
# <name> at the same depth) must be preserved as-is, not flattened into a single WORKDIR,
# so that the "../../.git/modules/..." gitdir pointer in repos/nimbus-jose-jwt/.git still
# resolves correctly inside the image (same pattern as docker/jeap-libs/Dockerfile).
FROM maven:3.9-eclipse-temurin-21 AS nimbus-build
WORKDIR /pqeid
COPY repos/nimbus-jose-jwt repos/nimbus-jose-jwt
COPY .git/modules/repos/nimbus-jose-jwt .git/modules/repos/nimbus-jose-jwt
WORKDIR /pqeid/repos/nimbus-jose-jwt
RUN mvn --no-transfer-progress -Dgpg.skip=true versions:set -DnewVersion=10.8 -DgenerateBackupPoms=false \
 && mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install \
 && mvn --no-transfer-progress -Dgpg.skip=true versions:set -DnewVersion=10.9.1 -DgenerateBackupPoms=false \
 && mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install

# Installs ch.admin.swiyu:didresolver (repos/didresolver-kotlin) into the local Maven repo
# under the exact coordinates (2.8.2) swiyu-generic-java-lib's swiyu-did-resolver-adapter
# pins - same "seed .m2 before downstream resolution" idea as nimbus-jose-jwt above, so
# local ML-DSA (AKP publicKeyJwk) patches to repos/didresolver take effect instead of the
# published (EC-only) jar from Maven Central. No Rust toolchain needed here: the actual
# Rust build + UniFFI Kotlin codegen happens on the host via scripts/build-didresolver.sh,
# whose output (generated bindings + compiled native lib) is committed into
# repos/didresolver-kotlin directly, mirroring how the upstream project's own CI pushes
# generated bindings to that same companion repo. This stage only packages what's already
# there via Gradle. signAllPublications() is disabled in that repo's build.gradle.kts (no
# GPG signatory here; this build is never pushed/released for real).
FROM eclipse-temurin:21-jdk AS didresolver-build
WORKDIR /didresolver-kotlin
COPY repos/didresolver-kotlin/ ./
RUN ./gradlew --console=plain publishToMavenLocal

# Builds the shared ch.admin.swiyu:* helper libs (swiyu-jws-signature-service,
# swiyu-jwe-util, swiyu-jwt-util, swiyu-dpop-util, swiyu-did-resolver-adapter,
# swiyu-jwt-validator, ...) FROM SOURCE (repos/swiyu-generic-java-lib) instead of letting
# swiyu-issuer's own build download the published jars from Maven Central. This is what
# makes local edits to that repo show up when swiyu-issuer is rebuilt.
# IMPORTANT: repos/swiyu-generic-java-lib must stay at version 1.6.4 in its own pom.xml
# (matching swiyu-issuer's <generic-java-lib.version>) - Maven only prefers the
# already-installed local-repo copy over Central when the groupId:artifactId:version
# triple matches exactly; bumping the version in one without the other breaks this.
FROM maven:3.9-eclipse-temurin-21 AS generic-lib-build
WORKDIR /generic-lib
# Seed with the locally-built nimbus (version 10.8, what swiyu-generic-java-lib's poms pin)
# and didresolver (2.8.2, what swiyu-did-resolver-adapter's pom.xml pins) before its own
# dependency resolution runs.
COPY --from=nimbus-build /root/.m2/repository /root/.m2/repository
COPY --from=didresolver-build /root/.m2/repository /root/.m2/repository
COPY repos/swiyu-generic-java-lib/ ./
RUN mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install

FROM eclipse-temurin:21-jdk AS build
WORKDIR /build
# Seed the local Maven repo with the locally-built generic-java-lib artifacts before
# swiyu-issuer's own dependency resolution runs, so it finds them instead of Central.
COPY --from=generic-lib-build /root/.m2/repository /root/.m2/repository
COPY repos/swiyu-issuer/mvnw repos/swiyu-issuer/mvnw.cmd repos/swiyu-issuer/pom.xml ./
COPY repos/swiyu-issuer/.mvn .mvn
COPY repos/swiyu-issuer/pgp pgp
COPY repos/swiyu-issuer/issuer-service/pom.xml issuer-service/pom.xml
COPY repos/swiyu-issuer/issuer-service/specs issuer-service/specs
COPY repos/swiyu-issuer/issuer-application/pom.xml issuer-application/pom.xml
# pgpverify would otherwise reject the locally-installed generic-java-lib jars above
# (no PGP signature attached, unlike the ones published to Maven Central).
RUN ./mvnw -Dpgpverify.skip=true dependency:go-offline -q
COPY repos/swiyu-issuer/issuer-service/src issuer-service/src
COPY repos/swiyu-issuer/issuer-application/src issuer-application/src
RUN ./mvnw --batch-mode -Dpgpverify.skip=true clean generate-resources install -DskipTests -q

FROM eclipse-temurin:27_35-jre
WORKDIR /app
EXPOSE 8080

COPY repos/swiyu-issuer/certs/root_ca_vi.crt /certs-app/root_ca_vi.crt
RUN keytool -importcert \
    -alias root_ca_vi \
    -file /certs-app/root_ca_vi.crt \
    -keystore $JAVA_HOME/lib/security/cacerts \
    -storepass changeit \
    -noprompt

COPY --from=build /build/issuer-application/target/*.jar app.jar

ENTRYPOINT ["java", \
    "-Duser.timezone=Europe/Zurich", \
    "-Dfile.encoding=UTF-8", \
    "-Dspring.config.location=classpath:bootstrap.yml,classpath:application.yml,optional:file:/vault/secrets/database-credentials.yml", \
    "-jar", "/app/app.jar"]
