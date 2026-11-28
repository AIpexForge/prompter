.PHONY: bootstrap core-test build test run install adhoc adhoc-test clean
DERIVED := .build/xcode
APP := $(DERIVED)/Build/Products/Release/Prompter.app
XCB := xcodebuild -project Prompter.xcodeproj -scheme Prompter -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED)

bootstrap:
	@command -v xcodegen >/dev/null || brew install xcodegen
	xcodegen generate

core-test:
	swift test --package-path Packages/PrompterCore

build: bootstrap
	$(XCB) -configuration Release build

# Use when no Apple Development identity is available (permissions may be re-asked after rebuilds).
ADHOC := CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
adhoc: bootstrap
	$(XCB) -configuration Release $(ADHOC) build

adhoc-test: bootstrap core-test
	$(XCB) -configuration Debug $(ADHOC) test

test: bootstrap core-test
	$(XCB) -configuration Debug test

run: build
	open "$(APP)"

install: build
	mkdir -p ~/Applications && rm -rf ~/Applications/Prompter.app && cp -R "$(APP)" ~/Applications/

clean:
	rm -rf .build Prompter.xcodeproj
