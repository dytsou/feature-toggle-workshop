package main

import (
	"context"
	"net/http"
	"strings"
	"time"
)

type Decision struct {
	Variant  string
	Fallback bool
	Reason   string
}

type evaluator struct {
	baseURL string
	client  *http.Client
}

func newEvaluator(baseURL string) *evaluator {
	return newEvaluatorWithTimeout(baseURL, 3*time.Second)
}

func newEvaluatorWithTimeout(baseURL string, timeout time.Duration) *evaluator {
	return &evaluator{
		baseURL: strings.TrimRight(baseURL, "/"),
		client:  &http.Client{Timeout: timeout, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }},
	}
}

type evaluationRequest struct {
	EntityID      string         `json:"entityID"`
	EntityType    string         `json:"entityType"`
	EntityContext map[string]any `json:"entityContext"`
	FlagKey       string         `json:"flagKey"`
}

type evaluationResponse struct {
	Variant    string `json:"variant"`
	VariantKey string `json:"variantKey"`
}

func (e *evaluator) Evaluate(ctx context.Context, identity Identity) (Decision, error) {
	return evaluateFlag(ctx, e.client, e.baseURL, identity)
}

// variantField prefers OpenFlagr's variantKey. variant is the alias accepted by
// the Python Gate: a blank key falls through, and each field is trimmed first.
func variantField(variantKey, variant string) string {
	field := strings.TrimSpace(variantKey)
	if field != "" {
		return field
	}
	return strings.TrimSpace(variant)
}

func fallbackError(reason string, cause error) error {
	return fallbackCause{reason: reason, cause: cause}
}

type fallbackCause struct {
	reason string
	cause  error
}

func (e fallbackCause) Error() string { return e.reason }
func (e fallbackCause) Unwrap() error { return e.cause }
