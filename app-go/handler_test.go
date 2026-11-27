package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestAuthorizeUsesOneEarlyAccessPageForDenials(t *testing.T) {
	request := httptest.NewRequest(http.MethodGet, "http://gate.local/", nil)
	request.Header.Set("X-Forwarded-Uri", "/?as=alice")
	response := httptest.NewRecorder()
	(&gate{evaluator: testEvaluator(`{"variant":"control"}`, http.StatusOK)}).authorize(response, request)
	if stopIfTodoResponse(t, response) {
		return
	}
	if response.Code != http.StatusForbidden {
		t.Fatalf("got status %d", response.Code)
	}
	if !strings.Contains(response.Body.String(), "Early Access") {
		t.Fatal("missing Early Access page")
	}
	if response.Header().Get("X-Feature-Variant") != "control" {
		t.Fatal("missing control header")
	}
	if response.Header().Get("X-Feature-Fallback") != "false" {
		t.Fatal("unexpected fallback header")
	}
}

func TestAuthorizeSafeFallbackHasSameStatusAndDiagnostics(t *testing.T) {
	request := httptest.NewRequest(http.MethodGet, "http://gate.local/", nil)
	request.Header.Set("X-Forwarded-Uri", "/?as=alice")
	response := httptest.NewRecorder()
	(&gate{evaluator: testEvaluator("down", http.StatusBadGateway)}).authorize(response, request)
	if stopIfTodoResponse(t, response) {
		return
	}
	if response.Code != http.StatusForbidden {
		t.Fatalf("got status %d", response.Code)
	}
	if response.Header().Get("X-Feature-Fallback") != "true" {
		t.Fatal("missing fallback header")
	}
	if !strings.Contains(response.Body.String(), "Early Access") {
		t.Fatal("missing shared page")
	}
}

func TestIdentityIgnoresSpoofedHeadersAndRepeatedAs(t *testing.T) {
	request := httptest.NewRequest(http.MethodGet, "http://gate.local/?as=alice&as=bob", nil)
	request.Header.Set("X-Forwarded-Uri", "/?as=alice&as=bob")
	request.Header.Set("X-Feature-Variant", "health_center")
	got := identityFromRequest(request)
	if got.ID != "general" || got.Team != "general" || got.Beta {
		t.Fatalf("got spoofed identity %#v", got)
	}
}

func TestIdentityFollowsBrowserCookieAndExplicitQueryWins(t *testing.T) {
	for _, test := range []struct {
		uri, cookie, want string
	}{
		{"/assets/dashboard.js", "alice", "alice"},
		{"/socket.io/?transport=websocket", "bob", "bob"},
		{"/?as=carol", "alice", "carol"},
		{"/?as=alice&as=bob", "alice", "general"},
		{"/?as=invalid", "alice", "general"},
		{"/dashboard", "invalid", "general"},
	} {
		t.Run(test.uri+test.cookie, func(t *testing.T) {
			request := httptest.NewRequest(http.MethodGet, "http://gate.local/authorize", nil)
			request.Header.Set("X-Forwarded-Uri", test.uri)
			request.AddCookie(&http.Cookie{Name: "workshop_identity", Value: test.cookie})
			if got := identityFromRequest(request); got.ID != test.want {
				t.Fatalf("identity=%s, want=%s", got.ID, test.want)
			}
		})
	}
}

func TestAuthorizeCarriesDemoIdentityOnAllowAndDenial(t *testing.T) {
	for _, variant := range []string{"control", "health_center"} {
		request := httptest.NewRequest(http.MethodGet, "http://gate.local/authorize", nil)
		request.Header.Set("X-Forwarded-Uri", "/?as=alice")
		response := httptest.NewRecorder()
		(&gate{evaluator: testEvaluator(`{"variantKey":"`+variant+`"}`, http.StatusOK)}).authorize(response, request)
		if stopIfTodoResponse(t, response) {
			return
		}
		cookies := response.Result().Cookies()
		if len(cookies) != 1 || cookies[0].Name != "workshop_identity" || cookies[0].Value != "alice" || cookies[0].Path != "/" || !cookies[0].HttpOnly {
			t.Fatalf("missing browser identity: %#v", cookies)
		}
	}
}
