# POC-local build of the official swiyu-registry-identifier-data-service source.
#
# The official Dockerfile (repos/swiyu-registry-identifier-data-service/Dockerfile) is
# not usable outside the FOITT network: it starts FROM an internal-only base image and
# the project inherits ch.admin.bit.jeap:jeap-spring-boot-parent, which does not exist
# on Maven Central. This Dockerfile builds the *unmodified* official source against a
# small local Maven repo (docker/maven-stubs) that stands in for those internal-only
# jeap artifacts with public equivalents, then packages the result on a public JRE.
#
# Build context MUST be the repository root (see docker/swiyu-registry-identifier-data-service/compose.yml).

FROM maven:3.9-eclipse-temurin-25 AS stub-repo
COPY docker/maven-stubs /stubs
RUN /stubs/build-stub-repo.sh /stubs /stubrepo

FROM maven:3.9-eclipse-temurin-25 AS build
COPY --from=stub-repo /stubrepo /root/.m2/repository
COPY repos/swiyu-registry-identifier-data-service /src
WORKDIR /src
# --add-opens: lombok patches javac internals at compile time; needed on newer JDKs.
ENV MAVEN_OPTS="--add-opens jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.jvm=ALL-UNNAMED"
RUN mvn --no-transfer-progress -Dmaven.repo.local=/root/.m2/repository -DskipTests package

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /src/target/swiyu-registry-identifier-data-service*.jar /app/app.jar
EXPOSE 8190
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
