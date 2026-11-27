package main

import "errors"

// Checkpoint 2. Replace each TODO blank. An unfilled blank returns checkpointTodo.
// The answer is fallback.go.ans. /health does not call this function.

func fallbackDecision(err error) (Decision, error) {
	reason := "unknown"
	var cause fallbackCause
	if errors.As(err, &cause) {
		// TODO(checkpoint 2-1): assign reason from cause.reason.
		return Decision{}, checkpointTodo{message: "checkpoint 2: TODO: use the fallback reason in fallbackDecision (app-go/fallback.go). Answer is fallback.go.ans."}
	}
	// TODO(checkpoint 2-2): set variant to control.
	variant := ""
	if variant == "" {
		return Decision{}, checkpointTodo{message: "checkpoint 2: TODO: return variant control in fallbackDecision (app-go/fallback.go). Answer is fallback.go.ans."}
	}
	// TODO(checkpoint 2-3): set fallback so the caller sends X-Feature-Fallback: true.
	fallback := false
	if !fallback {
		return Decision{}, checkpointTodo{message: "checkpoint 2: TODO: mark fallback in fallbackDecision (app-go/fallback.go). Answer is fallback.go.ans."}
	}
	return Decision{Variant: variant, Fallback: fallback, Reason: reason}, nil
}
