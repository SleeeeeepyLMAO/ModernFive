TARGET := iphone:clang:12.4:12.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ModernFive ModernFiveStatusBar

# SpringBoard part: home bar, top-right Control Center, rounded corners,
# floating dock, icon labels, custom icons, hotspot keep-alive
ModernFive_FILES = Tweak.x HotspotKeeper.m
ModernFive_CFLAGS = -fobjc-arc -Wno-deprecated-declarations

# Injected into every app: iPhone X style status bar
ModernFiveStatusBar_FILES = StatusBar.x
ModernFiveStatusBar_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
