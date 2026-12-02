CC ?= clang
ARCH ?= arm64
MACABI_TARGET ?= $(ARCH)-apple-ios15.0-macabi
SDK ?= $(shell xcrun --sdk macosx --show-sdk-path 2>/dev/null || echo "")

CFLAGS = -target $(MACABI_TARGET) -fobjc-arc -O3 -Wall -I./include -I./src
DYLIB_FLAGS = -shared -install_name @executable_path/../Frameworks/libwatusimac.dylib \
              -compatibility_version 1.0.0 -current_version 1.0.0

FRAMEWORKS = -framework Foundation \
             -framework UIKit \
             -framework LocalAuthentication \
             -framework Security \
             -framework AVFoundation \
             -framework CoreMedia \
             -framework CoreGraphics \
             -framework UniformTypeIdentifiers \
             -framework WebKit

ifneq ($(SDK),)
    CFLAGS += -isysroot $(SDK) \
              -iframework $(SDK)/System/iOSSupport/System/Library/Frameworks \
              -F$(SDK)/System/iOSSupport/System/Library/Frameworks
endif

SRC = src/main.m \
      src/WTSwizzle.m \
      src/WTManager.m \
      src/WTLocalKeychainFallback.m \
      src/WTPrivacyHooks.m \
      src/WTAntiRevokeHooks.m \
      src/WTMediaHooks.m \
      src/WTConfirmationHooks.m \
      src/WTInterfaceHooks.m \
      src/WTClickToChat.m \
      src/WTLinkViewer.m \
      src/WTStatusVideoSplitter.m \
      src/WTStatusVideoViewController.m \
      src/WTAutomationEngine.m \
      src/WTFeatureViewControllers.m \
      src/WTSettingsUI.m
HEADERS = $(wildcard include/*.h src/*.h)

BUILD_DIR = build
TARGET = $(BUILD_DIR)/libwatusimac.dylib
STATUS_TEST_APP = $(BUILD_DIR)/WatusiStatusTest.app
STATUS_TEST_SRC = tests/status-app/main.m tests/status-app/WTSettingsFixture.m \
                  src/WTSettingsUI.m src/WTManager.m src/WTSwizzle.m \
                  src/WTPrivacyHooks.m src/WTAntiRevokeHooks.m src/WTMediaHooks.m \
                  src/WTConfirmationHooks.m src/WTInterfaceHooks.m \
                  src/WTClickToChat.m src/WTLinkViewer.m \
                  src/WTStatusVideoSplitter.m src/WTStatusVideoViewController.m \
                  src/WTAutomationEngine.m src/WTFeatureViewControllers.m
HOOK_TEST_SRC = tests/test_hooks.m src/WTManager.m src/WTSwizzle.m \
                src/WTPrivacyHooks.m src/WTAntiRevokeHooks.m src/WTMediaHooks.m \
                src/WTConfirmationHooks.m src/WTInterfaceHooks.m src/WTLinkViewer.m \
                src/WTSettingsUI.m src/WTClickToChat.m \
                src/WTStatusVideoSplitter.m src/WTStatusVideoViewController.m \
                src/WTAutomationEngine.m src/WTFeatureViewControllers.m

.PHONY: all clean install build-app test test-media status-test-app check-whatsapp

all: $(TARGET)

build-app: $(TARGET)
	@chmod +x scripts/build_watusi_app.sh
	@./scripts/build_watusi_app.sh

$(TARGET): $(SRC) $(HEADERS) Makefile
	@mkdir -p $(BUILD_DIR)
	@echo "🔨 Building Watusi 3 for Mac Catalyst ($(MACABI_TARGET))..."
	$(CC) $(CFLAGS) $(DYLIB_FLAGS) $(FRAMEWORKS) -o $@ $(SRC)
	@echo "✅ Built $(TARGET) successfully!"

install: $(TARGET)
	@chmod +x scripts/install.sh
	@./scripts/install.sh

check-whatsapp:
	@python3 scripts/check_whatsapp_signing.py

test: $(BUILD_DIR)/test_swizzle $(BUILD_DIR)/test_click_to_chat $(BUILD_DIR)/test_hooks $(BUILD_DIR)/test_local_keychain
	@python3 tests/test_patch_macho.py
	@$(BUILD_DIR)/test_swizzle
	@$(BUILD_DIR)/test_click_to_chat
	@$(BUILD_DIR)/test_hooks
	@$(BUILD_DIR)/test_local_keychain

$(BUILD_DIR)/libwtkeychain_test.dylib: src/WTLocalKeychainFallback.m src/WTLocalKeychainFallback.h include/Watusi.h Makefile
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -shared -install_name @rpath/libwtkeychain_test.dylib -framework Foundation -framework Security -o $@ src/WTLocalKeychainFallback.m

$(BUILD_DIR)/test_local_keychain: tests/test_local_keychain.m $(BUILD_DIR)/libwtkeychain_test.dylib Makefile
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -Wl,-rpath,@loader_path -L$(BUILD_DIR) -lwtkeychain_test -framework Foundation -framework Security -o $@ tests/test_local_keychain.m

$(BUILD_DIR)/test_swizzle: tests/test_swizzle.m src/WTSwizzle.m $(HEADERS) Makefile
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -framework Foundation -o $@ tests/test_swizzle.m src/WTSwizzle.m

$(BUILD_DIR)/test_click_to_chat: tests/test_click_to_chat.m src/WTClickToChat.m src/WTClickToChat.h Makefile
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -framework Foundation -o $@ tests/test_click_to_chat.m src/WTClickToChat.m

$(BUILD_DIR)/test_hooks: $(HOOK_TEST_SRC) $(HEADERS) Makefile
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) $(FRAMEWORKS) -o $@ $(HOOK_TEST_SRC)

test-media: $(BUILD_DIR)/test_status_video
	@python3 tests/test_status_video.py $(BUILD_DIR)/test_status_video

$(BUILD_DIR)/test_status_video: tests/test_status_video.m src/WTStatusVideoSplitter.m src/WTStatusVideoSplitter.h Makefile
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -framework Foundation -framework AVFoundation -framework CoreMedia -o $@ tests/test_status_video.m src/WTStatusVideoSplitter.m

status-test-app: $(STATUS_TEST_APP)/Contents/_CodeSignature/CodeResources

$(STATUS_TEST_APP)/Contents/_CodeSignature/CodeResources: $(STATUS_TEST_SRC) $(HEADERS) tests/status-app/Info.plist tests/status-app/entitlements.plist Makefile
	@mkdir -p $(STATUS_TEST_APP)/Contents/MacOS
	cp tests/status-app/Info.plist $(STATUS_TEST_APP)/Contents/Info.plist
	$(CC) $(CFLAGS) $(FRAMEWORKS) -o $(STATUS_TEST_APP)/Contents/MacOS/WatusiStatusTest $(STATUS_TEST_SRC)
	codesign --force --sign - --entitlements tests/status-app/entitlements.plist $(STATUS_TEST_APP)

clean:
	@rm -rf $(BUILD_DIR)
	@echo "🧹 Cleaned build directory."
