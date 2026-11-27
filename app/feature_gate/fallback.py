from feature_gate.decision import Decision, FallbackError
from feature_gate.todo import CheckpointTodo

# Checkpoint 2. Replace each TODO blank. An unfilled blank raises CheckpointTodo.
# The answer is fallback.py.ans. /health does not call this function.


def fallback_decision(exc: BaseException) -> Decision:
    reason = "unknown"
    if isinstance(exc, FallbackError):
        # TODO(checkpoint 2-1): assign reason from exc.reason.
        raise CheckpointTodo(
            "checkpoint 2: TODO: use FallbackError.reason in fallback_decision "
            "(app/feature_gate/fallback.py). Answer is fallback.py.ans."
        )
    # TODO(checkpoint 2-2): set variant to control.
    variant = ""
    if variant == "":
        raise CheckpointTodo(
            "checkpoint 2: TODO: return variant control in fallback_decision "
            "(app/feature_gate/fallback.py). Answer is fallback.py.ans."
        )
    # TODO(checkpoint 2-3): set fallback so the caller sends X-Feature-Fallback: true.
    fallback = False
    if not fallback:
        raise CheckpointTodo(
            "checkpoint 2: TODO: mark fallback in fallback_decision "
            "(app/feature_gate/fallback.py). Answer is fallback.py.ans."
        )
    return Decision(variant=variant, fallback=fallback, reason=reason)
