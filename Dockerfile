# Build stage: compile the Java sources
FROM eclipse-temurin:11-jdk AS build
WORKDIR /app
COPY Build.java ./
COPY src ./src
RUN java Build.java

# Run stage: smaller image with only what is needed
FROM eclipse-temurin:11-jre
WORKDIR /app
COPY --from=build /app/out ./out
ADD --chmod=644 https://repo1.maven.org/maven2/com/mysql/mysql-connector-j/8.4.0/mysql-connector-j-8.4.0.jar lib/mysql-connector-j.jar
COPY web ./web
ENV HOST=0.0.0.0 PORT=8080
USER 10001
EXPOSE 8080
CMD ["java", "-Dsun.net.httpserver.maxReqTime=30", "-Dsun.net.httpserver.maxRspTime=60", "-cp", "out:lib/mysql-connector-j.jar", "bidex.Main"]
