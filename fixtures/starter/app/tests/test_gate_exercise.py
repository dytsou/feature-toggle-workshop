from fastapi.testclient import TestClient
from gate_answers import load_module, workshop_root

from feature_gate.decision import FallbackError
from feature_gate.server import create_app
from feature_gate.todo import CheckpointTodo

_ROOT = workshop_root()
_STARTER = _ROOT / "fixtures" / "starter" / "app" / "feature_gate"
_EVALUATE_TODO = (
    "checkpoint 1: TODO: set entityContext and flagKey in evaluate_flag "
    "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
)
_ROUTE_TODO = (
    "checkpoint 1: TODO: return 204 for health_center in route_variant "
    "(app/feature_gate/evaluate.py). Answer is evaluate.py.ans."
)
_FALLBACK_TODO = (
    "checkpoint 2: TODO: use FallbackError.reason in fallback_decision "
    "(app/feature_gate/fallback.py). Answer is fallback.py.ans."
)
_FALLBACK_VARIANT_TODO = (
    "checkpoint 2: TODO: return variant control in fallback_decision "
    "(app/feature_gate/fallback.py). Answer is fallback.py.ans."
)


class _Scripted:
    def __init__(self, result: object) -> None:
        self._result = result

    def evaluate(self, _identity: object, _ctx: object = None) -> object:
        if isinstance(self._result, Exception):
            raise self._result
        return self._result


def test_starter_evaluate_and_route_name_the_todo() -> None:
    module = load_module(_STARTER / "evaluate.py", "starter_evaluate_blank")
    source = (_STARTER / "evaluate.py").read_text()
    for marker in (
        "TODO(checkpoint 1-1):",
        "TODO(checkpoint 1-2):",
        "TODO(checkpoint 1-3):",
        "TODO(checkpoint 1-4):",
        "TODO(checkpoint 1-5):",
        "/api/v1/evaluation",
        "unknown_variant",
        "return 403",
    ):
        assert marker in source
    assert "The caller attaches the Early Access page" not in source
    assert "health_center allows the dashboard" not in source
    try:
        module.evaluate_flag(None, "http://flagr", None, None)
    except CheckpointTodo as exc:
        assert str(exc) == _EVALUATE_TODO
    else:
        raise AssertionError("starter evaluate_flag did not raise CheckpointTodo")
    try:
        module.route_variant("health_center")
    except CheckpointTodo as exc:
        assert str(exc) == _ROUTE_TODO
    else:
        raise AssertionError("starter route_variant did not raise CheckpointTodo")
    assert module.route_variant("control") == 403


def test_starter_fallback_names_the_todo() -> None:
    module = load_module(_STARTER / "fallback.py", "starter_fallback_blank")
    source = (_STARTER / "fallback.py").read_text()
    for marker in (
        "TODO(checkpoint 2-1):",
        "TODO(checkpoint 2-2):",
        "TODO(checkpoint 2-3):",
        "X-Feature-Fallback: true",
    ):
        assert marker in source
    assert "Hint:" not in source
    try:
        module.fallback_decision(FallbackError("transport"))
    except CheckpointTodo as exc:
        assert str(exc) == _FALLBACK_TODO
    else:
        raise AssertionError("starter fallback_decision did not raise CheckpointTodo")
    try:
        module.fallback_decision(RuntimeError("boom"))
    except CheckpointTodo as exc:
        assert str(exc) == _FALLBACK_VARIANT_TODO
    else:
        raise AssertionError("starter fallback_decision did not raise CheckpointTodo")


def test_answer_route_and_fallback() -> None:
    evaluate = load_module(
        _ROOT / "app" / "feature_gate" / "evaluate.py.ans", "gate_evaluate_answer_direct"
    )
    fallback = load_module(
        _ROOT / "app" / "feature_gate" / "fallback.py.ans", "gate_fallback_answer_direct"
    )
    assert evaluate.route_variant("health_center") == 204
    assert evaluate.route_variant("control") == 403
    decision = fallback.fallback_decision(FallbackError("transport"))
    assert decision.variant == "control"
    assert decision.fallback is True
    assert decision.reason == "transport"
    unknown = fallback.fallback_decision(RuntimeError("boom"))
    assert unknown.reason == "unknown"
    assert unknown.fallback is True


def test_unfilled_checkpoint_response_names_the_todo(capfd) -> None:
    client = TestClient(create_app(_Scripted(CheckpointTodo(_EVALUATE_TODO)), b"page"))
    response = client.get("/authorize", headers={"X-Forwarded-Uri": "/?as=alice"})
    assert response.status_code == 403
    assert response.headers["content-type"].startswith("text/plain")
    assert response.text == _EVALUATE_TODO + "\n"
    assert "x-feature-fallback" not in response.headers
    assert "x-feature-variant" not in response.headers
    assert _EVALUATE_TODO in capfd.readouterr().err
    health = client.get("/health")
    assert health.status_code == 204


def test_unfilled_fallback_response_names_the_todo(monkeypatch, capfd) -> None:
    def blank(_exc: BaseException):
        raise CheckpointTodo(_FALLBACK_TODO)

    monkeypatch.setattr("feature_gate.server.fallback_decision", blank)
    page = b"<html>Early Access</html>"
    client = TestClient(create_app(_Scripted(FallbackError("transport")), page))
    response = client.get("/authorize", headers={"X-Forwarded-Uri": "/?as=alice"})
    assert response.status_code == 403
    assert response.text == _FALLBACK_TODO + "\n"
    assert "x-feature-fallback" not in response.headers
    assert "Early Access" not in response.text
    assert _FALLBACK_TODO in capfd.readouterr().err
