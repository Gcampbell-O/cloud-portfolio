# ---------- Stage 1: build ----------
# A full JDK + Maven image, used only to compile. None of it ships.
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /src

# Copy pom.xml alone first and download dependencies.
# This layer is cached: it only rebuilds when pom.xml changes, not on every code edit.
COPY pom.xml .
RUN mvn -q -B dependency:go-offline

# Now the source code, then package the app.
# Tests are skipped here because the context test needs a live database;
# in CI they run in their own step.
COPY src ./src
RUN mvn -q -B package -DskipTests

# ---------- Stage 2: run ----------
# Only a Java runtime (JRE): no compiler, no Maven, a smaller attack surface.
FROM eclipse-temurin:17-jre
WORKDIR /app

# Patch OS packages the base image hasn't picked up yet
# (Trivy found a fixable glibc CVE). Runs as root, so it must come before USER.
# Deleting the apt lists afterwards keeps the layer small.
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*

# Remove Pebble, a Go service manager the base image ships but this app never uses
# (it starts with java -jar). The CI Trivy gate found 5 HIGH Go stdlib CVEs in it
# (CVE-2026-97044 and others). apt didn't install it, so apt-get upgrade can't patch it.
# If the app doesn't need it, it shouldn't ship: a smaller attack surface.
RUN rm -f /usr/bin/pebble

# A dedicated non-root user, so a compromised app isn't root in the container.
RUN groupadd --system app && useradd --system --gid app --no-create-home app

COPY --from=build /src/target/*.jar app.jar
USER app

EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
