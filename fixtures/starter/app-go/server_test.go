package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"feature-toggle-workshop/app-go/internal/problem"
)

func TestHTTPHandlerComposesHealthAndProblemRoutes(t *testing.T) {
	handler := newHTTPHandler(&gate{evaluator: testEvaluator(`{"variant":"control"}`, http.StatusOK)}, problem.NewWriter())

	health := httptest.NewRecorder()
	handler.ServeHTTP(health, httptest.NewRequest(http.MethodGet, "http://gate.local/health", nil))
	if health.Code != http.StatusNoContent {
		t.Fatalf("health status = %d", health.Code)
	}

	notFound := httptest.NewRecorder()
	handler.ServeHTTP(notFound, httptest.NewRequest(http.MethodGet, "http://gate.local/missing", nil))
	if notFound.Code != http.StatusNotFound || notFound.Header().Get("Content-Type") != "application/problem+json" {
		t.Fatalf("unexpected not-found response: %d %s", notFound.Code, notFound.Header().Get("Content-Type"))
	}
}

func TestHTTPHandlerRejectsUnsupportedAuthorizeMethod(t *testing.T) {
	handler := newHTTPHandler(&gate{evaluator: testEvaluator(`{"variant":"health_center"}`, http.StatusOK)}, problem.NewWriter())
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, httptest.NewRequest(http.MethodPost, "http://gate.local/authorize", strings.NewReader("ignored")))
	if response.Code != http.StatusMethodNotAllowed {
		t.Fatalf("status = %d", response.Code)
	}
	if response.Header().Get("Allow") != http.MethodGet+", "+http.MethodHead {
		t.Fatalf("allow = %q", response.Header().Get("Allow"))
	}
}
