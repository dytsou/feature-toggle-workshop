# Checkpoint 5 solution

With the flag still Live, set the general segment distribution to 100% `control`
and 0% `health_center`. Leave rollout at 100%. Leave the SRE and Beta segments
untouched, so Alice and Bob still receive `health_center`.

```sh
./scripts/verify/checkpoint-5.sh
```

Expected while that Live configuration is in place:

```text
CHECKPOINT 5A PASS
```

The failure hint is English. If general is still 50/50, `actual` is
`control 50%, health_center 50%` and `hint` is:

```text
Set the general segment distribution to 100% control and 0% health_center. Leave rollout at 100 and press Save. Keep the flag Live. Do not switch it to Off yet.
```

Stop Uptime Kuma (`docker compose stop kuma`). Alice and Bob still receive
`health_center`, so their pages become the error page. Decide, then switch the
flag from Live to Off. Leave Kuma stopped and run the same command again.
It checks that `alice`, `bob`, `carol`, and `user_001` evaluate to `control`
and that each route returns HTTP 403 (Early Access, not the error page):

```text
CHECKPOINT 5B PASS
Next: run docker compose start kuma, then run ./scripts/doctor.sh until it prints doctor: checkpoint0 ready. Keep the flag Off, then run ./scripts/verify/checkpoint-5.sh. Expect CHECKPOINT 5 CORE PASS.
```

`CHECKPOINT 5B PASS` records phase `5B` and does not record a core pass.
Failure hints are English. If the flag is still Live, `actual` is
`flag still Live` and `hint` says to switch it from Live to Off, leave Kuma
stopped, and run the verifier again. If someone still receives
`health_center`, `actual` looks like `alice=health_center`. If the route is
still an error page, `actual` looks like `HTTP 502` and `expected` is
`Early Access (HTTP 403)`.

Start Kuma, run `./scripts/doctor.sh` until it prints `doctor: checkpoint0 ready`,
and keep the flag Off. The same command now requires Kuma to be healthy, checks
that `enabled` is false, and repeats the control and HTTP 403 checks:

```text
CHECKPOINT 5 CORE PASS
```

Running the verifier during mitigation prints `CHECKPOINT 5B PASS` rather than
the core line, because core requires the same Kuma healthcheck as
`scripts/doctor.sh`. `CHECKPOINT 5A PASS` does not record a core pass.
Bonus 5.1 turns the flag Live again and checks that only the general segment
is `control`, while SRE and Beta keep `health_center`.

```sh
./scripts/verify/checkpoint-5.sh --bonus 5.1   # optional, after switching back to Live
```

Follow the [learner guide](../../docs/learner-guide.md) for the exact Checkpoint 5 UI steps.
