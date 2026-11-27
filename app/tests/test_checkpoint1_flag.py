import importlib.util
import json
import sys
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from importlib.machinery import SourceFileLoader
from pathlib import Path

import feature_gate.flagr
import feature_gate.main
import feature_gate.server


def _load(path: Path, name: str):
    loader = SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    assert spec is not None
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def _workshop_root() -> Path:
    for parent in Path(__file__).resolve().parents:
        starter = parent / "fixtures" / "starter" / "app" / "feature_gate" / "create_flag.py"
        if starter.is_file() and (parent / "compose.yaml").is_file():
            return parent
    raise RuntimeError("workshop root not found")


_ROOT = _workshop_root()
# The flag helper is filled. Behavior checks load this file, not a learner blank.
_PROGRAM = _load(_ROOT / "app" / "feature_gate" / "create_flag.py", "checkpoint1_flag_program")


def test_gate_request_path_does_not_import_create_flag() -> None:
    assert feature_gate.flagr.__name__ == "feature_gate.flagr"
    assert feature_gate.main.__name__ == "feature_gate.main"
    assert feature_gate.server.__name__ == "feature_gate.server"
    assert "feature_gate.create_flag" not in sys.modules


def test_create_flag_creates_the_checkpoint1_flag() -> None:
    calls: list[tuple[str, str, object]] = []
    counter = {"id": 0}

    def fake(method: str, url: str, body: object) -> object:
        calls.append((method, url, body))
        if method == "GET":
            return []
        counter["id"] += 1
        return {"id": counter["id"]}

    original = _PROGRAM.request_json
    _PROGRAM.request_json = fake
    try:
        assert _PROGRAM.main(["-url", "http://flagr.localhost:8080"]) == 0
    finally:
        _PROGRAM.request_json = original

    base = "http://flagr.localhost:8080"
    assert calls == [
        ("GET", f"{base}/api/v1/flags?key=service_health_center", None),
        (
            "POST",
            f"{base}/api/v1/flags",
            {"description": "Service health center", "key": "service_health_center"},
        ),
        ("POST", f"{base}/api/v1/flags/1/variants", {"key": "control"}),
        ("POST", f"{base}/api/v1/flags/1/variants", {"key": "health_center"}),
        (
            "POST",
            f"{base}/api/v1/flags/1/segments",
            {"description": "SRE", "rolloutPercent": 100},
        ),
        (
            "POST",
            f"{base}/api/v1/flags/1/segments/4/constraints",
            {"property": "team", "operator": "EQ", "value": '"sre"'},
        ),
        (
            "PUT",
            f"{base}/api/v1/flags/1/segments/4/distributions",
            {"distributions": [{"percent": 100, "variantID": 3, "variantKey": "health_center"}]},
        ),
        (
            "POST",
            f"{base}/api/v1/flags/1/segments",
            {"description": "general", "rolloutPercent": 100},
        ),
        (
            "PUT",
            f"{base}/api/v1/flags/1/segments/7/distributions",
            {"distributions": [{"percent": 100, "variantID": 2, "variantKey": "control"}]},
        ),
        ("PUT", f"{base}/api/v1/flags/1/enabled", {"enabled": True}),
    ]


def test_create_flag_leaves_an_existing_flag_unchanged() -> None:
    calls: list[tuple[str, str, object]] = []

    def fake(method: str, url: str, body: object) -> object:
        calls.append((method, url, body))
        if url.endswith("/api/v1/flags/9"):
            return _complete_flag()
        return [{"id": 9, "key": "service_health_center"}]

    original = _PROGRAM.request_json
    _PROGRAM.request_json = fake
    try:
        assert _PROGRAM.main(["-url", "http://flagr.localhost:8080"]) == 0
    finally:
        _PROGRAM.request_json = original
    assert [call[0] for call in calls] == ["GET", "GET"]
    assert calls[1][1].endswith("/api/v1/flags/9")


def test_partial_existing_flag_is_rejected(capsys) -> None:
    seen: list[str] = []
    with _flagr_server(seen, detail=_partial_flag()) as base:
        assert _PROGRAM.main(["-url", base]) == 1
    error = capsys.readouterr().err
    assert (
        "checkpoint 1: service_health_center already exists (id=9) "
        "but it is only half-built: missing variant health_center, segment SRE, "
        "segment general, enabled true."
    ) in error
    assert (
        "Deleting it does not free the key: OpenFlagr keeps the deleted key "
        'and a new create fails with "flag key already exists".'
    ) in error
    assert (
        "Run ./scripts/reset.sh to clear the flags and keep your source edits, "
        "then run this command again."
    ) in error
    assert seen == [
        "GET /api/v1/flags?key=service_health_center",
        "GET /api/v1/flags/9",
    ]


def test_complete_existing_flag_is_left_unchanged(capsys) -> None:
    seen: list[str] = []
    with _flagr_server(seen, detail=_complete_flag()) as base:
        assert _PROGRAM.main(["-url", base]) == 0
    assert "leaving it unchanged" in capsys.readouterr().out
    assert seen == [
        "GET /api/v1/flags?key=service_health_center",
        "GET /api/v1/flags/9",
    ]


class _Server:
    def __init__(self, base: str, server: HTTPServer, thread: threading.Thread) -> None:
        self.base = base
        self._server = server
        self._thread = thread

    def __enter__(self) -> str:
        return self.base

    def __exit__(self, *_args: object) -> None:
        self._server.shutdown()
        self._thread.join(timeout=2)


def _flagr_server(seen: list[str], detail: dict[str, object]) -> _Server:
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            seen.append(f"GET {self.path}")
            if self.path.startswith("/api/v1/flags?"):
                body = [{"id": 9, "key": "service_health_center"}]
            else:
                body = detail
            raw = json.dumps(body).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_POST(self) -> None:
            seen.append(f"POST {self.path}")
            self.send_error(500)

        def do_PUT(self) -> None:
            seen.append(f"PUT {self.path}")
            self.send_error(500)

        def log_message(self, *_args: object) -> None:
            return

    server = HTTPServer(("127.0.0.1", 0), Handler)
    thread = threading.Thread(target=server.serve_forever)
    thread.start()
    host, port = server.server_address
    return _Server(f"http://{host}:{port}", server, thread)


def _partial_flag() -> dict[str, object]:
    return {
        "id": 9,
        "key": "service_health_center",
        "enabled": False,
        "variants": [{"id": 2, "key": "control"}],
        "segments": [],
    }


def _complete_flag() -> dict[str, object]:
    return {
        "id": 9,
        "key": "service_health_center",
        "enabled": True,
        "variants": [
            {"id": 2, "key": "control"},
            {"id": 3, "key": "health_center"},
        ],
        "segments": [
            {
                "description": "SRE",
                "rolloutPercent": 100,
                "constraints": [{"property": "team", "operator": "EQ", "value": '"sre"'}],
                "distributions": [{"percent": 100, "variantKey": "health_center", "variantID": 3}],
            },
            {
                "description": "general",
                "rolloutPercent": 100,
                "constraints": [],
                "distributions": [{"percent": 100, "variantKey": "control", "variantID": 2}],
            },
        ],
    }
