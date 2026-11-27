import os
import re
from collections.abc import Callable
from dataclasses import dataclass, replace
from datetime import timedelta
from decimal import Decimal

_DURATION = re.compile(r"(?P<num>[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?P<unit>ns|us|µs|μs|ms|s|m|h)")
_UNIT_MICROSECONDS = {
    "ns": Decimal("0.001"),
    "us": Decimal(1),
    "µs": Decimal(1),
    "μs": Decimal(1),
    "ms": Decimal(1000),
    "s": Decimal(1_000_000),
    "m": Decimal(60_000_000),
    "h": Decimal(3_600_000_000),
}
_FLAGS = {
    "app-name": "app_name",
    "host": "host",
    "port": "port",
    "flagr-url": "flagr_url",
    "evaluation-timeout": "evaluation_timeout",
    "shutdown-timeout": "shutdown_timeout",
    "request-timeout": "request_timeout",
}
_DURATION_FIELDS = {"evaluation_timeout", "shutdown_timeout", "request_timeout"}


class ConfigError(Exception):
    pass


@dataclass(frozen=True)
class Config:
    app_name: str = "feature-gate"
    host: str = "0.0.0.0"
    port: str = "8080"
    flagr_url: str = "http://localhost:18000"
    evaluation_timeout: timedelta = timedelta(seconds=3)
    shutdown_timeout: timedelta = timedelta(seconds=5)
    request_timeout: timedelta = timedelta(seconds=5)


def load_config(args: list[str], getenv: Callable[[str], str] | None = None) -> Config:
    """Apply defaults, then environment, then flags. Flags win."""
    if getenv is None:
        getenv = _process_getenv
    config = _from_env(Config(), getenv)
    config = _from_flags(config, args)
    _validate(config)
    return config


def parse_duration(value: str) -> timedelta:
    """Parse a Go `time.ParseDuration` string such as `700ms` or `1m30s`."""
    raw = value.strip()
    if raw == "":
        raise ValueError(f"invalid duration {value!r}")
    sign = 1
    if raw[0] in "+-":
        if raw[0] == "-":
            sign = -1
        raw = raw[1:]
    matches = list(_DURATION.finditer(raw))
    if not raw or not matches or "".join(match.group(0) for match in matches) != raw:
        raise ValueError(f"invalid duration {value!r}")
    total = Decimal(0)
    for match in matches:
        total += Decimal(match.group("num")) * _UNIT_MICROSECONDS[match.group("unit")]
    return timedelta(microseconds=int(total) * sign)


def _process_getenv(key: str) -> str:
    return os.environ.get(key, "")


def _from_env(config: Config, getenv: Callable[[str], str]) -> Config:
    updates: dict[str, object] = {}
    for env_name, field in (
        ("APP_NAME", "app_name"),
        ("HOST", "host"),
        ("PORT", "port"),
        ("FLAGR_URL", "flagr_url"),
    ):
        value = getenv(env_name).strip()
        if value:
            updates[field] = value
    for env_name, field in (
        ("EVALUATION_TIMEOUT", "evaluation_timeout"),
        ("SHUTDOWN_TIMEOUT", "shutdown_timeout"),
        ("REQUEST_TIMEOUT", "request_timeout"),
    ):
        value = getenv(env_name).strip()
        if not value:
            continue
        try:
            updates[field] = parse_duration(value)
        except ValueError as exc:
            raise ConfigError(f"{env_name}: {exc}") from exc
    return replace(config, **updates)


def _from_flags(config: Config, args: list[str]) -> Config:
    updates: dict[str, object] = {}
    index = 0
    while index < len(args):
        arg = args[index]
        if arg == "--":
            break
        if not arg.startswith("-") or arg == "-":
            index += 1
            continue
        body = arg[2:] if arg.startswith("--") else arg[1:]
        if body in {"h", "help"}:
            raise ConfigError("flag: help requested")
        name, separator, inline = body.partition("=")
        field = _FLAGS.get(name)
        if field is None:
            raise ConfigError(f"flag provided but not defined: -{name}")
        if separator:
            value = inline
        else:
            index += 1
            if index >= len(args):
                raise ConfigError(f"flag needs an argument: -{name}")
            value = args[index]
        if field in _DURATION_FIELDS:
            try:
                updates[field] = parse_duration(value)
            except ValueError as exc:
                raise ConfigError(f"invalid value {value!r} for flag -{name}: {exc}") from exc
        else:
            updates[field] = value
        index += 1
    return replace(config, **updates)


def _validate(config: Config) -> None:
    try:
        port = int(config.port)
    except ValueError:
        port = 0
    if port < 1 or port > 65535:
        raise ConfigError(f'port must be a number between 1 and 65535: "{config.port}"')
    parsed_scheme, separator, rest = config.flagr_url.partition("://")
    host = rest.split("/", 1)[0]
    if separator != "://" or parsed_scheme not in {"http", "https"} or host == "":
        raise ConfigError(f'flagr URL must be an absolute HTTP(S) URL: "{config.flagr_url}"')
    if config.evaluation_timeout <= timedelta(0):
        raise ConfigError("evaluation timeout must be positive")
    if config.shutdown_timeout <= timedelta(0):
        raise ConfigError("shutdown timeout must be positive")
    if config.request_timeout <= timedelta(0):
        raise ConfigError("request timeout must be positive")
