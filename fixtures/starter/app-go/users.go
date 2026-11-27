package main

import "regexp"

type Identity struct {
	ID   string
	Team string
	Beta bool
}

var canonicalUser = regexp.MustCompile(`^user_[0-9]{3}$`)

func ResolveIdentity(values []string) Identity {
	anonymous := Identity{ID: "general", Team: "general"}
	if len(values) != 1 {
		return anonymous
	}
	switch values[0] {
	case "alice":
		return Identity{ID: "alice", Team: "sre", Beta: true}
	case "bob":
		return Identity{ID: "bob", Team: "beta", Beta: true}
	case "carol":
		return Identity{ID: "carol", Team: "general"}
	default:
		if canonicalUser.MatchString(values[0]) {
			return Identity{ID: values[0], Team: "general"}
		}
		return anonymous
	}
}
