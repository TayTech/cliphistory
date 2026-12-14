APP     := ClipHistory
BUNDLE  := $(APP).app
BUILD   := build
DEST    := /Applications
BUNDLE_ID := com.tradingfarm.cliphistory
SOURCES := $(wildcard Sources/*.swift)
GUIDE   := $(wildcard Resources/Guide/*)
ARCH    := $(shell uname -m)
SWIFTFLAGS := -O -swift-version 5 -target $(ARCH)-apple-macos13.0

.PHONY: all clean install run reinstall

all: $(BUILD)/$(BUNDLE)

$(BUILD)/$(BUNDLE): $(SOURCES) Resources/Info.plist $(GUIDE)
	@rm -rf "$(BUILD)/$(BUNDLE)"
	@mkdir -p "$(BUILD)/$(BUNDLE)/Contents/MacOS" "$(BUILD)/$(BUNDLE)/Contents/Resources"
	@cp Resources/Info.plist "$(BUILD)/$(BUNDLE)/Contents/Info.plist"
	@mkdir -p "$(BUILD)/$(BUNDLE)/Contents/Resources/Guide"
	@cp Resources/Guide/* "$(BUILD)/$(BUNDLE)/Contents/Resources/Guide/"
	swiftc $(SWIFTFLAGS) -o "$(BUILD)/$(BUNDLE)/Contents/MacOS/$(APP)" $(SOURCES)
	@codesign --force --sign - --identifier $(BUNDLE_ID) "$(BUILD)/$(BUNDLE)"
	@echo "Costruita: $(BUILD)/$(BUNDLE)"

install: all
	@pkill -x $(APP) || true
	@rm -rf "$(DEST)/$(BUNDLE)"
	@cp -R "$(BUILD)/$(BUNDLE)" "$(DEST)/$(BUNDLE)"
	@echo "Installata in $(DEST)/$(BUNDLE)"

run: install
	@open "$(DEST)/$(BUNDLE)"

reinstall: clean install

clean:
	@rm -rf "$(BUILD)"

SNAPDIR ?= $(BUILD)/snap
snapshot:
	@mkdir -p $(SNAPDIR)
	@swiftc $(SWIFTFLAGS) -o $(BUILD)/snapshot $(filter-out Sources/main.swift,$(SOURCES)) Tests/main.swift
	@$(BUILD)/snapshot $(SNAPDIR)
