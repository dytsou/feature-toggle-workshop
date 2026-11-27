from pathlib import Path

from fastapi.testclient import TestClient
from starlette.requests import Request

from feature_gate.decision import Decision, FallbackError
from feature_gate.server import create_app, identity_from_request
from feature_gate.users import Identity, resolve_identity


class Scripted:
    def __init__(self, result: Decision | Exception) -> None:
        self._result = result

    def evaluate(self, _identity: Identity, _ctx: object = None) -> Decision:
        if isinstance(self._result, Exception):
            raise self._result
        return self._result


def _request(headers: dict[str, str] | None = None, *, query: bytes = b"") -> Request:
    raw = [(key.lower().encode(), value.encode()) for key, value in (headers or {}).items()]
    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": "GET",
        "scheme": "http",
        "path": "/authorize",
        "raw_path": b"/authorize",
        "query_string": query,
        "headers": raw,
        "client": ("127.0.0.1", 1234),
        "server": ("gate.local", 80),
    }
    return Request(scope)


def test_resolve_identity() -> None:
    assert resolve_identity(["alice"]) == Identity(id="alice", team="sre", beta=True)
    assert resolve_identity(["bob"]) == Identity(id="bob", team="beta", beta=True)
    assert resolve_identity(["carol"]) == Identity(id="carol", team="general")
    assert resolve_identity(["user_001"]) == Identity(id="user_001", team="general")
    assert resolve_identity(["admin"]) == Identity(id="general", team="general")
    assert resolve_identity(["alice", "bob"]) == Identity(id="general", team="general")
    assert resolve_identity(None) == Identity(id="general", team="general")


def test_authorize_uses_one_early_access_page_for_denials(gate_answers: None) -> None:
    page = b"<html>Early Access</html>"
    client = TestClient(create_app(Scripted(Decision(variant="control")), page))
    response = client.get("/authorize", headers={"X-Forwarded-Uri": "/?as=alice"})
    assert response.status_code == 403
    assert response.content == page
    assert response.headers["content-type"] == "text/html; charset=utf-8"
    assert response.headers["x-feature-variant"] == "control"
    assert response.headers["x-feature-fallback"] == "false"
    assert response.cookies["workshop_identity"] == "alice"


def test_authorize_safe_fallback_has_same_status_and_diagnostics(
    gate_answers: None, capfd: object
) -> None:
    page = b"<html>Early Access</html>"
    client = TestClient(create_app(Scripted(FallbackError("transport")), page))
    response = client.get("/authorize", headers={"X-Forwarded-Uri": "/?as=alice"})
    assert response.status_code == 403
    assert response.headers["x-feature-fallback"] == "true"
    assert response.headers["x-feature-variant"] == "control"
    assert b"Early Access" in response.content
    captured = capfd.readouterr()
    assert "fallback reason=transport variant=control" in captured.err


def test_identity_ignores_spoofed_headers_and_repeated_as() -> None:
    request = _request(
        {
            "X-Forwarded-Uri": "/?as=alice&as=bob",
            "X-Feature-Variant": "health_center",
        }
    )
    got = identity_from_request(request)
    assert got == Identity(id="general", team="general", beta=False)


def test_identity_follows_browser_cookie_and_explicit_query_wins() -> None:
    cases = [
        ("/assets/dashboard.js", "alice", "alice"),
        ("/socket.io/?transport=websocket", "bob", "bob"),
        ("/?as=carol", "alice", "carol"),
        ("/?as=alice&as=bob", "alice", "general"),
        ("/?as=invalid", "alice", "general"),
        ("/dashboard", "invalid", "general"),
    ]
    for uri, cookie, want in cases:
        request = _request(
            {
                "X-Forwarded-Uri": uri,
                "Cookie": f"workshop_identity={cookie}",
            }
        )
        assert identity_from_request(request).id == want


def test_authorize_carries_demo_identity_on_allow_and_denial(gate_answers: None) -> None:
    page = b"<html>Early Access</html>"
    for variant in ("control", "health_center"):
        client = TestClient(create_app(Scripted(Decision(variant=variant)), page))
        response = client.get("/authorize", headers={"X-Forwarded-Uri": "/?as=alice"})
        assert "workshop_identity=alice" in response.headers["set-cookie"]
        assert "Path=/" in response.headers["set-cookie"]
        assert "HttpOnly" in response.headers["set-cookie"]
        if variant == "health_center":
            assert response.status_code == 204
            assert response.content == b""
        else:
            assert response.status_code == 403


def test_http_handler_composes_health_and_problem_routes() -> None:
    client = TestClient(create_app(Scripted(Decision(variant="control")), b"Early Access"))
    health = client.get("/health")
    assert health.status_code == 204
    assert health.content == b""
    missing = client.get("/missing")
    assert missing.status_code == 404
    assert missing.headers["content-type"] == "application/problem+json"
    assert missing.json()["title"] == "Not Found"
    assert missing.json()["detail"] == "the requested route does not exist"
    assert missing.content.endswith(b"\n")


def test_http_handler_rejects_unsupported_authorize_method() -> None:
    client = TestClient(create_app(Scripted(Decision(variant="health_center")), b"page"))
    response = client.post("/authorize", content=b"ignored")
    assert response.status_code == 405
    assert response.headers["allow"] == "GET, HEAD"
    assert response.headers["content-type"] == "application/problem+json"
    assert "method POST is not supported" in response.json()["detail"]


def test_default_page_matches_the_go_asset_and_query_identity(gate_answers: None) -> None:
    page_path = Path(__file__).resolve().parents[2] / "app-go" / "static" / "early-access.html"
    page = page_path.read_bytes()
    client = TestClient(create_app(Scripted(Decision(variant="control"))))
    response = client.get("/authorize", params={"as": "bob"})
    assert response.status_code == 403
    assert response.content == page
    assert b"Early Access" in response.content
    assert response.cookies["workshop_identity"] == "bob"


def test_health_rejects_unsupported_method_and_ignores_flag() -> None:
    client = TestClient(create_app(Scripted(FallbackError("transport")), b"page"))
    denied = client.post("/health")
    assert denied.status_code == 405
    assert denied.headers["allow"] == "GET, HEAD"
    allowed = client.head("/health")
    assert allowed.status_code == 204


def test_head_authorize_keeps_headers_without_a_body(gate_answers: None) -> None:
    page = b"<html>Early Access</html>"
    client = TestClient(create_app(Scripted(Decision(variant="control")), page))
    response = client.head("/authorize", headers={"X-Forwarded-Uri": "/?as=carol"})
    assert response.status_code == 403
    assert response.content == b""
    assert response.headers["x-feature-variant"] == "control"
    assert response.headers["content-type"] == "text/html; charset=utf-8"
