.PHONY: build test app dmg run

# SwiftPM's Swift Build backend can stamp the deployment target as the SDK
# version. AppKit uses the linked SDK version to enable modern window chrome.
# Keep the macOS 15 deployment target from Package.swift while linking as the
# SDK actually installed on the build Mac.
build:
	swift build -c release -Xlinker -platform_version -Xlinker macos -Xlinker 15.0 -Xlinker "$$(xcrun --sdk macosx --show-sdk-version)"

test:
	swift test

app: build
	mkdir -p dist/LiteChat.app/Contents/MacOS
	cp "$$(swift build -c release --show-bin-path)/LiteChat" dist/LiteChat.app/Contents/MacOS/LiteChat
	cp Info.plist dist/LiteChat.app/Contents/Info.plist
	mkdir -p dist/LiteChat.app/Contents/Resources/Icons
	cp Resources/Icons/*.svg dist/LiteChat.app/Contents/Resources/Icons/
	cp ICONS-LICENSE dist/LiteChat.app/Contents/Resources/
	codesign --force --sign - dist/LiteChat.app

dmg: app
	@set -e; staging=$$(mktemp -d); \
	ditto dist/LiteChat.app "$$staging/LiteChat.app"; \
	ln -s /Applications "$$staging/Applications"; \
	hdiutil create -ov -format UDZO -volname LiteChat -srcfolder "$$staging" dist/LiteChat.dmg

run: app
	open dist/LiteChat.app
