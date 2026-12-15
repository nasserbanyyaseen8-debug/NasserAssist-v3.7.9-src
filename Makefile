ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:14.0
INSTALL_TARGET_PROCESSES = 8 Ball Pool

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NasserAssist

NasserAssist_FILES = Tweak.xm \
                     NAssistEngine.c \
                     NAssistConfig.m \
                     NAMenu.m \
                     NAOverlay.m

NasserAssist_CFLAGS = -fobjc-arc -Wno-unused-function -Wno-unused-variable -Wno-deprecated-declarations
NasserAssist_FRAMEWORKS = UIKit Foundation QuartzCore
NasserAssist_LIBRARIES = substrate
NasserAssist_INSTALL_PATH = /Library/MobileSubstrate/DynamicLibraries

include $(THEOS_MAKE_PATH)/tweak.mk
