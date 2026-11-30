.PHONY: build test app dmg run

build:
	swift build -c release

test:
	swift test

app: build
	mkdir -p dist/LiteChat.app/Contents/MacOS
	cp "$$(swift build -c release --show-bin-path)/LiteChat" dist/LiteChat.app/Contents/MacOS/LiteChat
	cp Info.plist dist/LiteChat.app/Contents/Info.plist
	codesign --force --sign - dist/LiteChat.app

dmg: app
	hdiutil create -ov -format UDZO -volname LiteChat -srcfolder dist/LiteChat.app dist/LiteChat.dmg

run: app
	open dist/LiteChat.app
