import importlib.util
from importlib.machinery import SourceFileLoader
from pathlib import Path


def workshop_root() -> Path:
    for parent in Path(__file__).resolve().parents:
        if (parent / "compose.yaml").is_file() and (parent / "fixtures" / "starter").is_dir():
            return parent
    raise RuntimeError("workshop root not found")


def load_module(path: Path, name: str):
    loader = SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    assert spec is not None
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def install_gate_answers(monkeypatch) -> None:
    root = workshop_root()
    evaluate = load_module(
        root / "app" / "feature_gate" / "evaluate.py.ans", "gate_evaluate_answer"
    )
    fallback = load_module(
        root / "app" / "feature_gate" / "fallback.py.ans", "gate_fallback_answer"
    )
    monkeypatch.setattr("feature_gate.evaluate.evaluate_flag", evaluate.evaluate_flag)
    monkeypatch.setattr("feature_gate.evaluate.route_variant", evaluate.route_variant)
    monkeypatch.setattr("feature_gate.fallback.fallback_decision", fallback.fallback_decision)
    monkeypatch.setattr("feature_gate.server.route_variant", evaluate.route_variant)
    monkeypatch.setattr("feature_gate.server.fallback_decision", fallback.fallback_decision)
