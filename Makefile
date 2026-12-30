ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = Roblox

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OllieExec
OllieExec_FILES = Executor.m ExecutorUI.m fishhook.c
OllieExec_FRAMEWORKS = UIKit Foundation QuartzCore
OllieExec_CFLAGS = -fobjc-arc -I. -Iluau
include $(THEOS_MAKE_PATH)/tweak.mk
