import pytest
from gate_answers import install_gate_answers


@pytest.fixture
def gate_answers(monkeypatch: pytest.MonkeyPatch) -> None:
    install_gate_answers(monkeypatch)
