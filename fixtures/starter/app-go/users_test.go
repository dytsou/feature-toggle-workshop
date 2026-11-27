package main

import "testing"

func TestResolveIdentity(t *testing.T) {
	tests := []struct {
		name   string
		values []string
		want   Identity
	}{
		{"alice", []string{"alice"}, Identity{ID: "alice", Team: "sre", Beta: true}},
		{"bob", []string{"bob"}, Identity{ID: "bob", Team: "beta", Beta: true}},
		{"carol", []string{"carol"}, Identity{ID: "carol", Team: "general"}},
		{"canonical", []string{"user_001"}, Identity{ID: "user_001", Team: "general"}},
		{"unknown", []string{"admin"}, Identity{ID: "general", Team: "general"}},
		{"repeated", []string{"alice", "bob"}, Identity{ID: "general", Team: "general"}},
		{"missing", nil, Identity{ID: "general", Team: "general"}},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			if got := ResolveIdentity(test.values); got != test.want {
				t.Fatalf("got %#v, want %#v", got, test.want)
			}
		})
	}
}
