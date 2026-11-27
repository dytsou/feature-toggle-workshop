import json

_HTML_ESCAPES = str.maketrans({"&": r"\u0026", "<": r"\u003c", ">": r"\u003e"})


def problem_body(status: int, title: str, detail: str) -> bytes:
    """RFC 7807 JSON using the same shape as encoding/json, including the trailing newline."""
    payload: dict[str, object] = {
        "type": f"https://httpstatuses.com/{status}",
        "title": title,
        "status": status,
    }
    if detail:
        payload["detail"] = detail
    encoded = json.dumps(payload, ensure_ascii=True, separators=(",", ":"))
    return (encoded.translate(_HTML_ESCAPES) + "\n").encode()
