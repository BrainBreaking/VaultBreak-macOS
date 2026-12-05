# VaultBreak macOS / iOS — local build helpers (XcodeGen + xcodebuild)
SCHEME         ?= VaultBreak
DESTINATION    ?= platform=macOS,arch=arm64
IOS_SCHEME     ?= VaultBreakiOS
IOS_DESTINATION ?= generic/platform=iOS Simulator
# Prefer a concrete simulator for tests (generic destination cannot host the app).
IOS_TEST_DESTINATION ?= platform=iOS Simulator,id=524C4584-C75A-447D-9DF5-DB0915B1531A
XCODEBUILD     ?= xcodebuild
XCODEGEN       ?= xcodegen

.PHONY: help generate build test build-ios test-ios preflight clean open

help:
	@echo "Targets:"
	@echo "  make generate   — regenerate VaultBreak.xcodeproj from project.yml"
	@echo "  make build      — generate + build macOS (Debug)"
	@echo "  make test       — generate + run macOS unit tests"
	@echo "  make build-ios  — generate + build iOS Simulator"
	@echo "  make test-ios   — generate + run iOS unit tests (needs booted/available sim)"
	@echo "  make preflight  — run tests, archive ReleaseMAS, and smoke-test production"
	@echo "  make open       — generate + open in Xcode"
	@echo "  make clean      — remove generated project"

generate:
	@command -v $(XCODEGEN) >/dev/null || { \
	  echo "error: xcodegen not found. Install with: brew install xcodegen" >&2; \
	  exit 1; \
	}
	$(XCODEGEN) generate

build: generate
	$(XCODEBUILD) -scheme $(SCHEME) -destination '$(DESTINATION)' -quiet build

test: generate
	$(XCODEBUILD) -scheme $(SCHEME) -destination '$(DESTINATION)' test

build-ios: generate
	$(XCODEBUILD) -scheme $(IOS_SCHEME) -destination '$(IOS_DESTINATION)' -quiet build

test-ios: generate
	$(XCODEBUILD) -scheme $(IOS_SCHEME) -destination '$(IOS_TEST_DESTINATION)' test

preflight: generate
	./scripts/app-store-preflight.sh

open: generate
	open VaultBreak.xcodeproj

clean:
	rm -rf VaultBreak.xcodeproj
