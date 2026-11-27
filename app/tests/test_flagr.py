import json

import httpx
import pytest

import feature_gate.fallback as fallback_mod
from feature_gate.decision import Decision, EvalContext, FallbackError
from feature_gate.flagr import Evaluator
from feature_gate.users import Identity

ALICE = Identity(id="alice", team="sre", beta=True)


def evaluator_for(body: str, status: int) -> Evaluator:
    def handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(status, content=body.encode())

    return Evaluator("http://flagr", client=httpx.Client(transport=httpx.MockTransport(handler)))


def test_evaluator_classification(gate_answers: None) -> None:
    tests = [
        ("allow", 200, '{"variant":"health_center"}', Decision(variant="health_center")),
        (
            "allow variant key",
            200,
            '{"variantKey":"health_center"}',
            Decision(variant="health_center"),
        ),
        ("control", 200, '{"variant":"control"}', Decision(variant="control")),
        ("blank", 200, '{"variant":""}', Decision(variant="control", reason="empty_variant")),
        (
            "blank variant key",
            200,
            '{"variantKey":""}',
            Decision(variant="control", reason="empty_variant"),
        ),
        (
            "unknown",
            200,
            '{"variant":"future"}',
            Decision(variant="control", reason="unknown_variant"),
        ),
        ("server error", 500, "oops", None),
        ("invalid json", 200, "{", None),
    ]
    for name, status, body, want in tests:
        got_error: FallbackError | None = None
        try:
            got = evaluator_for(body, status).evaluate(ALICE)
        except FallbackError as exc:
            got_error = exc
            got = fallback_mod.fallback_decision(exc)
        if name in {"server error", "invalid json"}:
            assert got_error is not None
            assert got.fallback is True
            assert got.variant == "control"
            continue
        assert got_error is None
        assert got == want


def test_evaluator_request_uses_stable_entity_context(gate_answers: None) -> None:
    captured: dict[str, object] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured.update(json.loads(request.content))
        captured["contentType"] = request.headers["content-type"]
        return httpx.Response(200, content=b'{"variantKey":"control"}')

    evaluator = Evaluator(
        "http://flagr/", client=httpx.Client(transport=httpx.MockTransport(handler))
    )
    decision = evaluator.evaluate(ALICE)
    assert decision == Decision(variant="control")
    assert captured["flagKey"] == "service_health_center"
    assert captured["entityID"] == "alice"
    assert captured["entityType"] == "user"
    context = captured["entityContext"]
    assert isinstance(context, dict)
    assert context["team"] == "sre"
    assert context["beta"] is True
    assert captured["contentType"] == "application/json"


def test_evaluator_cancellation(gate_answers: None) -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        raise RuntimeError("connection reset")

    evaluator = Evaluator(
        "http://flagr", client=httpx.Client(transport=httpx.MockTransport(handler))
    )
    ctx = EvalContext()
    ctx.cancel()
    with pytest.raises(FallbackError, match="canceled"):
        evaluator.evaluate(Identity(id="general", team="general"), ctx)


def test_evaluator_http_error_reason(gate_answers: None) -> None:
    with pytest.raises(FallbackError, match="^http_500$"):
        evaluator_for("oops", 500).evaluate(ALICE)


def test_redirect_is_not_followed(gate_answers: None) -> None:
    def handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(302, headers={"location": "http://flagr/secret"})

    evaluator = Evaluator(
        "http://flagr", client=httpx.Client(transport=httpx.MockTransport(handler))
    )
    with pytest.raises(FallbackError, match="^http_302$"):
        evaluator.evaluate(ALICE)
