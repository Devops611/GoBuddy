# Pinned builder and runtime. Rebuild with --no-cache after changing pins.
FROM rust:1.93-slim-bookworm@sha256:5b9332190bb3b9ece73b810cd1f1e9f06343b294ce184bcb067f0747d7d333ea AS builder
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY src ./src
RUN cargo build --locked --release --bin dobuddy-api --bin hash-password

FROM debian:bookworm-slim AS runtime
RUN groupadd --system --gid 10001 gobuddy \
    && useradd --system --uid 10001 --gid gobuddy --no-create-home --shell /usr/sbin/nologin gobuddy
COPY --from=builder /src/target/release/dobuddy-api /usr/local/bin/dobuddy-api
COPY --from=builder /src/target/release/hash-password /usr/local/bin/hash-password
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/dobuddy-api"]
