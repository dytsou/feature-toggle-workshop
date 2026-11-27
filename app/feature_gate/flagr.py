import httpx

from feature_gate import evaluate as evaluate_mod
from feature_gate.decision import Decision, EvalContext
from feature_gate.users import Identity


class Evaluator:
    def __init__(
        self,
        base_url: str,
        timeout: float = 3.0,
        client: httpx.Client | None = None,
    ) -> None:
        self._base_url = base_url.rstrip("/")
        self._client = (
            client
            if client is not None
            else httpx.Client(
                timeout=timeout,
                follow_redirects=False,
            )
        )

    def evaluate(self, identity: Identity, ctx: EvalContext | None = None) -> Decision:
        return evaluate_mod.evaluate_flag(self._client, self._base_url, identity, ctx)
