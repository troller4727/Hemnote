# Deterministic commands for SideNote. Every target is safe to re-run.

PROJECT   := SideNote.xcodeproj
SCHEME    := SideNote
CONFIG    := Debug
DEST      := platform=macOS
XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) -destination '$(DEST)'

.PHONY: all generate build test analyze check clean install

all: generate build test

## Regenerate SideNote.xcodeproj from project.yml.
generate:
	xcodegen generate

## Build the Debug app.
build: generate
	$(XCODEBUILD) build

## Run all unit tests.
test: generate
	$(XCODEBUILD) test

## Static diagnostics (Clang/Swift analyzer).
analyze: generate
	$(XCODEBUILD) analyze

## Whitespace and conflict-marker check on the tracked diff.
check:
	git diff --check

## Build, then copy the app into /Applications.
install: build
	rm -rf /Applications/SideNote.app
	cp -R "$$($(XCODEBUILD) -showBuildSettings 2>/dev/null | awk -F'= ' '/ BUILT_PRODUCTS_DIR =/{print $$2}' | head -1)/SideNote.app" /Applications/

clean:
	$(XCODEBUILD) clean
	rm -rf $(PROJECT)
