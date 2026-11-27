import sys

import uvicorn

from feature_gate.config import ConfigError, load_config
from feature_gate.flagr import Evaluator
from feature_gate.server import create_app


def main(argv: list[str] | None = None) -> None:
    args = sys.argv[1:] if argv is None else argv
    try:
        config = load_config(args)
    except ConfigError as exc:
        print(f"configuration error: {exc}", file=sys.stderr, flush=True)
        raise SystemExit(1) from exc

    evaluator = Evaluator(config.flagr_url, timeout=config.evaluation_timeout.total_seconds())
    app = create_app(evaluator)
    print(f"listening on {_join_host_port(config.host, config.port)}", file=sys.stderr, flush=True)
    keep_alive = max(1, int(config.request_timeout.total_seconds()))
    uvicorn.run(
        app,
        host=config.host,
        port=int(config.port),
        access_log=False,
        log_level="warning",
        timeout_keep_alive=keep_alive,
        timeout_graceful_shutdown=int(config.shutdown_timeout.total_seconds()),
        server_header=False,
    )


def _join_host_port(host: str, port: str) -> str:
    if ":" in host:
        return f"[{host}]:{port}"
    return f"{host}:{port}"


if __name__ == "__main__":
    main()
