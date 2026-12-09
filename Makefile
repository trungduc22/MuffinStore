TARGET := iphone:clang:latest:10.0
INSTALL_TARGET_PROCESSES = MuffinStore
ARCHS = arm64
PACKAGE_VERSION = $(THEOS_PACKAGE_BASE_VERSION)

GO_EASY_ON_ME = 1

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = MuffinStore

MuffinStore_FILES = main.m MFSAppDelegate.m MFSRootViewController.m MFSVersionPickerViewController.m MFSVersionService.m MFSDownload.m
MuffinStore_FRAMEWORKS = UIKit Foundation CoreGraphics SystemConfiguration MobileCoreServices
MuffinStore_CFLAGS = -fobjc-arc -Wall -Wextra -Werror -Werror=unguarded-availability-new
MuffinStore_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
