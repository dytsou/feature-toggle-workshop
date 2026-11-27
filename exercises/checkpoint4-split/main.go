// Command checkpoint4-split evaluates the Checkpoint 4 flag for user_001 … user_100 and
// prints one symbol per evaluation, then the counts and percentages.
//
//	o  health_center (new version)
//	+  control (old version), including an empty variantKey when the rollout misses
//	x  evaluation failed (network, HTTP, or JSON error)
//	?  a variant this exercise does not know
//
// Run it again after you change Rollout % or Distribution in the OpenFlagr UI.
package main

import (
	"bytes"
	"encoding/json"
	"flag"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"
)

type evaluationRequest struct {
	FlagKey       string         `json:"flagKey"`
	EntityID      string         `json:"entityID"`
	EntityType    string         `json:"entityType"`
	EntityContext map[string]any `json:"entityContext"`
}

type evaluationResult struct {
	VariantKey string `json:"variantKey"`
	SegmentID  int64  `json:"segmentID"`
}

func main() {
	defaultURL := os.Getenv("FLAGR_URL")
	if defaultURL == "" {
		port := os.Getenv("WORKSHOP_PORT")
		if port == "" {
			port = "8080"
		}
		defaultURL = "http://flagr.localhost:" + port
	}
	flagrURL := flag.String("url", defaultURL, "OpenFlagr base URL (env FLAGR_URL)")
	flagKey := flag.String("flag", "service_health_center", "flag key to evaluate")
	total := flag.Int("n", 100, "number of users to evaluate (user_001 …)")
	flag.Parse()

	color := os.Getenv("NO_COLOR") == "" && isTerminal(os.Stdout)
	paint := func(code, s string) string {
		if !color {
			return s
		}
		return "\x1b[" + code + "m" + s + "\x1b[0m"
	}

	client := &http.Client{Timeout: 5 * time.Second}
	endpoint := strings.TrimRight(*flagrURL, "/") + "/api/v1/evaluation"

	var newCount, oldCount, emptyCount, failCount, unknownCount int
	var firstErr error
	var line strings.Builder
	for i := 1; i <= *total; i++ {
		entityID := fmt.Sprintf("user_%03d", i)
		variant, err := evaluate(client, endpoint, *flagKey, entityID)
		switch {
		case err != nil:
			failCount++
			if firstErr == nil {
				firstErr = fmt.Errorf("%s: %w", entityID, err)
			}
			line.WriteString(paint("33", "x"))
		case variant == "health_center":
			newCount++
			line.WriteString(paint("31", "o"))
		case variant == "control" || variant == "":
			// An empty variantKey means the rollout missed this user.
			// The workshop Gate treats it as control (reason empty_variant).
			oldCount++
			if variant == "" {
				emptyCount++
			}
			line.WriteString(paint("34", "+"))
		default:
			unknownCount++
			line.WriteString(paint("35", "?"))
		}
		if i%50 == 0 || i == *total {
			fmt.Println(line.String())
			line.Reset()
		}
	}

	pct := func(n int) float64 { return 100 * float64(n) / float64(*total) }
	fmt.Printf("===== %d evaluations of %s =====\n", *total, *flagKey)
	fmt.Println(paint("31", fmt.Sprintf("o new (health_center): %3d (%.0f%%)", newCount, pct(newCount))))
	fmt.Println(paint("34", fmt.Sprintf("+ old (control)      : %3d (%.0f%%), empty variantKey: %d", oldCount, pct(oldCount), emptyCount)))
	if unknownCount > 0 {
		fmt.Printf("? unknown variant    : %3d\n", unknownCount)
	}
	if failCount > 0 {
		fmt.Printf("x failed             : %3d; first error: %v\n", failCount, firstErr)
		fmt.Println("hint: is OpenFlagr up? Check docker compose ps and the -url value.")
		os.Exit(1)
	}
}

func evaluate(client *http.Client, endpoint, flagKey, entityID string) (string, error) {
	body, err := json.Marshal(evaluationRequest{
		FlagKey:    flagKey,
		EntityID:   entityID,
		EntityType: "user",
		// Same context the Checkpoint 4 verifier sends for synthetic users.
		EntityContext: map[string]any{"team": "general", "beta": false},
	})
	if err != nil {
		return "", err
	}
	resp, err := client.Post(endpoint, "application/json", bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	var result evaluationResult
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return "", fmt.Errorf("decode response: %w", err)
	}
	return result.VariantKey, nil
}

func isTerminal(f *os.File) bool {
	info, err := f.Stat()
	return err == nil && info.Mode()&os.ModeCharDevice != 0
}
