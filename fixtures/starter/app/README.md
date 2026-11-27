# FastAPI Feature Gate

這是 workshop Gate 的預設實作，行為與 `app-go/` 的 Go Gate 相同：`/health`、`/authorize`、ForwardAuth 標頭、`workshop_identity` cookie、Early Access 403，以及把空的 `variantKey` 當成 `control`（reason `empty_variant`）。

Compose 服務名稱仍是 `gate`，連接埠仍是 `8080`。預設啟動：

```sh
make up
./scripts/start.sh
./scripts/init.sh
```

Go 版改為 `make up go` 或 `./scripts/start.sh go`。

Checkpoint 1 的填空是 `feature_gate/evaluate.py` 的 `evaluate_flag` 與 `route_variant`，解答是旁邊的 `evaluate.py.ans`。Checkpoint 2 的填空是 `feature_gate/fallback.py` 的 `fallback_decision`，解答是 `fallback.py.ans`。`feature_gate/create_flag.py` 是現成的建立 flag 程式。在倉庫根目錄執行 `uv run --directory app python -m feature_gate.create_flag`。

## 主機上的 lint 與測試

需要 [uv](https://docs.astral.sh/uv/)。Python 版本釘在 3.13（`.python-version` 與 `requires-python`）。

```sh
uv sync
uv run ruff check
uv run ruff format --check
uv run pytest
```

從倉庫根目錄也可以用 `make lint-py`。映像在 build 時執行 `uv sync --frozen`，容器啟動不會再下載套件。
