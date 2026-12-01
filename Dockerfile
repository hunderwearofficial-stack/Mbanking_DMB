# Stage 1: Build Go binaries (latest patched Go 1.26 toolchain)
FROM golang:1.26-alpine AS builder

RUN apk add --no-cache git ca-certificates tzdata

WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

COPY . .
# server: API · migrate: versioned schema migrations (schema-owner role)
# auditverify: read-only audit chain check · rekey: PII key rotation
RUN for c in api migrate auditverify rekey; do \
      CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o /app/bin/$c ./cmd/$c || exit 1; \
    done && mv /app/bin/api /app/bin/server

# Stage 2: Minimal runtime, non-root (audit DMB-019)
FROM alpine:3.20

RUN apk add --no-cache ca-certificates tzdata \
    && addgroup -S app && adduser -S -G app -H -s /sbin/nologin app
ENV TZ=Asia/Jakarta

WORKDIR /app

COPY --from=builder /app/bin/ /app/
COPY --from=builder /app/web /app/web
# BUG-06: CS call recordings are written by the service user to a persisted directory.
RUN mkdir -p /app/web/admin/uploads /app/storage/call_recordings \n    && chown -R app:app /app/web/admin/uploads /app/storage \n    && chmod 750 /app/storage /app/storage/call_recordings

USER app

EXPOSE 8080

CMD ["/app/server"]
