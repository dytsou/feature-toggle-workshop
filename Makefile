# FastAPI is the default Gate. `make up go` and `make up IMPL=go` select Go.
# `go` and `fastapi` are modifier goals: they set IMPL and are otherwise no-ops.

.DEFAULT_GOAL := help

IMPL ?= fastapi

ifneq ($(filter go,$(MAKECMDGOALS)),)
ifneq ($(filter fastapi,$(MAKECMDGOALS)),)
$(error specify only one of go or fastapi)
endif
override IMPL := go
endif

ifneq ($(filter fastapi,$(MAKECMDGOALS)),)
override IMPL := fastapi
endif

.PHONY: help up down reset verify down-go down-fastapi \
	reset-go reset-fastapi verify-go verify-fastapi go fastapi lint-py test

help:
	@printf '%s\n' \
		'make up                start the stack with the FastAPI Gate' \
		'make up go             start the stack with the Go Gate' \
		'make up fastapi        start the stack with the FastAPI Gate' \
		'make up IMPL=go        start the stack with the Go Gate' \
		'make down [go|fastapi] stop the stack' \
		'make reset [go|fastapi] clear runtime data and init the selected Gate' \
		'make verify [go|fastapi] run checkpoint 1-5 verifiers and Bonus 5.1' \
		'make lint-py           ruff check and ruff format --check' \
		'make test              Go tests, pytest, ruff, and contract tests'

go fastapi:
	@:

up:
	./scripts/start.sh $(IMPL)

down:
	./scripts/down.sh $(IMPL)

down-go:
	./scripts/down.sh go

down-fastapi:
	./scripts/down.sh fastapi

reset:
	WORKSHOP_IMPL=$(IMPL) ./scripts/reset.sh

reset-go:
	WORKSHOP_IMPL=go ./scripts/reset.sh

reset-fastapi:
	WORKSHOP_IMPL=fastapi ./scripts/reset.sh

verify:
	WORKSHOP_IMPL=$(IMPL) ./scripts/verify-all.sh

verify-go:
	WORKSHOP_IMPL=go ./scripts/verify-all.sh

verify-fastapi:
	WORKSHOP_IMPL=fastapi ./scripts/verify-all.sh

lint-py:
	@test -d app && test -d app-go || { printf '%s\n' 'make lint-py: Gate source is missing. Checkpoint 6 removes app/ and app-go/. Run ./scripts/reset.sh --restore-source first.'; exit 1; }
	cd app && uv run ruff check . ../exercises/checkpoint4-split-py
	cd app && uv run ruff format --check . ../exercises/checkpoint4-split-py

test: lint-py
	./scripts/test.sh
