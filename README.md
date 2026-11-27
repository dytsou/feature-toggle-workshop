[繁體中文](README.zh-TW.md)

# Feature Toggle Workshop

This is a local Docker Compose workshop for learning a release-toggle lifecycle:
evaluation, safe fallback, context targeting, canary rollout, kill switch, and
cleanup.

Prerequisites: Docker Desktop or OrbStack with Compose, a browser, and the
host's `curl` and `jq` (the verifiers read OpenFlagr's JSON with them). Go is
not needed on the host. Port 8080 on 127.0.0.1 must be free.

Use this README and the verifier output as the guide: each verifier prints what
it expected, what it found, and the next step. Verifier hints and next-step
lines are in English.

## How the stack fits together

- **Traefik** publishes `127.0.0.1:${WORKSHOP_PORT:-8080}`. `flagr.localhost` goes to OpenFlagr.
- **`health.localhost`** goes to Uptime Kuma, but Traefik first asks the **Gate** (`gate`) through ForwardAuth.
- **The Gate** (FastAPI by default, or Go) asks OpenFlagr for the `service_health_center` decision. `health_center` returns 204, so the request reaches the dashboard. `control` returns 403 with the Early Access page. If OpenFlagr fails, the Gate uses `control` and sets `X-Feature-Fallback: true`.
- **Uptime Kuma** monitors the Gate's `/health` and OpenFlagr's health endpoint.

## Quick start

Run every command from the repository root:

```sh
./scripts/init.sh                 # FastAPI Gate; first run builds images; ends with: doctor: checkpoint0 ready
./scripts/doctor.sh               # re-check until Checkpoint 6 removes the Gate; after that use --cleanup
open http://flagr.localhost:8080  # OpenFlagr: no flag yet
open 'http://health.localhost:8080/?as=alice'  # 403 with a TODO message until Checkpoint 1 is filled; then 403 Early Access until Alice is enabled; then the Kuma dashboard
```

`./scripts/init.sh` starts the FastAPI Gate. `./scripts/init.sh go` starts the Go Gate.
Details, including `make` targets, are in
[Choosing a Gate implementation](#choosing-a-gate-implementation).

The workshop never seeds the teaching flag `service_health_center`. You create it
during Checkpoint 1, either with the provided helper,
`uv run --directory app python -m feature_gate.create_flag` or
`go run -C app-go ./cmd/createflag`, or in the OpenFlagr UI. The Python helper
needs [uv](https://docs.astral.sh/uv/) on the host; the Go helper needs Go.
`./scripts/init.sh` runs `uv sync --directory app` and `go mod download -C app-go`
when those tools and the Gate source are present. A missing tool does not block
init.

## Checkpoints

After each checkpoint, run its verifier and look for `CHECKPOINT N CORE PASS`.

| Checkpoint | What you do | Verifier command | Pass output |
| --- | --- | --- | --- |
| 0 | `./scripts/init.sh` brings up the stack; the Gate answers 403 with a TODO | `./scripts/doctor.sh` | `doctor: checkpoint0 ready` |
| 1 | Fill `evaluate_flag` and `route_variant`; create `service_health_center`; only Alice gets the dashboard | `./scripts/verify/checkpoint-1.sh` | `CHECKPOINT 1 CORE PASS` |
| 2 | Fill `fallback_decision`. The verifier stops OpenFlagr briefly, and Alice gets a fallback 403 | `./scripts/verify/checkpoint-2.sh` | `CHECKPOINT 2 CORE PASS` |
| 3 | Keep SRE and Beta above `general`, and add Beta so Bob gets `health_center`. Carol stays `control` | `./scripts/verify/checkpoint-3.sh` | `CHECKPOINT 3A PASS (Alice only)`, then `CHECKPOINT 3 CORE PASS` |
| 4 | Canary: set the `general` distribution to 90/10, then 50/50 (`control` / `health_center`). SRE and Beta stay at 100% `health_center` | `./scripts/verify/checkpoint-4.sh` | `CHECKPOINT 4A PASS` at 90/10, then `CHECKPOINT 4 CORE PASS` at 50/50 |
| 5 | Kill switch: keep the flag Live, then switch it Off | `./scripts/verify/checkpoint-5.sh` | `CHECKPOINT 5A PASS`, then `CHECKPOINT 5B PASS` (mitigation), then `CHECKPOINT 5 CORE PASS` |
| 6 | Remove the toggle: the Gate, ForwardAuth, the flag, and the Gate source | `./scripts/verify/checkpoint-6.sh` | `CHECKPOINT 6A PASS`, then `CHECKPOINT 6 CORE PASS` |
| Bonus 5.1 (optional) | Live; `general` at 100% `control`; SRE and Beta stay `health_center` | `./scripts/verify/checkpoint-5.sh --bonus 5.1` | `BONUS 5.1 PASS` |

Checkpoint 1 and 2 blanks are in the Gate source, and each one has an answer file beside it:

- Checkpoint 1: `evaluate_flag` and `route_variant` in `app/feature_gate/evaluate.py`, or `evaluateFlag` and `routeVariant` in `app-go/evaluate.go`. The English comments name the Flagr call. Answers: `evaluate.py.ans` and `evaluate.go.ans`.
- Checkpoint 2: `fallback_decision` in `app/feature_gate/fallback.py`, or `fallbackDecision` in `app-go/fallback.go`. Answers: `fallback.py.ans` and `fallback.go.ans`.
- An unfilled blank keeps the Gate up and returns HTTP 403 with its TODO text. Initialization fills neither blank.
- `./scripts/apply-solution.sh 1` or `2` copies the answers over the learner files. It does not create the flag.

Checkpoint 4 includes an exercise that hits the flag 100 times to show the
split. The Go version is `./exercises/checkpoint4-split/run.sh`, and the Python
version is `./exercises/checkpoint4-split-py/run.sh`. Both use the same symbols
and colors, and both accept `NO_COLOR`, `-n`, `-flag`, `-url`, and `FLAGR_URL`.

Checkpoint 5 uses the same `./scripts/verify/checkpoint-5.sh` command for three results.
While the flag is Live and the general segment is 100% `control` / 0% `health_center`,
it prints `CHECKPOINT 5A PASS`. After the flag is Off and Uptime Kuma is stopped or
unhealthy, it prints `CHECKPOINT 5B PASS` (mitigation; not a core pass). After Kuma
is healthy again and the flag is still Off, it prints `CHECKPOINT 5 CORE PASS`.

Checkpoint 6 removes the toggle, in this order:

1. With the Gate still running, set the flag Live and every segment to rollout 100 with distribution 100% `health_center` / 0% `control`. Run `./scripts/verify/checkpoint-6.sh`. It prints `CHECKPOINT 6A PASS` and records no core pass.
2. Edit `compose.yaml` and delete the `gate` service. In `traefik/dynamic.yml`, delete the `gate-auth` middleware: the reference on the `health` router and the `forwardAuth` block. Then run `docker compose up -d --remove-orphans`.
3. Delete the Gate source with `git rm -r -f --ignore-unmatch app app-go && rm -rf app app-go`. `--ignore-unmatch` keeps this from failing when `app/` or `app-go/` is not yet tracked by git. Leave `fixtures/starter/` and `exercises/` in place.
4. Delete the `service_health_center` flag in OpenFlagr.
5. Run `./scripts/verify/checkpoint-6.sh`. It prints `CHECKPOINT 6 CORE PASS`. Then run `./scripts/doctor.sh --cleanup`, which prints `doctor: cleanup ready`.

`./scripts/apply-solution.sh 6` is the fallback if you fall behind. It copies the
three Checkpoint 6 files from `solutions/checkpoint-6/`, runs the Compose command,
and removes `app/` and `app-go/`. It does not delete the flag.

Reset options:

- `./scripts/reset.sh` clears runtime data (including OpenFlagr flags) and keeps
  source edits. It refuses to run after Checkpoint 6.
- `./scripts/reset.sh --restore-source` also overwrites the files listed in
  `fixtures/starter/manifest.txt`, including `app/` and `app-go/`, which brings
  back the blank fill-in files and returns to Checkpoint 0 (use it after
  Checkpoint 6).
- `./scripts/reset.sh --kuma` refreshes only Kuma's runtime data.

`WORKSHOP_PORT` changes the published loopback port (default `8080`).
`FLAGR_URL` and `HEALTH_URL` override the OpenFlagr and dashboard URLs the
scripts call. `COMPOSE_PROJECT_NAME` overrides the Compose project name used
for the Kuma volume and the Checkpoint 4 exercise network. Leave them unset
to keep the defaults (`http://flagr.localhost:8080`,
`http://health.localhost:8080`, project `feature-toggle-workshop`).

Uptime Kuma authentication is disabled in the local fixture. That is a
workshop simplification, not a production security design. Its frozen monitors
are Feature Gate `/health` and OpenFlagr health.

## Choosing a Gate implementation

The default implementation is FastAPI, with its source in `app/`. The Go
implementation is in `app-go/`. Both use the same Compose service name `gate`,
the same port `8080`, the same routes, the same ForwardAuth headers, and the
same Early Access page, so Traefik and `scripts/verify/` do not need to change.
The later start command replaces the running Gate container.

### Starting the stack

```sh
make up                  # FastAPI
make up go               # Go
make up fastapi          # FastAPI, named explicitly
make up IMPL=go          # Go, chosen with a variable

./scripts/start.sh       # FastAPI
./scripts/start.sh go    # Go
./scripts/start.sh fastapi

./scripts/init.sh        # FastAPI, then runs doctor
./scripts/init.sh go     # Go, then runs doctor
```

With no argument, `./scripts/start.sh` and `./scripts/init.sh` both start
FastAPI. An unrecognized argument prints usage and exits 2.

### Stopping, resetting, and verifying

```sh
make down                # stop the stack; may be followed by go or fastapi
make down-go
make down-fastapi
make reset               # clear runtime data, then init again with FastAPI
make reset go            # clear runtime data, then start with Go
make verify              # run Checkpoints 1-5 and Bonus 5.1 against the current stack; stops at the first failure
make verify go

./scripts/down.sh
./scripts/down.sh go
```

`make verify` does not change the OpenFlagr flag and does not run Checkpoint 6.

## Gate application shape

The default FastAPI Gate is `app/`. The Go Gate in `app-go/` stays available and follows the same composition-root layout:

- `app-go/internal/config` loads defaults, environment variables, and flags in a
  predictable order, then validates the runtime contract.
- `app-go/main.go` catches `SIGTERM`, and `app-go/server.go` wires the evaluator
  into HTTP handlers, centralizes safe problem responses, and drains the server
  before exit.
- `app-go/flagr.go` keeps the Flagr client. `evaluate.go` and `fallback.go` are
  the Checkpoint 1 and 2 blanks, while `app-go/users.go` is the local demo
  identity policy used by the workshop.

The container still exposes the same workshop contract. For local experiments
the gate accepts `PORT`, `HOST`, `FLAGR_URL`, `EVALUATION_TIMEOUT`,
`REQUEST_TIMEOUT`, and `SHUTDOWN_TIMEOUT`; equivalent flags use kebab-case
(`--flagr-url`, `--evaluation-timeout`, and so on).

## License

This project is licensed under the [MIT License](LICENSE).
