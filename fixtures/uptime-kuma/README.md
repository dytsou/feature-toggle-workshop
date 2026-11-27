# Uptime Kuma workshop fixture

This fixture is copied into a fresh `kuma-data` volume by the initializer. The
workshop seed has Uptime Kuma authentication disabled so the lesson can focus
on feature-toggle routing. That is a local teaching simplification, not a
production authentication or authorization design.

The frozen seed must contain exactly these monitors:

1. Feature Gate `/health` on the private Compose network.
2. OpenFlagr's `/api/v1/health` endpoint on the private Compose network.

Do not substitute the retired `demo-web` or `demo-api` targets. The image tag,
resolved digest, fixture manifest, checksum, and monitor records are one
compatibility tuple and must be updated together.

## Frozen fixture provenance

`data/kuma.db` was migrated by the pinned Uptime Kuma 1.23.16 image in
`images.lock`, then frozen with two HTTP monitors: `http://gate:8080/health`
and `http://flagr:18000/api/v1/health`. Both run every 20 seconds with a
5-second timeout. The seed has no monitor history, no usable password, and no
JWT secret; each runtime generates its own secret.

Validate the committed artifact before changing the compatibility tuple:

```sh
cd fixtures/uptime-kuma
shasum -a 256 -c SHA256SUMS
```

To rebuild, run the pinned image against an empty data directory until its
normal migrations finish, stop it cleanly, configure the auth-disabled demo
and the two monitors, remove generated secrets and history, then freeze the
SQLite database without WAL sidecars. Update `SHA256SUMS` and `images.lock`
together, and rehearse initialization against a fresh volume.
