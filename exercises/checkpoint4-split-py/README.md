# Checkpoint 4 exercise: evaluate the flag 100 times (Python)

`main.py` sends `POST /api/v1/evaluation` to OpenFlagr for `user_001` … `user_100`
(flag `service_health_center`, `entityType: user`, context `team: general`, `beta: false`,
the same request the Checkpoint 4 verifier sends) and prints one symbol per evaluation:

| Symbol | Meaning |
| --- | --- |
| `o` | `health_center` (new version) |
| `+` | `control` (old version), including an empty `variantKey` when the rollout misses |
| `x` | the evaluation failed (network, HTTP, or JSON error) |
| `?` | an unexpected variant |

Then it prints the counts and percentages. The program uses only the Python standard library.
Output, colors, `NO_COLOR`, and the exit code match `exercises/checkpoint4-split`.

## Run

From the repository root, with the workshop stack running (`./scripts/init.sh`):

```sh
./exercises/checkpoint4-split-py/run.sh
```

`run.sh` runs `uv run --no-project --offline python main.py` inside the locked
`ghcr.io/astral-sh/uv:python3.13-bookworm-slim` image on the Compose network
`<project>_private`. The project name comes from `COMPOSE_PROJECT_NAME`, otherwise
from `docker compose config`, and falls back to `feature-toggle-workshop`, so the
default network is `feature-toggle-workshop_private`. It talks to `http://flagr:18000` directly.
You do not need Python on the host. The private network has no internet; the
script does not install packages.

With uv on the host, through Traefik:

```sh
cd exercises/checkpoint4-split-py && uv run --no-project python main.py
```

Options: `-n 200` (number of users), `-flag <key>`, `-url <base URL>` (default
`$FLAGR_URL`, else `http://flagr.localhost:8080`). Set `NO_COLOR=1` to turn colors off.
The exit code is 1 when any evaluation failed.

## Exercise

See Checkpoint 4, "用程式打 100 次看分流比例", in the handout. Run it after Checkpoint 4, try
Rollout % 20 → 50 → 100 with the general Distribution at 100% `health_center`, then restore
Rollout 100 and Distribution 50/50 and rerun `./scripts/verify/checkpoint-4.sh`.
