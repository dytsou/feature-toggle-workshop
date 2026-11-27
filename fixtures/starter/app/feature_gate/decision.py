from dataclasses import dataclass


class FallbackError(Exception):
    """Evaluation failed closed. `reason` is the stable log token."""

    def __init__(self, reason: str) -> None:
        super().__init__(reason)
        self.reason = reason


@dataclass(frozen=True)
class Decision:
    variant: str
    fallback: bool = False
    reason: str = ""


class EvalContext:
    """Stand-in for the request context the Go evaluator consults after a transport error."""

    def __init__(self) -> None:
        self._error: str | None = None

    def cancel(self) -> None:
        self._error = "canceled"

    def err(self) -> str | None:
        return self._error


def variant_field(payload: dict[str, object], key: str) -> str:
    if key not in payload or payload[key] is None:
        return ""
    value = payload[key]
    if not isinstance(value, str):
        raise FallbackError("invalid_json")
    return value.strip()
