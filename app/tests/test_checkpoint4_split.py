import importlib.util
from pathlib import Path

_SPEC = importlib.util.spec_from_file_location(
    "checkpoint4_split_py",
    Path(__file__).resolve().parents[2] / "exercises" / "checkpoint4-split-py" / "main.py",
)
assert _SPEC is not None and _SPEC.loader is not None
checkpoint4 = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(checkpoint4)


def test_render_matches_the_go_summary() -> None:
    def evaluate(entity_id: str) -> str:
        number = int(entity_id.removeprefix("user_"))
        if number == 3:
            return ""
        if number == 4:
            return "mystery"
        if number % 2 == 0:
            return "control"
        return "health_center"

    text, code = checkpoint4.render(5, "service_health_center", evaluate, color=False)
    assert code == 0
    assert text == (
        "o++?o\n"
        "===== 5 evaluations of service_health_center =====\n"
        "o new (health_center):   2 (40%)\n"
        "+ old (control)      :   2 (40%), empty variantKey: 1\n"
        "? unknown variant    :   1\n"
    )


def test_render_failure_exits_1_and_names_the_first_error() -> None:
    def evaluate(entity_id: str) -> str:
        raise checkpoint4.EvalFailure("HTTP 500")

    text, code = checkpoint4.render(1, "service_health_center", evaluate, color=False)
    assert code == 1
    assert "x\n" in text
    assert "x failed             :   1; first error: user_001: HTTP 500\n" in text
    assert text.endswith("hint: is OpenFlagr up? Check docker compose ps and the -url value.\n")


def test_render_colors_symbols_and_honors_explicit_flag() -> None:
    text, code = checkpoint4.render(1, "other_flag", lambda _entity: "health_center", color=True)
    assert code == 0
    assert text.splitlines()[0] == "\x1b[31mo\x1b[0m"
    assert "evaluations of other_flag" in text
    assert "\x1b[31m" in text.splitlines()[2]


def test_percent_rounds_half_away_from_zero() -> None:
    text, _code = checkpoint4.render(
        8, "service_health_center", lambda _entity: "health_center", color=False
    )
    assert "8 (100%)" in text
    text, _code = checkpoint4.render(
        8,
        "service_health_center",
        lambda entity: "health_center" if entity == "user_001" else "control",
        color=False,
    )
    assert "(13%)" in text
    assert "(88%)" in text
