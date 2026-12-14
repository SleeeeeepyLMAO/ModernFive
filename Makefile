TARGET := iphone:clang:12.4:12.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = SpringBoard

# The iOS 12.4 SDK ships old-style module maps that newer Xcode clang warns about
ADDITIONAL_CFLAGS += -Wno-deprecated-module-dot-map

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ModernFive ModernFiveUI

# SpringBoard part: home bar, top-right Control Center, rounded corners,
# floating dock, icon labels, custom icons, hotspot keep-alive
ModernFive_FILES = Tweak.x HotspotKeeper.m
ModernFive_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
ModernFive_FRAMEWORKS = UIKit AudioToolbox

# Injected into every app (and SpringBoard): iPhone X Mode, status bar,
# bottom space for the home bar, iPhone X keyboard, rounded dock/app switcher
ModernFiveUI_FILES = UI.x
ModernFiveUI_CFLAGS = -fobjc-arc
ModernFiveUI_FRAMEWORKS = UIKit AudioToolbox

include $(THEOS_MAKE_PATH)/tweak.mk

# 5sGPT: a chat app installed to /Applications/FiveSGPT.app (shows as "5sGPT")
APPLICATION_NAME = FiveSGPT MCStatus
FiveSGPT_FILES = $(wildcard 5sGPT/*.m)
FiveSGPT_RESOURCE_DIRS = 5sGPT/Resources
FiveSGPT_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
FiveSGPT_CFLAGS = -fobjc-arc -Wno-deprecated-declarations

# MC Status: live status of Minecraft servers (Punch, 2DMinecraft, any Java server)
MCStatus_FILES = $(wildcard MCStatus/*.m)
MCStatus_RESOURCE_DIRS = MCStatus/Resources
MCStatus_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore UserNotifications AuthenticationServices
MCStatus_CFLAGS = -fobjc-arc -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/application.mk

# Root helper for the "Speed Up" switch (stops unneeded services for this boot only)
TOOL_NAME = mfdebloat
mfdebloat_FILES = Debloat/main.m
mfdebloat_CFLAGS = -fobjc-arc
mfdebloat_FRAMEWORKS = Foundation
mfdebloat_INSTALL_PATH = /usr/libexec
mfdebloat_CODESIGN_FLAGS = -SDebloat/entitlements.plist
include $(THEOS_MAKE_PATH)/tool.mk
