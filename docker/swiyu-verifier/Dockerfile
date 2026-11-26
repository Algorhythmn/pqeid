# Local build of the official swiyu-verifier source, using public base images only.
# Content mirrors what used to live as repos/swiyu-verifier/Dockerfile.pqeid before it was
# reverted out of the submodule (see docker/README.md) - relocated here so the official
# repo stays untouched, matching the pattern used for the registry data services.
#
# Build context MUST be the repository root (see docker/swiyu-verifier/compose.yml).

# Builds nimbus-jose-jwt FROM SOURCE (repos/nimbus-jose-jwt) instead of letting downstream
# builds pull the published jar from Maven Central - see docker/swiyu-issuer/Dockerfile for
# the detailed rationale (same fork, same two-version install: 10.8 for
# swiyu-generic-java-lib, 10.9.1 for swiyu-verifier's own direct dependency).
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
# pins - see docker/swiyu-issuer/Dockerfile for the detailed rationale (no Rust toolchain
# needed here; the Rust build + UniFFI codegen happens on the host via
# scripts/build-didresolver.sh and its output is committed into repos/didresolver-kotlin).
FROM eclipse-temurin:21-jdk AS didresolver-build
WORKDIR /didresolver-kotlin
COPY repos/didresolver-kotlin/ ./
RUN ./gradlew --console=plain publishToMavenLocal

# Builds the shared ch.admin.swiyu:* helper libs (swiyu-jws-signature-service, ...) FROM
# SOURCE (repos/swiyu-generic-java-lib) instead of letting swiyu-verifier's own build
# download the published jars from Maven Central - see docker/swiyu-issuer/Dockerfile.
# IMPORTANT: repos/swiyu-generic-java-lib must stay at version 1.6.4 in its own pom.xml
# (matching swiyu-verifier's <generic-java-lib.version>).
FROM maven:3.9-eclipse-temurin-21 AS generic-lib-build
WORKDIR /generic-lib
COPY --from=nimbus-build /root/.m2/repository /root/.m2/repository
COPY --from=didresolver-build /root/.m2/repository /root/.m2/repository
COPY repos/swiyu-generic-java-lib/ ./
RUN mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install

FROM eclipse-temurin:21-jdk AS build
WORKDIR /build
# Seed the local Maven repo with the locally-built nimbus + generic-java-lib artifacts
# before swiyu-verifier's own dependency resolution runs, so it finds them instead of
# Central.
COPY --from=generic-lib-build /root/.m2/repository /root/.m2/repository
COPY repos/swiyu-verifier/mvnw repos/swiyu-verifier/mvnw.cmd repos/swiyu-verifier/pom.xml ./
COPY repos/swiyu-verifier/.mvn .mvn
COPY repos/swiyu-verifier/pgp pgp
COPY repos/swiyu-verifier/verifier-service/pom.xml verifier-service/pom.xml
COPY repos/swiyu-verifier/verifier-service/specs verifier-service/specs
COPY repos/swiyu-verifier/verifier-application/pom.xml verifier-application/pom.xml
# pgpverify would otherwise reject the locally-installed jars above (no PGP signature
# attached, unlike the ones published to Maven Central).
RUN ./mvnw -Dpgpverify.skip=true dependency:go-offline -q
COPY repos/swiyu-verifier/verifier-service/src verifier-service/src
COPY repos/swiyu-verifier/verifier-application/src verifier-application/src
RUN ./mvnw --batch-mode -Dpgpverify.skip=true clean generate-resources install -DskipTests -q

FROM eclipse-temurin:27_35-jre
WORKDIR /app
EXPOSE 8080

COPY repos/swiyu-verifier/certs/root_ca_vi.crt /certs-app/root_ca_vi.crt
COPY repos/swiyu-verifier/certs/swiss_gov_e_root01.crt /certs-app/swiss_gov_e_root01.crt
RUN keytool -importcert -alias root_ca_vi \
        -file /certs-app/root_ca_vi.crt \
        -keystore $JAVA_HOME/lib/security/cacerts \
        -storepass changeit -noprompt && \
    keytool -importcert -alias swiss_gov_e_root01 \
        -file /certs-app/swiss_gov_e_root01.crt \
        -keystore $JAVA_HOME/lib/security/cacerts \
        -storepass changeit -noprompt

COPY --from=build /build/verifier-application/target/*.jar app.jar

ENTRYPOINT ["java", \
    "-Duser.timezone=Europe/Zurich", \
    "-Dfile.encoding=UTF-8", \
    "-Dspring.config.location=classpath:bootstrap.yml,classpath:application.yml,optional:file:/vault/secrets/database-credentials.yml", \
    "-jar", "/app/app.jar"]
