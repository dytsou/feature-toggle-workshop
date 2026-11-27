// Command createflag creates the Checkpoint 1 flag in OpenFlagr.
// This is a provided helper. Checkpoint 1's exercise is the Gate evaluate/route code.
// Initialization does not run it. A complete flag is left unchanged.
// A half-built flag exits 1 and tells the learner to run ./scripts/reset.sh.
package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"math"
	"net/http"
	"os"
	"strings"
	"time"
)

func main() {
	if err := run(os.Args[1:]); err != nil {
		var exited exitMessage
		if errors.As(err, &exited) {
			fmt.Fprintln(os.Stderr, exited.message)
		} else {
			fmt.Fprintf(os.Stderr, "checkpoint 1: %s\n", err)
		}
		os.Exit(1)
	}
}

func run(argv []string) error {
	baseURL, err := parseArgs(argv)
	if err != nil {
		return err
	}
	existing, found, err := findFlagID(baseURL)
	if err != nil {
		return err
	}
	if found {
		return existingFlag(baseURL, existing)
	}
	flagID, err := stepCreateFlag(baseURL)
	if err != nil {
		return err
	}
	controlID, err := stepCreateVariant(baseURL, flagID, "control")
	if err != nil {
		return err
	}
	healthID, err := stepCreateVariant(baseURL, flagID, "health_center")
	if err != nil {
		return err
	}
	sreID, err := stepCreateSegment(baseURL, flagID, "SRE", 100)
	if err != nil {
		return err
	}
	if err := stepCreateConstraint(baseURL, flagID, sreID, "team", "EQ", `"sre"`); err != nil {
		return err
	}
	if err := stepPutDistribution(baseURL, flagID, sreID, healthID, "health_center", 100); err != nil {
		return err
	}
	generalID, err := stepCreateSegment(baseURL, flagID, "general", 100)
	if err != nil {
		return err
	}
	if err := stepPutDistribution(baseURL, flagID, generalID, controlID, "control", 100); err != nil {
		return err
	}
	if err := stepEnableFlag(baseURL, flagID); err != nil {
		return err
	}
	fmt.Printf("created service_health_center id=%d; wait a few seconds, then run ./scripts/verify/checkpoint-1.sh\n", flagID)
	return nil
}

func parseArgs(argv []string) (string, error) {
	defaultURL := os.Getenv("FLAGR_URL")
	if defaultURL == "" {
		port := os.Getenv("WORKSHOP_PORT")
		if port == "" {
			port = "8080"
		}
		defaultURL = "http://flagr.localhost:" + port
	}
	fs := flag.NewFlagSet("createflag", flag.ContinueOnError)
	fs.SetOutput(io.Discard)
	flagrURL := fs.String("url", defaultURL, "OpenFlagr base URL (env FLAGR_URL)")
	if err := fs.Parse(argv); err != nil || fs.NArg() != 0 {
		return "", fmt.Errorf("usage: go run ./cmd/createflag [-url URL]")
	}
	return *flagrURL, nil
}

func findFlagID(baseURL string) (int64, bool, error) {
	payload, err := requestJSON(http.MethodGet, strings.TrimRight(baseURL, "/")+"/api/v1/flags?key=service_health_center", nil)
	if err != nil {
		return 0, false, err
	}
	list, ok := payload.([]any)
	if !ok {
		return 0, false, fmt.Errorf("GET /api/v1/flags did not return a list")
	}
	var found int64
	count := 0
	for _, item := range list {
		object, ok := item.(map[string]any)
		if !ok || object["key"] != "service_health_center" {
			continue
		}
		id, err := objectID(object)
		if err != nil {
			return 0, false, err
		}
		found = id
		count++
	}
	if count > 1 {
		return 0, false, fmt.Errorf("more than one service_health_center flag; do not create another key")
	}
	if count == 0 {
		return 0, false, nil
	}
	return found, true, nil
}

func createFlag(baseURL string) (int64, error) {
	payload, err := requestJSON(http.MethodPost, strings.TrimRight(baseURL, "/")+"/api/v1/flags", map[string]any{
		"description": "Service health center",
		"key":         "service_health_center",
	})
	if err != nil {
		return 0, err
	}
	return objectID(payload)
}

func createVariant(baseURL string, flagID int64, key string) (int64, error) {
	payload, err := requestJSON(http.MethodPost, fmt.Sprintf("%s/api/v1/flags/%d/variants", strings.TrimRight(baseURL, "/"), flagID), map[string]any{
		"key": key,
	})
	if err != nil {
		return 0, err
	}
	return objectID(payload)
}

func createSegment(baseURL string, flagID int64, description string, rolloutPercent int) (int64, error) {
	payload, err := requestJSON(http.MethodPost, fmt.Sprintf("%s/api/v1/flags/%d/segments", strings.TrimRight(baseURL, "/"), flagID), map[string]any{
		"description":    description,
		"rolloutPercent": rolloutPercent,
	})
	if err != nil {
		return 0, err
	}
	return objectID(payload)
}

func createConstraint(baseURL string, flagID, segmentID int64, property, operator, value string) error {
	_, err := requestJSON(http.MethodPost, fmt.Sprintf("%s/api/v1/flags/%d/segments/%d/constraints", strings.TrimRight(baseURL, "/"), flagID, segmentID), map[string]any{
		"property": property,
		"operator": operator,
		"value":    value,
	})
	return err
}

func putDistribution(baseURL string, flagID, segmentID, variantID int64, variantKey string, percent int) error {
	_, err := requestJSON(http.MethodPut, fmt.Sprintf("%s/api/v1/flags/%d/segments/%d/distributions", strings.TrimRight(baseURL, "/"), flagID, segmentID), map[string]any{
		"distributions": []any{
			map[string]any{
				"percent":    percent,
				"variantID":  variantID,
				"variantKey": variantKey,
			},
		},
	})
	return err
}

func enableFlag(baseURL string, flagID int64) error {
	_, err := requestJSON(http.MethodPut, fmt.Sprintf("%s/api/v1/flags/%d/enabled", strings.TrimRight(baseURL, "/"), flagID), map[string]any{
		"enabled": true,
	})
	return err
}

// The command calls these variables so tests can substitute a step.
var (
	stepCreateFlag       = createFlag
	stepCreateVariant    = createVariant
	stepCreateSegment    = createSegment
	stepCreateConstraint = createConstraint
	stepPutDistribution  = putDistribution
	stepEnableFlag       = enableFlag
)

type exitMessage struct{ message string }

func (e exitMessage) Error() string { return e.message }

func existingFlag(baseURL string, flagID int64) error {
	payload, err := requestJSON(http.MethodGet, fmt.Sprintf("%s/api/v1/flags/%d", strings.TrimRight(baseURL, "/"), flagID), nil)
	if err != nil {
		return err
	}
	gaps := flagGaps(payload)
	if len(gaps) == 0 {
		fmt.Printf("service_health_center already exists (id=%d); leaving it unchanged\n", flagID)
		return nil
	}
	return exitMessage{fmt.Sprintf(
		"checkpoint 1: service_health_center already exists (id=%d) but it is only half-built: missing %s.\n"+
			"Deleting it does not free the key: OpenFlagr keeps the deleted key and a new create fails with \"flag key already exists\".\n"+
			"Run ./scripts/reset.sh to clear the flags and keep your source edits, then run this command again.",
		flagID, strings.Join(gaps, ", "),
	)}
}

func flagGaps(payload any) []string {
	object, ok := payload.(map[string]any)
	if !ok {
		return []string{"flag details"}
	}
	var gaps []string
	keys := map[string]bool{}
	if variants, ok := object["variants"].([]any); ok {
		for _, item := range variants {
			variant, ok := item.(map[string]any)
			if ok {
				if key, ok := variant["key"].(string); ok {
					keys[key] = true
				}
			}
		}
	}
	if !keys["control"] {
		gaps = append(gaps, "variant control")
	}
	if !keys["health_center"] {
		gaps = append(gaps, "variant health_center")
	}
	segments := map[string]map[string]any{}
	if listed, ok := object["segments"].([]any); ok {
		for _, item := range listed {
			segment, ok := item.(map[string]any)
			if !ok {
				continue
			}
			if description, ok := segment["description"].(string); ok {
				segments[description] = segment
			}
		}
	}
	if sre, ok := segments["SRE"]; ok {
		gaps = append(gaps, segmentGaps(sre, "SRE", "health_center", `"sre"`)...)
	} else {
		gaps = append(gaps, "segment SRE")
	}
	if general, ok := segments["general"]; ok {
		gaps = append(gaps, segmentGaps(general, "general", "control", "")...)
	} else {
		gaps = append(gaps, "segment general")
	}
	if object["enabled"] != true {
		gaps = append(gaps, "enabled true")
	}
	return gaps
}

func segmentGaps(segment map[string]any, name, variantKey, constraintValue string) []string {
	var gaps []string
	if !isPercent(segment["rolloutPercent"], 100) {
		gaps = append(gaps, name+" rollout 100")
	}
	if constraintValue != "" && !hasConstraint(segment, "team", "EQ", constraintValue) {
		gaps = append(gaps, `SRE constraint team EQ "sre"`)
	}
	if !hasDistribution(segment, variantKey, 100) {
		gaps = append(gaps, fmt.Sprintf("%s distribution 100%% %s", name, variantKey))
	}
	return gaps
}

func hasConstraint(segment map[string]any, property, operator, value string) bool {
	listed, ok := segment["constraints"].([]any)
	if !ok {
		return false
	}
	for _, item := range listed {
		constraint, ok := item.(map[string]any)
		if ok && constraint["property"] == property && constraint["operator"] == operator && constraint["value"] == value {
			return true
		}
	}
	return false
}

func hasDistribution(segment map[string]any, variantKey string, percent int) bool {
	listed, ok := segment["distributions"].([]any)
	if !ok {
		return false
	}
	total := 0.0
	found := false
	for _, item := range listed {
		distribution, ok := item.(map[string]any)
		if !ok || !isPercent(distribution["percent"], distribution["percent"]) {
			return false
		}
		value, _ := distribution["percent"].(float64)
		total += value
		if distribution["variantKey"] == variantKey && value == float64(percent) {
			found = true
		}
	}
	return found && total == float64(percent)
}

func isPercent(value, want any) bool {
	number, ok := value.(float64)
	if !ok {
		return false
	}
	switch target := want.(type) {
	case float64:
		return number == target
	case int:
		return number == float64(target)
	default:
		return false
	}
}

var requestJSON = func(method, url string, body any) (any, error) {
	var reader io.Reader
	if body != nil {
		payload, err := json.Marshal(body)
		if err != nil {
			return nil, err
		}
		reader = bytes.NewReader(payload)
	}
	req, err := http.NewRequest(method, url, reader)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	client := &http.Client{Timeout: 5 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("%s %s: %w", method, url, err)
	}
	defer resp.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return nil, fmt.Errorf("%s %s: %w", method, url, err)
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return nil, fmt.Errorf("%s %s: HTTP %d %s", method, url, resp.StatusCode, raw)
	}
	if len(raw) == 0 {
		return nil, nil
	}
	var parsed any
	if err := json.Unmarshal(raw, &parsed); err != nil {
		return nil, fmt.Errorf("%s %s: invalid JSON: %w", method, url, err)
	}
	return parsed, nil
}

func objectID(payload any) (int64, error) {
	object, ok := payload.(map[string]any)
	if !ok {
		return 0, fmt.Errorf("response is not an object")
	}
	number, ok := object["id"].(float64)
	if !ok || number != math.Trunc(number) {
		return 0, fmt.Errorf("response is missing an integer id")
	}
	return int64(number), nil
}
