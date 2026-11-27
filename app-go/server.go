package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"net"
	"net/http"
	"time"

	"feature-toggle-workshop/app-go/internal/config"
	"feature-toggle-workshop/app-go/internal/problem"
)

type featureEvaluator interface {
	Evaluate(context.Context, Identity) (Decision, error)
}

// gate is the HTTP adapter around the evaluator. It has no environment or
// process-global dependencies, which makes the policy easy to exercise in
// unit tests and keeps main as a composition root.
type gate struct {
	evaluator featureEvaluator
	problems  *problem.Writer
	logger    *log.Logger
}

func (g *gate) authorize(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		g.methodNotAllowed(w, r.Method)
		return
	}

	identity := identityFromRequest(r)
	http.SetCookie(w, &http.Cookie{
		Name: "workshop_identity", Value: identity.ID, Path: "/",
		HttpOnly: true, SameSite: http.SameSiteLaxMode,
	})
	decision, err := g.evaluator.Evaluate(r.Context(), identity)
	if err != nil {
		var todo checkpointTodo
		if errors.As(err, &todo) {
			g.writeTodo(w, todo.Error())
			return
		}
		var fallbackErr error
		decision, fallbackErr = fallbackDecision(err)
		if fallbackErr != nil {
			if errors.As(fallbackErr, &todo) {
				g.writeTodo(w, todo.Error())
				return
			}
			g.writeTodo(w, fallbackErr.Error())
			return
		}
		if g.logger != nil {
			g.logger.Printf("fallback reason=%s variant=%s", decision.Reason, decision.Variant)
		} else {
			log.Printf("fallback reason=%s variant=%s", decision.Reason, decision.Variant)
		}
	}
	status, err := routeVariant(decision.Variant)
	if err != nil {
		var todo checkpointTodo
		if errors.As(err, &todo) {
			g.writeTodo(w, todo.Error())
			return
		}
		g.writeTodo(w, err.Error())
		return
	}
	w.Header().Set("X-Feature-Variant", decision.Variant)
	if decision.Fallback {
		w.Header().Set("X-Feature-Fallback", "true")
	} else {
		w.Header().Set("X-Feature-Fallback", "false")
	}
	if status == http.StatusNoContent {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(status)
	if page, err := earlyAccessPage.ReadFile("static/early-access.html"); err == nil {
		_, _ = w.Write(page)
	}
}

func (g *gate) writeTodo(w http.ResponseWriter, message string) {
	if g.logger != nil {
		g.logger.Printf("%s", message)
	} else {
		log.Printf("%s", message)
	}
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(http.StatusForbidden)
	_, _ = w.Write([]byte(message + "\n"))
}

func (g *gate) methodNotAllowed(w http.ResponseWriter, method string) {
	if g.problems != nil {
		g.problems.MethodNotAllowed(w, method)
		return
	}
	http.Error(w, fmt.Sprintf("method %s is not allowed", method), http.StatusMethodNotAllowed)
}

func newHTTPHandler(g *gate, problems *problem.Writer) http.Handler {
	if g.problems == nil {
		g = &gate{evaluator: g.evaluator, problems: problems, logger: g.logger}
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet && r.Method != http.MethodHead {
			if problems != nil {
				problems.MethodNotAllowed(w, r.Method)
				return
			}
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	})
	mux.HandleFunc("/authorize", g.authorize)
	mux.HandleFunc("/", func(w http.ResponseWriter, _ *http.Request) {
		if problems != nil {
			problems.NotFound(w)
			return
		}
		http.NotFound(w, nil)
	})
	return mux
}

func newHTTPServer(cfg config.Config, g *gate, problems *problem.Writer) *http.Server {
	return &http.Server{
		Addr:              net.JoinHostPort(cfg.Host, cfg.Port),
		Handler:           newHTTPHandler(g, problems),
		ReadHeaderTimeout: cfg.RequestTimeout,
		IdleTimeout:       cfg.RequestTimeout,
	}
}

// serve owns the lifecycle in this composition root: start asynchronously, wait
// for a signal, then drain requests with a bound.
func serve(ctx context.Context, server *http.Server, shutdownTimeout time.Duration, logger *log.Logger) error {
	errs := make(chan error, 1)
	go func() {
		if logger != nil {
			logger.Printf("listening on %s", server.Addr)
		}
		errs <- server.ListenAndServe()
	}()

	select {
	case err := <-errs:
		if errors.Is(err, http.ErrServerClosed) {
			return nil
		}
		return err
	case <-ctx.Done():
		shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
		defer cancel()
		if err := server.Shutdown(shutdownCtx); err != nil {
			return fmt.Errorf("graceful shutdown: %w", err)
		}
		if err := <-errs; err != nil && !errors.Is(err, http.ErrServerClosed) {
			return err
		}
		return nil
	}
}
