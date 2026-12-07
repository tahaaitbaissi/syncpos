# syntax=docker/dockerfile:1

# ---------- Build stage ----------
FROM eclipse-temurin:21-jdk-alpine AS build
WORKDIR /workspace

COPY .mvn .mvn
COPY mvnw pom.xml ./

# Normalize the wrapper line endings for Linux and warm the Maven cache.
RUN sed -i 's/\r$//' mvnw \
    && chmod +x mvnw \
    && ./mvnw -q -DskipTests dependency:go-offline

COPY src src
RUN ./mvnw -q -DskipTests package

# ---------- Runtime stage ----------
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app

RUN addgroup -S syncpos && adduser -S syncpos -G syncpos
COPY --from=build /workspace/target/syncpos-backend-0.0.1-SNAPSHOT.jar /app/app.jar

USER syncpos
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
