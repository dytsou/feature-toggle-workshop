package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
)

// Checkpoint 1. Replace each TODO blank. An unfilled blank returns checkpointTodo.
// The answer is evaluate.go.ans. /health does not call these functions.

func evaluateFlag(ctx context.Context, client *http.Client, baseURL string, identity Identity) (Decision, error) {
	// TODO(checkpoint 1-1): set entityContext from team and beta, and flagKey to service_health_center.
	entityContext := map[string]any(nil)
	flagKey := ""
	if entityContext == nil || flagKey == "" {
		return Decision{}, checkpointTodo{message: "checkpoint 1: TODO: set entityContext and flagKey in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."}
	}

	requestBody := evaluationRequest{
		FlagKey:       flagKey,
		EntityID:      identity.ID,
		EntityType:    "user",
		EntityContext: entityContext,
	}
	payload, err := json.Marshal(requestBody)
	if err != nil {
		return Decision{}, fallbackError("encode_request", err)
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, baseURL+"/api/v1/evaluation", bytes.NewReader(payload))
	if err != nil {
		return Decision{}, fallbackError("build_request", err)
	}
	req.Header.Set("Content-Type", "application/json")

	var resp *http.Response
	// TODO(checkpoint 1-2): assign resp and err from client.Do(req).
	if resp == nil && err == nil {
		return Decision{}, checkpointTodo{message: "checkpoint 1: TODO: POST /api/v1/evaluation in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."}
	}
	if err != nil {
		if ctx.Err() != nil {
			return Decision{}, fallbackError("canceled", ctx.Err())
		}
		return Decision{}, fallbackError("transport", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return Decision{}, fallbackError(fmt.Sprintf("http_%d", resp.StatusCode), fmt.Errorf("evaluation status %d", resp.StatusCode))
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return Decision{}, fallbackError("read_body", err)
	}
	var result evaluationResponse
	if err := json.Unmarshal(body, &result); err != nil {
		return Decision{}, fallbackError("invalid_json", err)
	}
	variant := variantField(result.VariantKey, result.Variant)
	switch variant {
	case "health_center", "control":
		// TODO(checkpoint 1-3): return this variant unchanged.
		return Decision{}, checkpointTodo{message: "checkpoint 1: TODO: map health_center and control in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."}
	case "":
		// TODO(checkpoint 1-4): return control with reason empty_variant.
		return Decision{}, checkpointTodo{message: "checkpoint 1: TODO: map an empty variant to control in evaluateFlag (app-go/evaluate.go). Answer is evaluate.go.ans."}
	default:
		return Decision{Variant: "control", Fallback: false, Reason: "unknown_variant"}, nil
	}
}

func routeVariant(variant string) (int, error) {
	// TODO(checkpoint 1-5): return http.StatusNoContent when variant is health_center.
	if variant == "health_center" {
		return 0, checkpointTodo{message: "checkpoint 1: TODO: return 204 for health_center in routeVariant (app-go/evaluate.go). Answer is evaluate.go.ans."}
	}
	return http.StatusForbidden, nil
}
