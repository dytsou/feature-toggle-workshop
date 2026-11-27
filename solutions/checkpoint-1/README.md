# Checkpoint 1 solution

Create `service_health_center`, add `control` and `health_center`, enable it,
and assign `health_center` to Alice: segment `SRE` (rollout 100, constraint
`team == "sre"`, 100% `health_center`) above segment `general` (rollout 100,
no constraint, 100% `control`), then switch the flag to Live.

Learners fill the short `TODO(checkpoint 1-x)` blanks in `evaluate_flag` and
`route_variant` in `app/feature_gate/evaluate.py`, or `evaluateFlag` and
`routeVariant` in `app-go/evaluate.go`. The request boilerplate is already
there. An unfilled blank keeps the Gate up and returns that TODO as HTTP 403
text. The working programs are the sibling `evaluate.py.ans` and
`evaluate.go.ans`.

The flag itself is a provided helper, or the OpenFlagr UI in the learner guide.
Initialization does not create it.

```sh
uv run --directory app python -m feature_gate.create_flag
go run -C app-go ./cmd/createflag
```

```sh
./scripts/apply-solution.sh 1
```

That copies both answer files over the learner files in `app/` and `app-go/`.
It does not create the flag. A complete flag is left unchanged by the helper.
A half-built flag exits 1 and tells the learner to run `./scripts/reset.sh`.
Then:

```sh
./scripts/verify/checkpoint-1.sh
```

`CHECKPOINT 1 CORE PASS` requires the filled evaluate/route and Alice on
`health_center`. While a function is still blank, `expected` is
`filled evaluate and route` and `hint` is the TODO line.

Follow the [learner guide](../../docs/learner-guide.md) for the field list,
Save actions, JSON constraint quotes, and segment order.
