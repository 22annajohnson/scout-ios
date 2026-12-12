SHELL := /bin/bash
.DEFAULT_GOAL := help

PROJECT := Scout.xcodeproj
SCHEME := Scout
DERIVED_DATA ?= build/DerivedData
RESULT_BUNDLE ?= build/TestResults.xcresult
BFF_URL ?= https://scout-backend-7trc.onrender.com
TEST_ONLY ?=
SIMULATOR_ID ?= $(shell python3 scripts/select-simulator.py)
DESTINATION = platform=iOS Simulator,id=$(SIMULATOR_ID)
XCODEBUILD = xcodebuild -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath "$(DERIVED_DATA)" CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY="-" SCOUT_BACKEND_URL="$(BFF_URL)"

.PHONY: help resolve build build-release test-resource-packaging test test-unit validate-contracts test-contracts check-contracts-upstream
help:
	@echo "make contracts-fetch   Fetch exact pinned artifact once; prepare Debug fixtures"
	@echo "make contracts-prepare Prepare fixtures from cache offline (automatic before build/test)"
	@echo "make build-release  Build Release and assert no contract fixtures ship"
	@echo "make validate-contracts        Validate cached contract artifact offline"
	@echo "make test-contracts            Run contract-maintenance validator tests"
	@echo "make check-contracts-upstream  Verify pinned artifact using authenticated gh (network)"
	@echo "make resolve    Resolve Swift package dependencies"
	@echo "make build      Build for a generic iOS simulator"
	@echo "make test-unit  Run unit tests on one available iPhone simulator"
	@echo "make test       Run unit tests and the launch smoke test"
	@echo "Override SIMULATOR_ID, DERIVED_DATA, RESULT_BUNDLE, or TEST_ONLY (target[/suite[/test]]) as needed."

resolve:
	$(XCODEBUILD) -resolvePackageDependencies

build: contracts-prepare
	$(XCODEBUILD) -destination 'generic/platform=iOS Simulator' build
	python3 scripts/check-bundle-contracts.py Debug "$(DERIVED_DATA)/Build/Products/Debug-iphonesimulator/Scout.app"

test test-unit: contracts-prepare
	@test -n "$(SIMULATOR_ID)" || (echo "No available iPhone simulator. Install an iOS runtime in Xcode." >&2; exit 1)
	@test ! -e "$(RESULT_BUNDLE)" || (echo "$(RESULT_BUNDLE) already exists. Use a new RESULT_BUNDLE path." >&2; exit 1)
	@mkdir -p "$(dir $(RESULT_BUNDLE))"
	$(XCODEBUILD) -destination "$(DESTINATION)" -parallel-testing-enabled NO -resultBundlePath "$(RESULT_BUNDLE)" $(if $(TEST_ONLY),-only-testing:$(TEST_ONLY),$(if $(filter test-unit,$@),-only-testing:ScoutTests,)) test

validate-contracts:
	python3 scripts/contract-artifact.py

test-contracts:
	python3 -m unittest discover -s scripts/tests -p 'test_contracts.py' -v

check-contracts-upstream:
	python3 scripts/contract-artifact.py --check-upstream


build-release:
	$(XCODEBUILD) -configuration Release -destination 'generic/platform=iOS Simulator' build
	python3 scripts/check-bundle-contracts.py Release "$(DERIVED_DATA)/Build/Products/Release-iphonesimulator/Scout.app"

test-resource-packaging:
	python3 -m unittest discover -s scripts/tests -p 'test_bundle_contracts.py' -v

.PHONY: contracts-fetch contracts-prepare
contracts-fetch:
	python3 scripts/contract-artifact.py --fetch

contracts-prepare:
	python3 scripts/contract-artifact.py --prepare

.PHONY: clean
clean:
	$(XCODEBUILD) -destination 'generic/platform=iOS Simulator' clean
