import sys
from datetime import datetime
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

from fastapi import FastAPI, Request
from fastapi.responses import Response

from feature_gate.decision import Decision
from feature_gate.evaluate import route_variant
from feature_gate.fallback import fallback_decision
from feature_gate.flagr import EvalContext, Evaluator
from feature_gate.problem import problem_body
from feature_gate.todo import CheckpointTodo
from feature_gate.users import Identity, resolve_identity

_METHODS = ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "TRACE"]
_ALLOWED = "GET, HEAD"
_PAGE_PATH = Path(__file__).resolve().parent / "static" / "early-access.html"


def load_early_access_page() -> bytes:
    return _PAGE_PATH.read_bytes()


def identity_from_request(request: Request) -> Identity:
    raw = request.headers.get("x-forwarded-uri") or request.headers.get("x-original-uri") or ""
    if raw == "":
        raw = request.url.path
        if request.url.query:
            raw = f"{raw}?{request.url.query}"
    try:
        parsed = urlsplit(raw)
    except ValueError:
        return resolve_identity(None)
    query = parse_qs(parsed.query, keep_blank_values=True)
    if "as" in query:
        return resolve_identity(query["as"])
    cookie = request.cookies.get("workshop_identity")
    if cookie is not None:
        return resolve_identity([cookie])
    return resolve_identity(None)


def create_app(evaluator: Evaluator, page: bytes | None = None) -> FastAPI:
    early_access = load_early_access_page() if page is None else page
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None, redirect_slashes=False)

    @app.api_route("/health", methods=_METHODS)
    def health(request: Request) -> Response:
        if request.method not in {"GET", "HEAD"}:
            return _method_not_allowed(request.method)
        return Response(status_code=204)

    @app.api_route("/authorize", methods=_METHODS)
    def authorize(request: Request) -> Response:
        if request.method not in {"GET", "HEAD"}:
            return _method_not_allowed(request.method)
        identity = identity_from_request(request)
        try:
            decision = evaluator.evaluate(identity, EvalContext())
        except CheckpointTodo as exc:
            return _checkpoint_todo(exc)
        except Exception as exc:
            try:
                decision = fallback_decision(exc)
            except CheckpointTodo as exc:
                return _checkpoint_todo(exc)
            _log_fallback(decision)
        try:
            status = route_variant(decision.variant)
        except CheckpointTodo as exc:
            return _checkpoint_todo(exc)
        if status == 204:
            response = Response(status_code=204)
        else:
            body = b"" if request.method == "HEAD" else early_access
            response = Response(
                content=body,
                status_code=status,
                headers={"content-type": "text/html; charset=utf-8"},
            )
        _apply_decision(response, identity, decision)
        return response

    @app.api_route("/", methods=_METHODS)
    def root() -> Response:
        return _not_found()

    @app.api_route("/{full_path:path}", methods=_METHODS)
    def missing(full_path: str) -> Response:
        del full_path
        return _not_found()

    return app


def _apply_decision(response: Response, identity: Identity, decision: Decision) -> None:
    response.headers["x-feature-variant"] = decision.variant
    response.headers["x-feature-fallback"] = "true" if decision.fallback else "false"
    response.set_cookie(
        key="workshop_identity",
        value=identity.id,
        path="/",
        httponly=True,
        samesite="lax",
    )


def _method_not_allowed(method: str) -> Response:
    body, headers = _problem(405, "Method Not Allowed", f"method {method} is not supported")
    headers["allow"] = _ALLOWED
    return Response(content=body, status_code=405, headers=headers)


def _not_found() -> Response:
    body, headers = _problem(404, "Not Found", "the requested route does not exist")
    return Response(content=body, status_code=404, headers=headers)


def _problem(status: int, title: str, detail: str) -> tuple[bytes, dict[str, str]]:
    return problem_body(status, title, detail), {"content-type": "application/problem+json"}


def _checkpoint_todo(exc: CheckpointTodo) -> Response:
    _log_line(str(exc))
    return Response(
        content=f"{exc}\n".encode(),
        status_code=403,
        headers={"content-type": "text/plain; charset=utf-8"},
    )


def _log_line(message: str) -> None:
    stamp = datetime.now().strftime("%Y/%m/%d %H:%M:%S")
    print(f"{stamp} {message}", file=sys.stderr, flush=True)


def _log_fallback(decision: Decision) -> None:
    # Local time, `YYYY/MM/DD hh:mm:ss`, matching Go's standard logger (LstdFlags).
    _log_line(f"fallback reason={decision.reason} variant={decision.variant}")
