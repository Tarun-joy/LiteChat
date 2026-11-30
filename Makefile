.PHONY: build test app dmg run

build:
	swift build -c release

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
