SHELL := /bin/bash
.DEFAULT_GOAL := all
.NOTPARALLEL:

JOBS ?= 2
export JOBS

.PHONY: all fetch verify-checkouts integrate build gate package lint test verify-pins clean help

all: verify-pins fetch verify-checkouts integrate build gate package

verify-pins:
	@set -euo pipefail; \
	. ./pins.env; \
	names="$$(grep -E '^[A-Za-z0-9_]+_SHA=' pins.env | cut -d= -f1 || true)"; \
	if [ -z "$$names" ]; then \
	    printf 'error: pins.env has no *_SHA pin\n' >&2; \
	    exit 1; \
	fi; \
	for name in $$names; do \
	    value="$${!name}"; \
	    if [ -z "$$value" ] || [ "$$value" = "UNPINNED" ]; then \
	        printf 'error: %s is not pinned\n' "$$name" >&2; \
	        exit 1; \
	    fi; \
	    if ! printf '%s' "$$value" | grep -Eq '^[0-9a-f]{40}$$'; then \
	        printf 'error: %s is not a full commit SHA\n' "$$name" >&2; \
	        exit 1; \
	    fi; \
	done; \
	printf '%s\n' "pins.env is valid"

fetch:
	./scripts/fetch.sh

verify-checkouts:
	./scripts/verify-pins.sh

integrate:
	./scripts/integrate.sh

build:
	./scripts/build.sh

gate:
	./scripts/abi-gate.sh
	./scripts/abi-symvers.sh

package:
	./scripts/package-ak3.sh

lint:
	shellcheck scripts/*.sh scripts/lib/*.sh tests/run.sh tests/device-check.sh
	shellcheck -e SC2289 anykernel/anykernel.sh
	shfmt -d -i 4 -ci scripts/*.sh scripts/lib/*.sh tests/run.sh tests/device-check.sh anykernel/anykernel.sh
	yamllint -c .yamllint .github/workflows
	jq empty configs/*.json
	python3 -m py_compile scripts/tools/*.py

test:
	./tests/run.sh

clean:
	rm -rf work dist

help:
	@printf '%s\n' \
	    'make all               run verify-pins, fetch, verify-checkouts, integrate, build, gate and package' \
	    'make verify-pins       validate the SHA pins in pins.env' \
	    'make fetch             clone the pinned sources into work/' \
	    'make verify-checkouts  verify fetched checkouts and the clang version' \
	    'make integrate         install BakaSU and apply the SUSFS patches' \
	    'make build             configure and build Image with clang and LLD' \
	    'make gate              check the build against configs/abi-baseline.json and report vendor CRCs' \
	    'make package           write the AnyKernel3 zip and checksums to dist/' \
	    'make lint              run shellcheck, shfmt, yamllint and jq' \
	    'make test              run tests/run.sh' \
	    'make clean             remove work/ and dist/'
