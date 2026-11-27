package problem

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestWriterUsesProblemJSON(t *testing.T) {
	response := httptest.NewRecorder()
	NewWriter().Write(response, http.StatusNotFound, "Not Found", "missing")
	if response.Code != http.StatusNotFound || response.Header().Get("Content-Type") != "application/problem+json" {
		t.Fatalf("unexpected response: %d %s", response.Code, response.Header().Get("Content-Type"))
	}
	var body Detail
	if err := json.Unmarshal(response.Body.Bytes(), &body); err != nil {
		t.Fatalf("decode problem: %v", err)
	}
	if body.Title != "Not Found" || body.Detail != "missing" {
		t.Fatalf("unexpected problem: %#v", body)
	}
}
