package config

import (
	"errors"
	"testing"
	"time"
)

func TestLoadUsesEnvThenFlags(t *testing.T) {
	env := map[string]string{
		"HOST":               "127.0.0.1",
		"PORT":               "9000",
		"FLAGR_URL":          "http://flagr:18000",
		"EVALUATION_TIMEOUT": "700ms",
		"SHUTDOWN_TIMEOUT":   "9s",
		"REQUEST_TIMEOUT":    "2s",
		"APP_NAME":           "workshop-gate",
	}
	c, err := Load([]string{"--port", "9100", "--request-timeout", "3s"}, func(key string) string { return env[key] })
	if err != nil {
		t.Fatalf("load config: %v", err)
	}
	if c.Host != "127.0.0.1" || c.Port != "9100" || c.FlagrURL != "http://flagr:18000" || c.AppName != "workshop-gate" {
		t.Fatalf("unexpected config: %#v", c)
	}
	if c.EvaluationTimeout != 700*time.Millisecond || c.ShutdownTimeout != 9*time.Second || c.RequestTimeout != 3*time.Second {
		t.Fatalf("unexpected timeouts: %#v", c)
	}
}

func TestValidateRejectsUnsafeFlagrURL(t *testing.T) {
	c := Default()
	c.FlagrURL = "file:///tmp/flagr"
	if !errors.Is(c.Validate(), ErrInvalidFlagrURL) {
		t.Fatalf("expected invalid URL, got %v", c.Validate())
	}
}

func TestValidateRejectsInvalidPort(t *testing.T) {
	c := Default()
	c.Port = "0"
	if !errors.Is(c.Validate(), ErrInvalidPort) {
		t.Fatalf("expected invalid port, got %v", c.Validate())
	}
}
