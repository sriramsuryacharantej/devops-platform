FROM alpine:3.21 AS schema
WORKDIR /sql
COPY *.sql ./
RUN cat *.sql > /init.sql

FROM postgres:17-alpine
COPY --from=schema /init.sql /docker-entrypoint-initdb.d/init.sql
