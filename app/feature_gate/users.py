import re
from dataclasses import dataclass

_CANONICAL_USER = re.compile(r"^user_[0-9]{3}$")


@dataclass(frozen=True)
class Identity:
    id: str
    team: str
    beta: bool = False


def resolve_identity(values: list[str] | None) -> Identity:
    """Map the workshop's fixed demo identities.

    Zero or several values, and any unrecognized single value, are the anonymous
    general user. `user_001` … `user_100` stay general; Alice is SRE and Bob is Beta.
    """
    anonymous = Identity(id="general", team="general", beta=False)
    if values is None or len(values) != 1:
        return anonymous
    value = values[0]
    if value == "alice":
        return Identity(id="alice", team="sre", beta=True)
    if value == "bob":
        return Identity(id="bob", team="beta", beta=True)
    if value == "carol":
        return Identity(id="carol", team="general", beta=False)
    if _CANONICAL_USER.fullmatch(value):
        return Identity(id=value, team="general", beta=False)
    return anonymous
