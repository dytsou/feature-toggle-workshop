# Checkpoint 2 solution

Learners fill the short `TODO(checkpoint 2-x)` blanks in `fallback_decision`
in `app/feature_gate/fallback.py`, or `fallbackDecision` in
`app-go/fallback.go`. The filled function returns
`control` with fallback true. A transport failure uses reason `transport`.
The Gate then logs `fallback reason=transport variant=control`, responds 403
Early Access, and sets `X-Feature-Fallback: true`. The working programs are
`fallback.py.ans` and `fallback.go.ans`. `./scripts/apply-solution.sh 2` copies
them over the learner files.

Leave the Checkpoint 1 flag enabled, then stop only OpenFlagr. While the
function is still blank, `expected` is `filled fallback` and `hint` is the
TODO line. The browser remains on the shared Early Access page once it is
filled, and the verifier reports the normalized cause.

Follow the [learner guide](../../docs/learner-guide.md) for the exact Checkpoint 2 UI steps and checkpoint.

```sh
./scripts/verify/checkpoint-2.sh
```
