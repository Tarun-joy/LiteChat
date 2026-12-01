.PHONY: build test app dmg run app-icon release

# SwiftPM's Swift Build backend can stamp the deployment target as the SDK
# version. AppKit uses the linked SDK version to enable modern window chrome.
# Keep the macOS 15 deployment target from Package.swift while linking as the
# SDK actually installed on the build Mac.
build:
	swift build -c release -Xlinker -platform_version -Xlinker macos -Xlinker 15.0 -Xlinker "$$(xcrun --sdk macosx --show-sdk-version)"

test:
	swift test

# Render the original Figma icon at every size expected by iconutil.
app-icon:
	mkdir -p .build/ReplyHeel.iconset
	@set -e; for size in 16 32 128 256 512; do \
		sips -s format png -z $$size $$size Resources/Logo/icon-light.svg --out .build/ReplyHeel.iconset/icon_$${size}x$${size}.png >/dev/null; \
		pixels=$$((size * 2)); \
		sips -s format png -z $$pixels $$pixels Resources/Logo/icon-light.svg --out .build/ReplyHeel.iconset/icon_$${size}x$${size}@2x.png >/dev/null; \
	done
	iconutil -c icns .build/ReplyHeel.iconset -o .build/LiteChat.icns

app: build app-icon
	mkdir -p dist/LiteChat.app/Contents/MacOS
	cp "$$(swift build -c release --show-bin-path)/LiteChat" dist/LiteChat.app/Contents/MacOS/LiteChat
	cp Info.plist dist/LiteChat.app/Contents/Info.plist
	mkdir -p dist/LiteChat.app/Contents/Resources/Icons
	cp Resources/Icons/*.svg dist/LiteChat.app/Contents/Resources/Icons/
	mkdir -p dist/LiteChat.app/Contents/Resources/Logo
	cp Resources/Logo/glyph.svg dist/LiteChat.app/Contents/Resources/Logo/
	cp .build/LiteChat.icns dist/LiteChat.app/Contents/Resources/
	cp ICONS-LICENSE dist/LiteChat.app/Contents/Resources/
	codesign --force --sign - dist/LiteChat.app
	touch dist/LiteChat.app

dmg: app
	@set -e; staging=$$(mktemp -d); \
	ditto dist/LiteChat.app "$$staging/LiteChat.app"; \
	ln -s /Applications "$$staging/Applications"; \
	hdiutil create -ov -format UDZO -volname LiteChat -srcfolder "$$staging" dist/LiteChat.dmg

run: app
	open dist/LiteChat.app

# Run only when intentionally publishing a new release from a clean main branch.
release:
	@set -eu; \
	printf '%s\n' '$(VERSION)' | grep -Eq '^[0-9]+\.[0-9]+(\.[0-9]+)?$$' || { echo 'Use make release VERSION=x.y'; exit 1; }; \
	test "$$(git branch --show-current)" = main && test -z "$$(git status --porcelain)" || { echo 'Release requires clean main'; exit 1; }; \
	build=$$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' Info.plist); \
	/usr/libexec/PlistBuddy -c 'Set CFBundleShortVersionString $(VERSION)' Info.plist; \
	/usr/libexec/PlistBuddy -c "Set CFBundleVersion $$((build + 1))" Info.plist; \
	$(MAKE) dmg; \
	git add Info.plist; \
	git commit -m 'Release $(VERSION)'; \
	git tag 'v$(VERSION)'; \
	git push origin main 'v$(VERSION)'; \
	gh release create 'v$(VERSION)' dist/LiteChat.dmg --title 'LiteChat $(VERSION)' --generate-notes
