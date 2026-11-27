#!/usr/bin/env python
# Provided helper: create service_health_center in OpenFlagr.
# Checkpoint 1's exercise is the Gate evaluate/route code, not this file.
# Initialization does not run it. A complete flag is left unchanged.
# A half-built flag exits 1 and tells the learner to run ./scripts/reset.sh.

import json
import os
import sys
import urllib.error
import urllib.request


def main(argv: list[str] | None = None) -> int:
    base_url = parse_args(sys.argv[1:] if argv is None else argv)
    existing = find_flag_id(base_url)
    if existing is not None:
        return existing_flag(base_url, existing)
    flag_id = create_flag(base_url)
    control_id = create_variant(base_url, flag_id, "control")
    health_id = create_variant(base_url, flag_id, "health_center")
    sre_id = create_segment(base_url, flag_id, "SRE", 100)
    create_constraint(base_url, flag_id, sre_id, "team", "EQ", '"sre"')
    put_distribution(base_url, flag_id, sre_id, health_id, "health_center", 100)
    general_id = create_segment(base_url, flag_id, "general", 100)
    put_distribution(base_url, flag_id, general_id, control_id, "control", 100)
    enable_flag(base_url, flag_id)
    print(
        f"created service_health_center id={flag_id}; "
        "wait a few seconds, then run ./scripts/verify/checkpoint-1.sh"
    )
    return 0


def parse_args(argv: list[str]) -> str:
    url = os.environ.get("FLAGR_URL") or (
        f"http://flagr.localhost:{os.environ.get('WORKSHOP_PORT') or '8080'}"
    )
    index = 0
    while index < len(argv):
        arg = argv[index]
        if arg in {"-h", "--help"}:
            _usage()
        if arg in {"-url", "--url"}:
            index += 1
            if index >= len(argv):
                _fail("flag needs an argument: -url")
            url = argv[index]
        elif arg.startswith("-"):
            _fail(f"flag provided but not defined: {arg}")
        else:
            _fail(f"unexpected argument: {arg}")
        index += 1
    return url


def find_flag_id(base_url: str) -> int | None:
    payload = request_json("GET", _url(base_url, "/api/v1/flags?key=service_health_center"), None)
    if not isinstance(payload, list):
        raise SystemExit("GET /api/v1/flags did not return a list")
    matches = [
        item
        for item in payload
        if isinstance(item, dict) and item.get("key") == "service_health_center"
    ]
    if len(matches) == 0:
        return None
    if len(matches) > 1:
        raise SystemExit("more than one service_health_center flag; do not create another key")
    return _object_id(matches[0])


def create_flag(base_url: str) -> int:
    payload = request_json(
        "POST",
        _url(base_url, "/api/v1/flags"),
        {"description": "Service health center", "key": "service_health_center"},
    )
    return _object_id(payload)


def create_variant(base_url: str, flag_id: int, key: str) -> int:
    payload = request_json(
        "POST",
        _url(base_url, f"/api/v1/flags/{flag_id}/variants"),
        {"key": key},
    )
    return _object_id(payload)


def create_segment(base_url: str, flag_id: int, description: str, rollout_percent: int) -> int:
    payload = request_json(
        "POST",
        _url(base_url, f"/api/v1/flags/{flag_id}/segments"),
        {"description": description, "rolloutPercent": rollout_percent},
    )
    return _object_id(payload)


def create_constraint(
    base_url: str,
    flag_id: int,
    segment_id: int,
    property_name: str,
    operator: str,
    value: str,
) -> None:
    request_json(
        "POST",
        _url(base_url, f"/api/v1/flags/{flag_id}/segments/{segment_id}/constraints"),
        {"property": property_name, "operator": operator, "value": value},
    )


def put_distribution(
    base_url: str,
    flag_id: int,
    segment_id: int,
    variant_id: int,
    variant_key: str,
    percent: int,
) -> None:
    request_json(
        "PUT",
        _url(base_url, f"/api/v1/flags/{flag_id}/segments/{segment_id}/distributions"),
        {
            "distributions": [
                {"percent": percent, "variantID": variant_id, "variantKey": variant_key}
            ]
        },
    )


def enable_flag(base_url: str, flag_id: int) -> None:
    request_json(
        "PUT",
        _url(base_url, f"/api/v1/flags/{flag_id}/enabled"),
        {"enabled": True},
    )


def existing_flag(base_url: str, flag_id: int) -> int:
    payload = request_json("GET", _url(base_url, f"/api/v1/flags/{flag_id}"), None)
    gaps = flag_gaps(payload)
    if not gaps:
        print(f"service_health_center already exists (id={flag_id}); leaving it unchanged")
        return 0
    joined = ", ".join(gaps)
    print(
        "checkpoint 1: service_health_center already exists "
        f"(id={flag_id}) but it is only half-built: missing {joined}.",
        file=sys.stderr,
    )
    print(
        "Deleting it does not free the key: OpenFlagr keeps the deleted key "
        'and a new create fails with "flag key already exists".',
        file=sys.stderr,
    )
    print(
        "Run ./scripts/reset.sh to clear the flags and keep your source edits, "
        "then run this command again.",
        file=sys.stderr,
    )
    return 1


def flag_gaps(payload: object) -> list[str]:
    if not isinstance(payload, dict):
        return ["flag details"]
    gaps: list[str] = []
    variants = payload.get("variants") if isinstance(payload.get("variants"), list) else []
    keys = {item.get("key") for item in variants if isinstance(item, dict)}
    if "control" not in keys:
        gaps.append("variant control")
    if "health_center" not in keys:
        gaps.append("variant health_center")
    segments = payload.get("segments") if isinstance(payload.get("segments"), list) else []
    by_description = {item.get("description"): item for item in segments if isinstance(item, dict)}
    sre = by_description.get("SRE")
    general = by_description.get("general")
    if not isinstance(sre, dict):
        gaps.append("segment SRE")
    else:
        gaps.extend(_segment_gaps(sre, "SRE", "health_center", '"sre"'))
    if not isinstance(general, dict):
        gaps.append("segment general")
    else:
        gaps.extend(_segment_gaps(general, "general", "control", None))
    if payload.get("enabled") is not True:
        gaps.append("enabled true")
    return gaps


def _segment_gaps(
    segment: dict[str, object],
    name: str,
    variant_key: str,
    constraint_value: str | None,
) -> list[str]:
    gaps: list[str] = []
    if not _is_percent(segment.get("rolloutPercent"), 100):
        gaps.append(f"{name} rollout 100")
    if constraint_value is not None:
        constraints = segment.get("constraints")
        found = False
        if isinstance(constraints, list):
            found = any(
                isinstance(item, dict)
                and item.get("property") == "team"
                and item.get("operator") == "EQ"
                and item.get("value") == constraint_value
                for item in constraints
            )
        if not found:
            gaps.append('SRE constraint team EQ "sre"')
    if not _has_distribution(segment, variant_key, 100):
        gaps.append(f"{name} distribution 100% {variant_key}")
    return gaps


def _has_distribution(segment: dict[str, object], variant_key: str, percent: int) -> bool:
    distributions = segment.get("distributions")
    if not isinstance(distributions, list):
        return False
    total = 0.0
    found = False
    for item in distributions:
        if not isinstance(item, dict):
            return False
        value = item.get("percent")
        if isinstance(value, bool) or not isinstance(value, int | float):
            return False
        total += float(value)
        if item.get("variantKey") == variant_key and value == percent:
            found = True
    return found and total == percent


def _is_percent(value: object, want: int) -> bool:
    if isinstance(value, bool) or not isinstance(value, int | float):
        return False
    return value == want


def request_json(method: str, url: str, body: dict[str, object] | None) -> object:
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json"},
        method=method,
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            status = response.status
            raw = response.read()
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", "replace")
        raise SystemExit(f"{method} {url} failed: HTTP {exc.code} {detail}") from exc
    except urllib.error.URLError as exc:
        raise SystemExit(f"{method} {url} failed: {exc.reason}") from exc
    if status < 200 or status >= 300:
        detail = raw.decode("utf-8", "replace")
        raise SystemExit(f"{method} {url} failed: HTTP {status} {detail}")
    if raw == b"":
        return None
    try:
        return json.loads(raw)
    except json.JSONDecodeError as exc:
        raise SystemExit(f"{method} {url} returned invalid JSON") from exc


def _url(base_url: str, path: str) -> str:
    return base_url.rstrip("/") + path


def _object_id(payload: object) -> int:
    if not isinstance(payload, dict):
        raise SystemExit(f"OpenFlagr response is not an object: {payload!r}")
    identifier = payload.get("id")
    if isinstance(identifier, bool) or not isinstance(identifier, int):
        raise SystemExit(f"OpenFlagr response is missing an integer id: {payload!r}")
    return identifier


def _usage() -> None:
    _fail("usage: python -m feature_gate.create_flag [-url URL]")


def _fail(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(2)


if __name__ == "__main__":
    sys.exit(main())
