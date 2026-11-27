from datetime import timedelta

import pytest

from feature_gate.config import ConfigError, load_config


def test_load_uses_env_then_flags() -> None:
    env = {
        "HOST": "127.0.0.1",
        "PORT": "9000",
        "FLAGR_URL": "http://flagr:18000",
        "EVALUATION_TIMEOUT": "700ms",
        "SHUTDOWN_TIMEOUT": "9s",
        "REQUEST_TIMEOUT": "2s",
        "APP_NAME": "workshop-gate",
    }
    config = load_config(
        ["--port", "9100", "--request-timeout", "3s"],
        lambda key: env.get(key, ""),
    )
    assert config.host == "127.0.0.1"
    assert config.port == "9100"
    assert config.flagr_url == "http://flagr:18000"
    assert config.app_name == "workshop-gate"
    assert config.evaluation_timeout == timedelta(milliseconds=700)
    assert config.shutdown_timeout == timedelta(seconds=9)
    assert config.request_timeout == timedelta(seconds=3)


def test_validate_rejects_unsafe_flagr_url() -> None:
    with pytest.raises(ConfigError, match="flagr URL"):
        load_config(["--flagr-url", "file:///tmp/flagr"], lambda _key: "")


def test_validate_rejects_invalid_port() -> None:
    with pytest.raises(ConfigError, match="port must be a number"):
        load_config(["-port", "0"], lambda _key: "")


def test_single_dash_duration_flag() -> None:
    config = load_config(["-evaluation-timeout=1500ms"], lambda _key: "")
    assert config.evaluation_timeout == timedelta(milliseconds=1500)
