package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
)

func TestPartialExistingFlag(t *testing.T) {
	methods := useImplementedSteps(t)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		methods.append(r.Method, r.URL.RequestURI())
		if r.Method != http.MethodGet {
			http.Error(w, "no writes", http.StatusInternalServerError)
			return
		}
		if r.URL.Path == "/api/v1/flags" {
			writeJSON(t, w, []any{map[string]any{"id": 9, "key": "service_health_center"}})
			return
		}
		writeJSON(t, w, map[string]any{
			"id": 9, "key": "service_health_center", "enabled": false,
			"variants": []any{map[string]any{"id": 2, "key": "control"}},
			"segments": []any{},
		})
	}))
	t.Cleanup(server.Close)

	err := run([]string{"-url", server.URL})
	message := exitText(t, err)
	for _, line := range []string{
		"checkpoint 1: service_health_center already exists (id=9) but it is only half-built: missing variant health_center, segment SRE, segment general, enabled true.",
		`Deleting it does not free the key: OpenFlagr keeps the deleted key and a new create fails with "flag key already exists".`,
		"Run ./scripts/reset.sh to clear the flags and keep your source edits, then run this command again.",
	} {
		if !strings.Contains(message, line) {
			t.Errorf("missing %q\n%s", line, message)
		}
	}
	if got := methods.joined(); got != "GET /api/v1/flags?key=service_health_center\nGET /api/v1/flags/9" {
		t.Fatalf("requests:\n%s", got)
	}
}

func TestCompleteExistingFlag(t *testing.T) {
	methods := useImplementedSteps(t)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		methods.append(r.Method, r.URL.RequestURI())
		if r.Method != http.MethodGet {
			http.Error(w, "no writes", http.StatusInternalServerError)
			return
		}
		if r.URL.Path == "/api/v1/flags" {
			writeJSON(t, w, []any{map[string]any{"id": 9, "key": "service_health_center"}})
			return
		}
		writeJSON(t, w, completeFlag())
	}))
	t.Cleanup(server.Close)

	stdout, err := captureStdout(t, func() error { return run([]string{"-url", server.URL}) })
	if err != nil {
		t.Fatal(err)
	}
	if stdout != "service_health_center already exists (id=9); leaving it unchanged\n" {
		t.Fatalf("stdout = %q", stdout)
	}
	if got := methods.joined(); got != "GET /api/v1/flags?key=service_health_center\nGET /api/v1/flags/9" {
		t.Fatalf("requests:\n%s", got)
	}
}

type requestLog struct{ lines []string }

func (log *requestLog) append(method, uri string) { log.lines = append(log.lines, method+" "+uri) }

func (log *requestLog) joined() string { return strings.Join(log.lines, "\n") }

func useImplementedSteps(t *testing.T) *requestLog {
	t.Helper()
	savedFlag := stepCreateFlag
	savedVariant := stepCreateVariant
	savedSegment := stepCreateSegment
	savedConstraint := stepCreateConstraint
	savedDistribution := stepPutDistribution
	savedEnable := stepEnableFlag
	t.Cleanup(func() {
		stepCreateFlag = savedFlag
		stepCreateVariant = savedVariant
		stepCreateSegment = savedSegment
		stepCreateConstraint = savedConstraint
		stepPutDistribution = savedDistribution
		stepEnableFlag = savedEnable
	})
	stepCreateFlag = func(baseURL string) (int64, error) {
		_, err := requestJSON(http.MethodPost, strings.TrimRight(baseURL, "/")+"/api/v1/flags", map[string]any{
			"description": "Service health center",
			"key":         "service_health_center",
		})
		return 1, err
	}
	stepCreateVariant = func(baseURL string, flagID int64, key string) (int64, error) {
		_, err := requestJSON(http.MethodPost, fmt.Sprintf("%s/api/v1/flags/%d/variants", strings.TrimRight(baseURL, "/"), flagID), map[string]any{"key": key})
		return 1, err
	}
	stepCreateSegment = func(baseURL string, flagID int64, description string, rolloutPercent int) (int64, error) {
		_, err := requestJSON(http.MethodPost, fmt.Sprintf("%s/api/v1/flags/%d/segments", strings.TrimRight(baseURL, "/"), flagID), map[string]any{
			"description": description, "rolloutPercent": rolloutPercent,
		})
		return 1, err
	}
	stepCreateConstraint = func(baseURL string, flagID, segmentID int64, property, operator, value string) error {
		_, err := requestJSON(http.MethodPost, fmt.Sprintf("%s/api/v1/flags/%d/segments/%d/constraints", strings.TrimRight(baseURL, "/"), flagID, segmentID), map[string]any{
			"property": property, "operator": operator, "value": value,
		})
		return err
	}
	stepPutDistribution = func(baseURL string, flagID, segmentID, variantID int64, variantKey string, percent int) error {
		_, err := requestJSON(http.MethodPut, fmt.Sprintf("%s/api/v1/flags/%d/segments/%d/distributions", strings.TrimRight(baseURL, "/"), flagID, segmentID), map[string]any{
			"percent": percent, "variantID": variantID, "variantKey": variantKey,
		})
		return err
	}
	stepEnableFlag = func(baseURL string, flagID int64) error {
		_, err := requestJSON(http.MethodPut, fmt.Sprintf("%s/api/v1/flags/%d/enabled", strings.TrimRight(baseURL, "/"), flagID), map[string]any{"enabled": true})
		return err
	}
	return &requestLog{}
}

func completeFlag() map[string]any {
	return map[string]any{
		"id": 9, "key": "service_health_center", "enabled": true,
		"variants": []any{
			map[string]any{"id": 2, "key": "control"},
			map[string]any{"id": 3, "key": "health_center"},
		},
		"segments": []any{
			map[string]any{
				"description": "SRE", "rolloutPercent": 100,
				"constraints":   []any{map[string]any{"property": "team", "operator": "EQ", "value": `"sre"`}},
				"distributions": []any{map[string]any{"percent": 100, "variantKey": "health_center", "variantID": 3}},
			},
			map[string]any{
				"description": "general", "rolloutPercent": 100,
				"constraints":   []any{},
				"distributions": []any{map[string]any{"percent": 100, "variantKey": "control", "variantID": 2}},
			},
		},
	}
}

func writeJSON(t *testing.T, w http.ResponseWriter, payload any) {
	t.Helper()
	raw, err := json.Marshal(payload)
	if err != nil {
		t.Fatal(err)
	}
	w.Header().Set("Content-Type", "application/json")
	_, _ = w.Write(raw)
}

func exitText(t *testing.T, err error) string {
	t.Helper()
	var exited exitMessage
	if !errors.As(err, &exited) {
		t.Fatalf("err = %v", err)
	}
	return exited.message
}

func captureStdout(t *testing.T, call func() error) (string, error) {
	t.Helper()
	old := os.Stdout
	reader, writer, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	os.Stdout = writer
	defer func() { os.Stdout = old }()
	callErr := call()
	_ = writer.Close()
	raw, err := io.ReadAll(reader)
	if err != nil {
		t.Fatal(err)
	}
	return string(raw), callErr
}
