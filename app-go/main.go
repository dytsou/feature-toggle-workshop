package main

import (
	"context"
	"embed"
	"errors"
	"log"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"syscall"

	"feature-toggle-workshop/app-go/internal/config"
	"feature-toggle-workshop/app-go/internal/problem"
)

//go:embed static/early-access.html
var earlyAccessPage embed.FS

func main() {
	cfg, err := config.Load(os.Args[1:], os.Getenv)
	if err != nil {
		log.Fatalf("configuration error: %v", err)
	}

	logger := log.New(os.Stderr, cfg.AppName+" ", log.LstdFlags|log.LUTC)
	problems := problem.NewWriter()
	g := &gate{
		evaluator: newEvaluatorWithTimeout(cfg.FlagrURL, cfg.EvaluationTimeout),
		problems:  problems,
	}
	server := newHTTPServer(cfg, g, problems)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := serve(ctx, server, cfg.ShutdownTimeout, logger); err != nil && !errors.Is(err, context.Canceled) {
		logger.Fatal(err)
	}
}

func identityFromRequest(r *http.Request) Identity {
	raw := r.Header.Get("X-Forwarded-Uri")
	if raw == "" {
		raw = r.Header.Get("X-Original-URI")
	}
	if raw == "" {
		raw = r.URL.RequestURI()
	}
	parsed, err := url.Parse(raw)
	if err != nil {
		return ResolveIdentity(nil)
	}
	if values, present := parsed.Query()["as"]; present {
		return ResolveIdentity(values)
	}
	// This is a local demo identity, not an authentication credential. Preserve
	// it for Kuma redirects, assets, and Socket.IO requests without an as query.
	if cookie, err := r.Cookie("workshop_identity"); err == nil {
		return ResolveIdentity([]string{cookie.Value})
	}
	return ResolveIdentity(nil)
}
