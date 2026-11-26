# Builds nimbus-jose-jwt FROM SOURCE (repos/nimbus-jose-jwt) under the "10.9.1" alias
# didtoolbox-java's own pom.xml pins - same pattern as docker/swiyu-issuer/Dockerfile.
# Without this, JwkUtils' MLDSAKey/MLDSAKeyGenerator (used for the --assert/--auth ML-DSA and
# composite verification method keys) resolve against the published (classical-only) nimbus-jose-jwt
# jar from Maven Central instead of the local ML-DSA fork, and fail to compile.
FROM maven:3.9-eclipse-temurin-21 AS nimbus-build
WORKDIR /pqeid
COPY repos/nimbus-jose-jwt repos/nimbus-jose-jwt
COPY .git/modules/repos/nimbus-jose-jwt .git/modules/repos/nimbus-jose-jwt
WORKDIR /pqeid/repos/nimbus-jose-jwt
RUN mvn --no-transfer-progress -Dgpg.skip=true versions:set -DnewVersion=10.9.1 -DgenerateBackupPoms=false \
 && mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true -Dmaven.javadoc.skip=true install

FROM eclipse-temurin:21-jdk AS didresolver-build
WORKDIR /didresolver-kotlin
COPY repos/didresolver-kotlin/ ./
RUN ./gradlew --console=plain publishToMavenLocal

# Builds didtoolbox-java from source at the current HEAD (2.3.0-SNAPSHOT), not the
# published Maven Central release the repo's own Dockerfile pins (2.0.0) - the user
# explicitly wants the current repo version since the deps that used to block newer
# versions have since been updated upstream.
FROM maven:3.9-eclipse-temurin-25 AS build
WORKDIR /build
COPY --from=nimbus-build /root/.m2/repository /root/.m2/repository
COPY --from=didresolver-build /root/.m2/repository /root/.m2/repository
COPY repos/didtoolbox-java/ ./
RUN mvn --no-transfer-progress -Dmaven.test.skip=true -Dgpg.skip=true package

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /build/target/didtoolbox-*-jar-with-dependencies.jar /app/didtoolbox.jar
ENTRYPOINT ["java", "-jar", "/app/didtoolbox.jar"]
