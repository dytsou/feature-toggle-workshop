#!/usr/bin/env python
# Evaluate the Checkpoint 4 flag for user_001 … user_100 and print one symbol per
# evaluation, then the counts and percentages.
#
#   o  health_center (new version)
#   +  control (old version), including an empty variantKey when the rollout misses
#   x  evaluation failed (network, HTTP, or JSON error)
#   ?  a variant this exercise does not know
#
# Run it again after you change Rollout % or Distribution in the OpenFlagr UI.

import json
import math
import os
import sys
import urllib.error
import urllib.request
from collections.abc import Callable

_DEFAULT_FLAG = "service_health_center"


class EvalFailure(Exception):
    pass


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    url, flag_key, total = parse_args(args)
    text, code = render(total, flag_key, lambda entity_id: evaluate(url, flag_key, entity_id))
    sys.stdout.write(text)
    return code


def parse_args(argv: list[str]) -> tuple[str, str, int]:
    url = os.environ.get("FLAGR_URL") or (
        f"http://flagr.localhost:{os.environ.get('WORKSHOP_PORT') or '8080'}"
    )
    flag_key = _DEFAULT_FLAG
    total = 100
    index = 0
    while index < len(argv):
        arg = argv[index]
        if arg == "--":
            break
        if not arg.startswith("-") or arg == "-":
            index += 1
            continue
        body = arg[2:] if arg.startswith("--") else arg[1:]
        if body in {"h", "help"}:
            _usage()
        name, separator, inline = body.partition("=")
        if separator:
            value = inline
        else:
            index += 1
            if index >= len(argv):
                _fail(f"flag needs an argument: -{name}")
            value = argv[index]
        if name == "n":
            try:
                total = int(value)
            except ValueError:
                _fail(f"invalid value {value!r} for flag -n")
        elif name == "flag":
            flag_key = value
        elif name == "url":
            url = value
        else:
            _fail(f"flag provided but not defined: -{name}")
        index += 1
    return url, flag_key, total


def render(
    total: int,
    flag_key: str,
    evaluate_entity: Callable[[str], str],
    *,
    color: bool | None = None,
) -> tuple[str, int]:
    if color is None:
        color = os.environ.get("NO_COLOR", "") == "" and sys.stdout.isatty()

    def paint(code: str, text: str) -> str:
        if not color:
            return text
        return f"\x1b[{code}m{text}\x1b[0m"

    new_count = old_count = empty_count = fail_count = unknown_count = 0
    first_error = ""
    symbols: list[str] = []
    lines: list[str] = []
    for number in range(1, total + 1):
        entity_id = f"user_{number:03d}"
        try:
            variant = evaluate_entity(entity_id)
        except Exception as exc:
            fail_count += 1
            if first_error == "":
                first_error = f"{entity_id}: {exc}"
            symbols.append(paint("33", "x"))
        else:
            if variant == "health_center":
                new_count += 1
                symbols.append(paint("31", "o"))
            elif variant in {"control", ""}:
                # An empty variantKey means the rollout missed this user.
                # The workshop Gate treats it as control (reason empty_variant).
                old_count += 1
                if variant == "":
                    empty_count += 1
                symbols.append(paint("34", "+"))
            else:
                unknown_count += 1
                symbols.append(paint("35", "?"))
        if number % 50 == 0 or number == total:
            lines.append("".join(symbols))
            symbols = []

    def percent(count: int) -> str:
        value = 100.0 * count / total
        if value >= 0:
            rounded = math.floor(value + 0.5)
        else:
            rounded = math.ceil(value - 0.5)
        return f"{rounded:.0f}"

    lines.append(f"===== {total} evaluations of {flag_key} =====")
    lines.append(paint("31", f"o new (health_center): {new_count:3d} ({percent(new_count)}%)"))
    lines.append(
        paint(
            "34",
            f"+ old (control)      : {old_count:3d} ({percent(old_count)}%), "
            f"empty variantKey: {empty_count}",
        )
    )
    if unknown_count > 0:
        lines.append(f"? unknown variant    : {unknown_count:3d}")
    exit_code = 0
    if fail_count > 0:
        lines.append(f"x failed             : {fail_count:3d}; first error: {first_error}")
        lines.append("hint: is OpenFlagr up? Check docker compose ps and the -url value.")
        exit_code = 1
    return "\n".join(lines) + "\n", exit_code


def evaluate(base_url: str, flag_key: str, entity_id: str) -> str:
    endpoint = base_url.rstrip("/") + "/api/v1/evaluation"
    payload = json.dumps(
        {
            "flagKey": flag_key,
            "entityID": entity_id,
            "entityType": "user",
            "entityContext": {"team": "general", "beta": False},
        },
        separators=(",", ":"),
    ).encode()
    request = urllib.request.Request(
        endpoint,
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            status = response.status
            raw = response.read()
    except urllib.error.HTTPError as exc:
        raise EvalFailure(f"HTTP {exc.code}") from exc
    except Exception as exc:
        raise EvalFailure(str(exc)) from exc
    if status != 200:
        raise EvalFailure(f"HTTP {status}")
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise EvalFailure(f"decode response: {exc}") from exc
    if not isinstance(parsed, dict):
        raise EvalFailure("decode response: response is not an object")
    variant = parsed.get("variantKey")
    if variant is None:
        return ""
    if not isinstance(variant, str):
        raise EvalFailure("decode response: variantKey is not a string")
    return variant


def _usage() -> None:
    _fail("usage: checkpoint4-split [-n N] [-flag KEY] [-url URL]")


def _fail(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(2)


if __name__ == "__main__":
    sys.exit(main())
