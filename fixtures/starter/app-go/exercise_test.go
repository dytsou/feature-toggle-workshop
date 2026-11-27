package main

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func stopIfTodo(t *testing.T, err error) bool {
	t.Helper()
	var todo checkpointTodo
	if !errors.As(err, &todo) {
		return false
	}
	if os.Getenv("GATE_EXERCISE") == "answer" {
		t.Fatalf("answer still blank: %s", todo.Error())
	}
	if !strings.Contains(todo.Error(), "TODO:") || !strings.Contains(todo.Error(), ".ans.") {
		t.Fatalf("todo message %q", todo.Error())
	}
	return true
}

func stopIfTodoResponse(t *testing.T, response *httptest.ResponseRecorder) bool {
	t.Helper()
	body := response.Body.String()
	if !strings.Contains(body, "TODO:") {
		return false
	}
	if os.Getenv("GATE_EXERCISE") == "answer" {
		t.Fatalf("answer still blank: %s", body)
	}
	if response.Code != http.StatusForbidden {
		t.Fatalf("todo status %d", response.Code)
	}
	if response.Header().Get("X-Feature-Fallback") == "true" {
		t.Fatal("unfilled exercise looked like a fallback")
	}
	if !strings.Contains(body, ".ans.") {
		t.Fatalf("todo body %q", body)
	}
	return true
}

func TestStarterExerciseBlanks(t *testing.T) {
	root, err := workshopRootFrom(t)
	if err != nil {
		if os.Getenv("GATE_EXERCISE") == "answer" {
			t.Skip("starter tree is not beside this module")
		}
		t.Fatal(err)
	}
	checks := []struct {
		path string
		text string
	}{
		{"evaluate.go", "TODO(checkpoint 1-1):"},
		{"evaluate.go", "TODO(checkpoint 1-2):"},
		{"evaluate.go", "TODO(checkpoint 1-3):"},
		{"evaluate.go", "TODO(checkpoint 1-4):"},
		{"evaluate.go", "TODO(checkpoint 1-5):"},
		{"evaluate.go", "checkpoint 1: TODO: set entityContext and flagKey in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."},
		{"evaluate.go", "checkpoint 1: TODO: POST /api/v1/evaluation in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."},
		{"evaluate.go", "checkpoint 1: TODO: map health_center and control in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."},
		{"evaluate.go", "checkpoint 1: TODO: map an empty variant to control in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."},
		{"evaluate.go", "checkpoint 1: TODO: return 204 for health_center in routeVariant (app-go/evaluate.go). Answer is evaluate.go.ans."},
		{"evaluate.go", "http.StatusForbidden"},
		{"fallback.go", "TODO(checkpoint 2-1):"},
		{"fallback.go", "TODO(checkpoint 2-2):"},
		{"fallback.go", "TODO(checkpoint 2-3):"},
		{"fallback.go", "checkpoint 2: TODO: use the fallback reason in fallbackDecision (app-go/fallback.go). Answer is fallback.go.ans."},
		{"fallback.go", "checkpoint 2: TODO: return variant control in fallbackDecision (app-go/fallback.go). Answer is fallback.go.ans."},
		{"fallback.go", "checkpoint 2: TODO: mark fallback in fallbackDecision (app-go/fallback.go). Answer is fallback.go.ans."},
		{"fallback.go", "X-Feature-Fallback: true"},
	}
	for _, check := range checks {
		raw, err := os.ReadFile(filepath.Join(root, "fixtures", "starter", "app-go", check.path))
		if err != nil {
			t.Fatal(err)
		}
		if !strings.Contains(string(raw), check.text) {
			t.Errorf("%s missing %q", check.path, check.text)
		}
	}
}

func workshopRootFrom(t *testing.T) (string, error) {
	t.Helper()
	dir, err := os.Getwd()
	if err != nil {
		return "", err
	}
	for {
		starter := filepath.Join(dir, "fixtures", "starter", "app-go", "evaluate.go")
		compose := filepath.Join(dir, "compose.yaml")
		if _, err := os.Stat(starter); err == nil {
			if _, err := os.Stat(compose); err == nil {
				return dir, nil
			}
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			return "", os.ErrNotExist
		}
		dir = parent
	}
}
