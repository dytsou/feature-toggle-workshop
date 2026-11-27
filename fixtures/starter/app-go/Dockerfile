FROM golang:1.26.8-alpine@sha256:8ac98ca534ac3f51e1f420a1dd2c15e74c75cfa0f23f3ad27eb5d7236c349a0c AS build
WORKDIR /src
COPY go.mod ./
RUN go mod download
COPY . .
RUN GOCACHE=/tmp/go-build-cache go build -trimpath -ldflags='-s -w' -o /out/gate .

FROM golang:1.26.8-alpine@sha256:8ac98ca534ac3f51e1f420a1dd2c15e74c75cfa0f23f3ad27eb5d7236c349a0c
RUN adduser -D -u 10001 gate
WORKDIR /app
COPY --from=build /out/gate /app/gate
COPY --from=build --chown=gate:gate /tmp/go-build-cache /tmp/go-build-cache
COPY static /app/static
COPY dev-entrypoint.sh /app/dev-entrypoint.sh
RUN chmod 755 /app/dev-entrypoint.sh
USER gate
EXPOSE 8080
CMD ["/app/dev-entrypoint.sh"]
