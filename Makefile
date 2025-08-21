SHELL := /bin/zsh
.DEFAULT_GOAL := help

.PHONY: help build test perf

help:
	@echo "Targets:"
	@echo "  build   - Build Debug"
	@echo "  test    - Run unit and UI tests"
	@echo "  perf    - Measure perf and write artifacts/perf/latest.json"

build:
	xcodebuild -project QuickFolder.xcodeproj -scheme QuickFolder -configuration Debug -derivedDataPath build build

test:
	xcodebuild -project QuickFolder.xcodeproj -scheme QuickFolder -configuration Debug -derivedDataPath build test

perf:
	chmod +x Tools/QFPerf.swift
	./Tools/QFPerf.swift