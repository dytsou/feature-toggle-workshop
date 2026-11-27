package config

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"net/url"
	"strconv"
	"strings"
	"time"
)

var (
	ErrInvalidPort            = errors.New("port must be a number between 1 and 65535")
	ErrInvalidFlagrURL        = errors.New("flagr URL must be an absolute HTTP(S) URL")
	ErrInvalidEvaluationTimer = errors.New("evaluation timeout must be positive")
	ErrInvalidShutdownTimer   = errors.New("shutdown timeout must be positive")
)

// Config is the small runtime contract for the feature gate. Keeping this
// separate from the composition root makes startup precedence explicit and
// keeps the handlers free of environment lookups.
type Config struct {
	AppName           string
	Host              string
	Port              string
	FlagrURL          string
	EvaluationTimeout time.Duration
	ShutdownTimeout   time.Duration
	RequestTimeout    time.Duration
}

func Default() Config {
	return Config{
		AppName:           "feature-gate",
		Host:              "0.0.0.0",
		Port:              "8080",
		FlagrURL:          "http://localhost:18000",
		EvaluationTimeout: 3 * time.Second,
		ShutdownTimeout:   5 * time.Second,
		RequestTimeout:    5 * time.Second,
	}
}

// Load applies defaults, environment, then command-line flags in order. The
// getenv function is injected for deterministic tests and for callers that do
// not want a process-global environment.
func Load(args []string, getenv func(string) string) (Config, error) {
	c := Default()
	var err error
	if c, err = FromEnv(c, getenv); err != nil {
		return Config{}, err
	}
	if c, err = FromFlags(c, args); err != nil {
		return Config{}, err
	}
	if err := c.Validate(); err != nil {
		return Config{}, err
	}
	return c, nil
}

func FromEnv(c Config, getenv func(string) string) (Config, error) {
	if getenv == nil {
		getenv = func(string) string { return "" }
	}
	if value := strings.TrimSpace(getenv("APP_NAME")); value != "" {
		c.AppName = value
	}
	if value := strings.TrimSpace(getenv("HOST")); value != "" {
		c.Host = value
	}
	if value := strings.TrimSpace(getenv("PORT")); value != "" {
		c.Port = value
	}
	if value := strings.TrimSpace(getenv("FLAGR_URL")); value != "" {
		c.FlagrURL = value
	}

	var err error
	if c.EvaluationTimeout, err = durationEnv(c.EvaluationTimeout, "EVALUATION_TIMEOUT", getenv); err != nil {
		return Config{}, err
	}
	if c.ShutdownTimeout, err = durationEnv(c.ShutdownTimeout, "SHUTDOWN_TIMEOUT", getenv); err != nil {
		return Config{}, err
	}
	if c.RequestTimeout, err = durationEnv(c.RequestTimeout, "REQUEST_TIMEOUT", getenv); err != nil {
		return Config{}, err
	}
	return c, nil
}

func FromFlags(c Config, args []string) (Config, error) {
	flags := flag.NewFlagSet("feature-gate", flag.ContinueOnError)
	flags.SetOutput(io.Discard)
	flags.StringVar(&c.AppName, "app-name", c.AppName, "application name")
	flags.StringVar(&c.Host, "host", c.Host, "host to bind")
	flags.StringVar(&c.Port, "port", c.Port, "port to bind")
	flags.StringVar(&c.FlagrURL, "flagr-url", c.FlagrURL, "OpenFlagr base URL")
	flags.DurationVar(&c.EvaluationTimeout, "evaluation-timeout", c.EvaluationTimeout, "OpenFlagr evaluation timeout")
	flags.DurationVar(&c.ShutdownTimeout, "shutdown-timeout", c.ShutdownTimeout, "graceful shutdown timeout")
	flags.DurationVar(&c.RequestTimeout, "request-timeout", c.RequestTimeout, "HTTP request header timeout")
	if err := flags.Parse(args); err != nil {
		return Config{}, err
	}
	return c, nil
}

func (c Config) Validate() error {
	port, err := strconv.Atoi(c.Port)
	if err != nil || port < 1 || port > 65535 {
		return fmt.Errorf("%w: %q", ErrInvalidPort, c.Port)
	}
	parsed, err := url.Parse(c.FlagrURL)
	if err != nil || parsed.Scheme == "" || parsed.Host == "" || (parsed.Scheme != "http" && parsed.Scheme != "https") {
		return fmt.Errorf("%w: %q", ErrInvalidFlagrURL, c.FlagrURL)
	}
	if c.EvaluationTimeout <= 0 {
		return ErrInvalidEvaluationTimer
	}
	if c.ShutdownTimeout <= 0 {
		return ErrInvalidShutdownTimer
	}
	if c.RequestTimeout <= 0 {
		return fmt.Errorf("request timeout must be positive")
	}
	return nil
}

func durationEnv(defaultValue time.Duration, name string, getenv func(string) string) (time.Duration, error) {
	value := strings.TrimSpace(getenv(name))
	if value == "" {
		return defaultValue, nil
	}
	duration, err := time.ParseDuration(value)
	if err != nil {
		return 0, fmt.Errorf("%s: %w", name, err)
	}
	return duration, nil
}
