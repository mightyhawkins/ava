# ava — local semantic retrieval over an Obsidian vault
#
# Requires only Swift Command Line Tools; full Xcode is not needed.

SWIFT ?= swift
VAULT ?= Tests/Fixtures/Andrew's Test Vault (v2)

.PHONY: build release test format lint probes bench clean

build:
	$(SWIFT) build

release:
	$(SWIFT) build -c release

test:
	$(SWIFT) test

format:
	$(SWIFT) format --in-place --recursive --configuration .swift-format Sources Tests

lint:
	$(SWIFT) format lint --strict --recursive --configuration .swift-format Sources Tests

## Re-run the Phase 0 measurements behind research.md. If any result moves
## materially, the corresponding decision needs revisiting before more code lands.
probes:
	$(SWIFT) -O tools/probes/embedding_quality.swift
	$(SWIFT) -O tools/probes/vector_search.swift
	$(SWIFT) -O tools/probes/fp16_scan.swift
	$(SWIFT) -O tools/probes/embed_throughput.swift

## Synthetic regression harness. NOT the SC-002 gate — see benchmarks/README.md.
bench: release
	.build/release/ava bench --pairs benchmarks/dev-queries.jsonl --vault "$(VAULT)"

clean:
	$(SWIFT) package clean
	rm -rf .build
