package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
)

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func testEvaluator(body string, status int) *evaluator {
	return &evaluator{baseURL: "http://flagr", client: &http.Client{Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
		return &http.Response{StatusCode: status, Body: io.NopCloser(strings.NewReader(body)), Header: make(http.Header), Request: r}, nil
	})}}
}

func TestEvaluatorClassification(t *testing.T) {
	tests := []struct {
		name   string
		status int
		body   string
		want   Decision
	}{
		{"allow", http.StatusOK, `{"variant":"health_center"}`, Decision{Variant: "health_center"}},
		{"allow variant key", http.StatusOK, `{"variantKey":"health_center"}`, Decision{Variant: "health_center"}},
		{"control", http.StatusOK, `{"variant":"control"}`, Decision{Variant: "control"}},
		{"blank", http.StatusOK, `{"variant":""}`, Decision{Variant: "control", Reason: "empty_variant"}},
		{"unknown", http.StatusOK, `{"variant":"future"}`, Decision{Variant: "control", Reason: "unknown_variant"}},
		{"server error", http.StatusInternalServerError, `oops`, Decision{}},
		{"invalid json", http.StatusOK, `{`, Decision{}},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			got, err := testEvaluator(test.body, test.status).Evaluate(context.Background(), Identity{ID: "alice", Team: "sre", Beta: true})
			if stopIfTodo(t, err) {
				return
			}
			if test.name == "server error" || test.name == "invalid json" {
				if err == nil {
					t.Fatal("expected evaluator error")
				}
				decision, ferr := fallbackDecision(err)
				if stopIfTodo(t, ferr) {
					return
				}
				if ferr != nil {
					t.Fatal(ferr)
				}
				if !decision.Fallback || decision.Variant != "control" {
					t.Fatalf("got fallback %#v", decision)
				}
				return
			}
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if got != test.want {
				t.Fatalf("got %#v, want %#v", got, test.want)
			}
		})
	}
}

func TestEvaluatorRequestUsesStableEntityContext(t *testing.T) {
	var request evaluationRequest
	evaluator := &evaluator{baseURL: "http://flagr", client: &http.Client{Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
		if err := json.NewDecoder(r.Body).Decode(&request); err != nil {
			return nil, err
		}
		return &http.Response{StatusCode: http.StatusOK, Body: io.NopCloser(strings.NewReader(`{"variantKey":"control"}`)), Header: make(http.Header), Request: r}, nil
	})}}
	if _, err := evaluator.Evaluate(context.Background(), Identity{ID: "alice", Team: "sre", Beta: true}); err != nil {
		if stopIfTodo(t, err) {
			return
		}
		t.Fatalf("unexpected evaluator error: %v", err)
	}
	if request.FlagKey != "service_health_center" || request.EntityID != "alice" || request.EntityType != "user" {
		t.Fatalf("unexpected request identity: %#v", request)
	}
	if request.EntityContext["team"] != "sre" || request.EntityContext["beta"] != true {
		t.Fatalf("unexpected request context: %#v", request.EntityContext)
	}
}

func TestEvaluatorCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	evaluator := &evaluator{baseURL: "http://flagr", client: &http.Client{Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) { return nil, r.Context().Err() })}}
	_, err := evaluator.Evaluate(ctx, Identity{ID: "general", Team: "general"})
	if stopIfTodo(t, err) {
		return
	}
	if err == nil || !strings.Contains(err.Error(), "canceled") {
		t.Fatalf("got %v", err)
	}
}
