# Checkpoint 6 solution

Complete the release first. Then remove `gate` and ForwardAuth from the active
Compose and Traefik configuration by hand, delete the Gate source, and delete
`service_health_center`. Route directly to Kuma. Keep `flagr` defined but
outside this request path. `app/` is the FastAPI Gate and `app-go/` is the Go
Gate. Leave `fixtures/starter/` in place.

Follow the [Checkpoint 6 learner steps](../../docs/learner-guide.md#checkpoint-6移除-toggle).

1. With the Gate still present, set the flag Live and every segment to rollout
   100 and distribution 100% `health_center` / 0% `control`. Then run:

   ```sh
   ./scripts/verify/checkpoint-6.sh
   ```

   Expected: `CHECKPOINT 6A PASS`. This records phase `6A` and does not record
   a core pass. The next line names the file edits below. Hints are English.
   If the flag is still Off, `actual` is `flag Off`.

2. Edit the running files. Do not run the verifier yet.

   `compose.yaml`:

   - Delete the whole `gate` service: build context `${GATE_CONTEXT:-./app}`,
     `FLAGR_URL=http://flagr:18000`, `TARGET_URL=http://kuma:3001`, `PORT=8080`,
     `DEV_RELOAD=1`, the read-only source volume, `depends_on` for flagr and
     kuma, and the gate healthcheck.
   - Delete the `traefik` healthcheck.
   - On `flagr`, delete `expose: ["18000"]` and the healthcheck. Keep the
     image, `FLAGR_DB_DBCONNECTIONSTR`, volume `flagr-data:/data`, and network
     `private`.
   - On `kuma`, delete `expose: ["3001"]` and the healthcheck. Keep the image,
     volume `kuma-data:/app/data`, and network `private`.
   - Delete the whole `kuma-seed` service.
   - Keep volumes `flagr-data` and `kuma-data`, and networks `edge` and
     `private`.
   - The copied solution file also rewrites those volumes to the short form
     `volumes: ["flagr-data:/data"]`. The long form behaves the same.

   `traefik/dynamic.yml`:

   - On the `health` router (``Host(`health.localhost`)``), delete
     `middlewares: [gate-auth]` so the service stays `kuma`.
   - On `health-probe`, delete `priority: 100`. Keep ``Path(`/healthz`)`` and
     `ping@internal`.
   - Delete the `middlewares` block: `gate-auth` `forwardAuth` to
     `http://gate:8080/authorize`, the `workshop_identity` cookie, and response
     headers `X-Feature-Variant` and `X-Feature-Fallback`.
   - Keep the `flagr` router (``Host(`flagr.localhost`)`` to
     `http://flagr:18000`) and the kuma URL `http://kuma:3001`.

   `traefik/traefik.yml`:

   - Delete the `api` / `dashboard: false` block.
   - Keep entrypoint `web` on `:80`, ping, and the file provider.

   Then, from the repository root:

   ```sh
   docker compose up -d --remove-orphans
   ```

   That recreates services whose config changed and removes the orphan `gate`
   container (and `kuma-seed` if it is still present). `docker compose ps`
   lists traefik, flagr, and kuma. `git status` shows the three edited files.

3. From the repository root, delete the Gate source. This removes the FastAPI
   Gate in `app/` and the Go Gate in `app-go/`, including both Dockerfiles.
   Checkpoint 1 and 2's `evaluate.py`, `fallback.py`, `evaluate.go`, and
   `fallback.go`, plus the provided `create_flag.py` and `cmd/createflag`,
   live in those trees and are removed with them. It does not remove
   `fixtures/starter/`, `exercises/checkpoint4-split`, or
   `exercises/checkpoint4-split-py`.
   `./scripts/reset.sh --restore-source` brings the blank fill-in files back.

   ```sh
   git rm -r -f app app-go && rm -rf app app-go
   ```

4. Delete the teaching flag in OpenFlagr, then run:

   ```sh
   ./scripts/verify/checkpoint-6.sh
   ./scripts/doctor.sh --cleanup
   ```

   Expected: `CHECKPOINT 6 CORE PASS` and `doctor: cleanup ready`. If the Gate
   is already gone and the flag still exists, the verifier still fails with
   `service_health_center still exists`.

If you fall behind, `./scripts/apply-solution.sh 6` copies
`solutions/checkpoint-6/compose.yaml`, `solutions/checkpoint-6/traefik/traefik.yml`,
and `solutions/checkpoint-6/traefik/dynamic.yml` over the active files, runs
the same `docker compose up -d --remove-orphans`, and removes `app/` and
`app-go/`. It does not delete the flag. Return to the starter with
`./scripts/reset.sh --restore-source`.
