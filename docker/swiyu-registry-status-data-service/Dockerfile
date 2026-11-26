# POC-local build of the official swiyu-registry-status-data-service source.
#
# Same rationale/approach as docker/swiyu-registry-identifier-data-service/Dockerfile:
# the official Dockerfile/build depend on FOITT-internal-only infrastructure (base image
# + ch.admin.bit.jeap:jeap-spring-boot-parent, absent from Maven Central). This Dockerfile
# builds the *unmodified* official source against the shared local Maven stub repo
# (docker/maven-stubs) and packages the result on a public JRE.
#
# Build context MUST be the repository root (see docker/swiyu-registry-status-data-service/compose.yml).

FROM maven:3.9-eclipse-temurin-25 AS stub-repo
COPY docker/maven-stubs /stubs
RUN /stubs/build-stub-repo.sh /stubs /stubrepo

FROM maven:3.9-eclipse-temurin-25 AS build
COPY --from=stub-repo /stubrepo /root/.m2/repository
COPY repos/swiyu-registry-status-data-service /src
WORKDIR /src
# --add-opens: lombok patches javac internals at compile time; needed on newer JDKs.
ENV MAVEN_OPTS="--add-opens jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED --add-opens jdk.compiler/com.sun.tools.javac.jvm=ALL-UNNAMED"
RUN mvn --no-transfer-progress -Dmaven.repo.local=/root/.m2/repository -DskipTests package

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /src/target/swiyu-registry-status-data-service*.jar /app/app.jar
EXPOSE 8290
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
