TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = EdgePlus
EdgePlus_FILES = Tweak.x
EdgePlus_CFLAGS = -fobjc-arc
EdgePlus_FRAMEWORKS = Foundation UIKit

include $(THEOS_MAKE_PATH)/tweak.mk

# 產出 deb 檔名只保留「套件名_版本」，去掉冗長的 _iphoneos-arm64 架構後綴。
_THEOS_DEB_PACKAGE_FILENAME = $(THEOS_PACKAGE_DIR)/$(THEOS_PACKAGE_NAME)_$(_THEOS_INTERNAL_PACKAGE_VERSION).deb
