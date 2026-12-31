# Theos lives at ~/theos by default. `THEOS=` is kept overridable so the
# project can be rebuilt on a Mac or Linux machine.
THEOS ?= $(HOME)/theos
TARGET := iphone:latest:15.0
# 1.0.14+ is distributed as a self-contained TrollStore IPA. No root daemon
# and no jailbreak package script is involved any more.
PACKAGE_FORMAT := ipa
ARCHS := arm64

ifeq ($(wildcard $(THEOS)/makefiles/common.mk),)
$(error Theos was not found at '$(THEOS)'. Install Theos or invoke make with THEOS=/path/to/theos)
endif

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME := AudioWatch

AudioWatch_FILES := AppMain.m AppDelegate.m SceneDelegate.m \
	AWRootViewController.m AWWorkbenchViewController.m AWRootTabBarController.m \
	AWFolderBrowserViewController.m AWActivityViewController.m \
	AWComponents.m AWTheme.m AWConfig.m AWPasswordStore.m AWDaemonClient.m AWShared.m AWLibraryClient.m \
	AWLibraryViewController.m AWLibraryDetailViewController.m \
	AWDaemon.m AWDirectoryWatcher.m AWUploader.m AWWebDAVClient.m AWBackgroundKeeper.m
AudioWatch_FRAMEWORKS := UIKit Foundation Security SystemConfiguration AVFoundation
AudioWatch_CFLAGS := -fobjc-arc -fmodules-cache-path=$(THEOS_PROJECT_DIR)/.modulecache -Wno-deprecated-declarations -Wno-unused-parameter
AudioWatch_CODESIGN_FLAGS := -Sentitlements.plist
AudioWatch_RESOURCE_DIRS := Resources

include $(THEOS_MAKE_PATH)/application.mk
