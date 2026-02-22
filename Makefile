SHELL := /bin/zsh

BINARY_NAME := claude-usage
BUILD_CONFIG ?= release
BUILD_DIR := .build/$(BUILD_CONFIG)
SOURCE_BINARY := $(BUILD_DIR)/$(BINARY_NAME)
BINDIR ?= $(HOME)/.local/bin
DEST_BINARY := $(BINDIR)/$(BINARY_NAME)

.PHONY: help build test install uninstall clean

help:
	@echo "Targets:"
	@echo "  make build       Build the CLI ($(BUILD_CONFIG))"
	@echo "  make test        Run the Swift test suite"
	@echo "  make install     Build and install to $(BINDIR)"
	@echo "  make uninstall   Remove $(DEST_BINARY)"
	@echo "  make clean       Remove SwiftPM build artifacts"
	@echo ""
	@echo "Variables:"
	@echo "  BUILD_CONFIG=release|debug (default: release)"
	@echo "  BINDIR=/path/to/bin (default: $(HOME)/.local/bin)"

build:
	swift build -c $(BUILD_CONFIG)

test:
	swift test

install: build
	mkdir -p "$(BINDIR)"
	cp "$(SOURCE_BINARY)" "$(DEST_BINARY)"
	@echo "Installed $(BINARY_NAME) to $(DEST_BINARY)"

uninstall:
	rm -f "$(DEST_BINARY)"
	@echo "Removed $(DEST_BINARY)"

clean:
	swift package clean

