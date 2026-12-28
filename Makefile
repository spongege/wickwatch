SHELL := /bin/bash
APP := dist/Wickwatch.app
ICONSET := .build/Wickwatch.iconset
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
ARCH ?= $(shell uname -m)
ZIP := Wickwatch-$(VERSION)-macOS-$(ARCH).zip

# Some standalone Command Line Tools installs keep Swift Testing macros in a subdirectory.
TEST_PLUGIN_DIR := $(abspath $(dir $(shell xcrun --find swiftc))/../lib/swift/host/plugins/testing)
ifneq ($(wildcard $(TEST_PLUGIN_DIR)/libTestingMacros.dylib),)
TEST_FLAGS := -Xswiftc -plugin-path -Xswiftc "$(TEST_PLUGIN_DIR)"
endif

.PHONY: app check archive ui-check benchmark verify-archive refresh-artwork
PERF_SECONDS ?= 60
CHECK_DESKTOP ?= 1
app:
	swift build -c release --arch "$(ARCH)" -Xswiftc -gnone
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources" "$(ICONSET)"
	cp "$$(swift build -c release --arch "$(ARCH)" --show-bin-path)/Wickwatch" "$(APP)/Contents/MacOS/Wickwatch"
	strip -S "$(APP)/Contents/MacOS/Wickwatch"
	cp Info.plist "$(APP)/Contents/Info.plist"
	for size in 16 32 128 256 512; do \
		sips -z $$size $$size Artwork/Wickwatch.png --out "$(ICONSET)/icon_$${size}x$${size}.png" >/dev/null && \
		sips -z $$((size*2)) $$((size*2)) Artwork/Wickwatch.png --out "$(ICONSET)/icon_$${size}x$${size}@2x.png" >/dev/null || exit 1; \
	done
	iconutil -c icns "$(ICONSET)" -o "$(APP)/Contents/Resources/Wickwatch.icns"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

# Refresh the exported 1024px icon on a logged-in Mac after changing AppArtwork.
refresh-artwork:
	swift run Wickwatch --artwork Artwork/Wickwatch.png

check:
	swift test --disable-xctest $(TEST_FLAGS)
	swift run Wickwatch --system-check
	python3 Tests/CLI/wait_pid.py "$$(swift build --show-bin-path)/Wickwatch"
	python3 Tests/CLI/timed.py "$$(swift build --show-bin-path)/Wickwatch"

archive: app
	ditto -c -k --keepParent --norsrc "$(APP)" "dist/$(ZIP)"
	cd dist && shasum -a 256 "$(ZIP)" > "$(ZIP).sha256"

# These targets need a logged-in macOS desktop to exercise the AppKit windows.
ui-check: app
	"$(APP)/Contents/MacOS/Wickwatch" --ui-check .build/panel.png

benchmark: app
	swiftc -O Sources/Wickwatch/Policy.swift Tests/Performance/ScannerBenchmark.swift -o .build/scanner-benchmark
	.build/scanner-benchmark
	python3 Tests/Performance/desktop.py "$(APP)" --seconds "$(PERF_SECONDS)"

verify-archive:
	cd dist && shasum -a 256 -c "$(ZIP).sha256"
	@set -eu; scratch=$$(mktemp -d); trap 'rm -rf "$$scratch"' EXIT; \
	ditto -x -k "dist/$(ZIP)" "$$scratch"; \
	app="$$scratch/Wickwatch.app"; exe="$$app/Contents/MacOS/Wickwatch"; \
	codesign --verify --strict "$$app"; \
	test "$$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$$app/Contents/Info.plist")" = "$(VERSION)"; \
	lipo "$$exe" -verify_arch "$(ARCH)"; \
	if test "$(ARCH)" != "$$(uname -m)"; then \
	    echo "Cross-built $(ARCH) archive passed checksum, version, signature and architecture verification."; \
	    exit 0; \
	fi; \
	"$$exe" --system-check; \
	python3 Tests/CLI/wait_pid.py "$$exe"; \
	python3 Tests/CLI/timed.py "$$exe"; \
	if test "$(CHECK_DESKTOP)" = 1; then \
	    "$$exe" --ui-check .build/panel.png; \
	    python3 -B Tests/Performance/agent_lifecycle.py "$$app"; \
	else \
	    echo "Desktop rendering and post-close GUI lifecycle require a graphical Mac."; \
	fi
