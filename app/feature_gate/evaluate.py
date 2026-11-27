import json

import httpx

from feature_gate.decision import Decision, EvalContext, FallbackError, variant_field
from feature_gate.todo import CheckpointTodo
from feature_gate.users import Identity

# Checkpoint 1. Replace each TODO blank. An unfilled blank raises CheckpointTodo.
# The answer is evaluate.py.ans. /health does not call these functions.

_MAX_BODY = 1 << 20


def evaluate_flag(
    client: httpx.Client,
    base_url: str,
    identity: Identity,
    ctx: EvalContext | None = None,
) -> Decision:
    # TODO(checkpoint 1-1): set entity_context from team and beta, and flag_key
    # to service_health_center.
    entity_context: dict[str, object] | None = None
    flag_key = ""
    if entity_context is None or flag_key == "":
        raise CheckpointTodo(
            "checkpoint 1: TODO: set entityContext and flagKey in evaluate_flag "
            "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
        )

    try:
        payload = json.dumps(
            {
                "entityID": identity.id,
                "entityType": "user",
                "entityContext": entity_context,
                "flagKey": flag_key,
            },
            separators=(",", ":"),
        ).encode()
    except (TypeError, ValueError) as exc:
        raise FallbackError("encode_request") from exc

    url = base_url.rstrip("/") + "/api/v1/evaluation"
    if not url.startswith(("http://", "https://")):
        raise FallbackError("build_request")

    try:
        request = client.build_request(
            "POST",
            url,
            content=payload,
            headers={"Content-Type": "application/json"},
        )
    except Exception as exc:
        raise FallbackError("build_request") from exc

    def send_request(request: httpx.Request) -> httpx.Response:
        # TODO(checkpoint 1-2): send request.
        raise CheckpointTodo(
            "checkpoint 1: TODO: POST /api/v1/evaluation in evaluate_flag "
            "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
        )

    try:
        response = send_request(request)
    except CheckpointTodo:
        raise
    except Exception as exc:
        if ctx is not None and ctx.err():
            raise FallbackError("canceled") from exc
        raise FallbackError("transport") from exc

    if response.status_code < 200 or response.status_code >= 300:
        raise FallbackError(f"http_{response.status_code}")

    try:
        body = response.read()
    except Exception as exc:
        raise FallbackError("read_body") from exc
    if len(body) > _MAX_BODY:
        body = body[:_MAX_BODY]

    try:
        parsed = json.loads(body)
    except json.JSONDecodeError as exc:
        raise FallbackError("invalid_json") from exc
    if not isinstance(parsed, dict):
        raise FallbackError("invalid_json")

    variant = variant_field(parsed, "variantKey") or variant_field(parsed, "variant")
    if variant in {"health_center", "control"}:
        # TODO(checkpoint 1-3): return this variant unchanged.
        raise CheckpointTodo(
            "checkpoint 1: TODO: map health_center and control in evaluate_flag "
            "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
        )
    if variant == "":
        # TODO(checkpoint 1-4): return control with reason empty_variant.
        raise CheckpointTodo(
            "checkpoint 1: TODO: map an empty variant to control in evaluate_flag "
            "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
        )
    return Decision(variant="control", fallback=False, reason="unknown_variant")


def route_variant(variant: str) -> int:
    # TODO(checkpoint 1-5): return 204 when variant is health_center.
    if variant == "health_center":
        raise CheckpointTodo(
            "checkpoint 1: TODO: return 204 for health_center in route_variant "
            "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
        )
    return 403
