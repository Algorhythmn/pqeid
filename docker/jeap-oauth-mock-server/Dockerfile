# Local build of the official jeap-oauth-mock-server source (open-source, jeap-admin-ch),
# used to unblock swiyu-core-business-service's OAuth2 resource server validation locally
# (see memory pqeid-jeap-real-libs). Needs its own, newer set of real jeap libraries than
# swiyu-core-business-service (see build-jeap-libs.sh in this directory).
#
# Build context MUST be the repository root.

FROM maven:3.9-eclipse-temurin-25 AS jeap-libs
WORKDIR /pqeid
COPY repos/jeap-internal-spring-boot-parent repos/jeap-internal-spring-boot-parent
COPY repos/jeap-spring-boot-starters repos/jeap-spring-boot-starters
COPY repos/jeap-spring-boot-parent repos/jeap-spring-boot-parent
COPY .git/modules/repos/jeap-internal-spring-boot-parent .git/modules/repos/jeap-internal-spring-boot-parent
COPY .git/modules/repos/jeap-spring-boot-starters .git/modules/repos/jeap-spring-boot-starters
COPY .git/modules/repos/jeap-spring-boot-parent .git/modules/repos/jeap-spring-boot-parent
COPY docker/jeap-oauth-mock-server/build-jeap-libs.sh /jeap-libs/build-jeap-libs.sh
RUN sh /jeap-libs/build-jeap-libs.sh /pqeid/repos /jeap-repo

FROM maven:3.9-eclipse-temurin-25 AS build
COPY --from=jeap-libs /jeap-repo /root/.m2/repository
COPY repos/jeap-oauth-mock-server /src
WORKDIR /src
ENV MAVEN_OPTS="--add-opens jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.jvm=ALL-UNNAMED"
# The jeap-oauth-mock-server module (unlike swiyu-core-business-service) never declares
# spring-boot-maven-plugin with an explicit <executions> in its own pom, so "package" alone
# produces a plain (non-executable) jar. Force repackage explicitly instead of touching the
# official source.
RUN mvn --no-transfer-progress -Dmaven.repo.local=/root/.m2/repository -Dmaven.test.skip=true -Dspotless.check.skip=true -Dcheckstyle.skip=true -Dmaven.gitcommitid.skip=true package spring-boot:repackage -pl jeap-oauth-mock-server -am

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /src/jeap-oauth-mock-server/target/jeap-oauth-mock-server*.jar /app/app.jar
COPY docker/jeap-oauth-mock-server/config /app/config
EXPOSE 8180
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
