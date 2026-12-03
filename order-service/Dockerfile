FROM maven:3.9-eclipse-temurin-21-alpine AS build

WORKDIR /src

COPY pom.xml ./
RUN mvn -q -B dependency:go-offline

COPY src ./src
RUN mvn -q -B package -DskipTests \
    && jlink \
      --add-modules java.base,java.compiler,java.desktop,java.instrument,java.management,java.net.http,java.prefs,java.rmi,java.scripting,java.security.jgss,java.sql.rowset,jdk.jfr,jdk.unsupported \
      --strip-debug \
      --no-man-pages \
      --no-header-files \
      --compress=zip-6 \
      --output /opt/jre

FROM alpine:3.21

WORKDIR /app

RUN addgroup -g 1000 -S app && adduser -u 1000 -S -G app app

COPY --from=build /opt/jre /opt/jre
COPY --from=build --chown=1000:1000 /src/target/order-service.jar app.jar

ENV PATH="/opt/jre/bin:${PATH}"

USER 1000:1000

EXPOSE 8082

HEALTHCHECK --interval=10s --timeout=4s --start-period=40s --retries=5 \
  CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8082/health"]

ENTRYPOINT ["java", "-jar", "app.jar"]
