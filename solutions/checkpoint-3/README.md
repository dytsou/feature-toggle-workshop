# Checkpoint 3 solution

Keep the general segment at 100%. Target Alice and Bob with
`health_center`; leave Carol and general users on `control`. Add segment
`Beta` (rollout 100, constraint `team == "beta"`, 100% `health_center`), move
it above general with the arrows, and press **Reorder**: SRE → Beta → general.

Follow the [learner guide](../../docs/learner-guide.md) for the exact Checkpoint 3 UI steps and checkpoint.

```sh
./scripts/verify/checkpoint-3.sh
```
