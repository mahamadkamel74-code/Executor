# Makefile — fishhook لابرد، substrate + Luau compiler زیادکرا
ARCHS = arm64
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = Roblox

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OllieExec

LUAU_DIR = luau
LUAU_SRC = $(wildcard $(LUAU_DIR)/Compiler/src/*.cpp) \
           $(wildcard $(LUAU_DIR)/Ast/src/*.cpp) \
           $(wildcard $(LUAU_DIR)/Common/src/*.cpp)

OllieExec_FILES = Executor.m ExecutorUI.m luau_compile.mm $(LUAU_SRC)
OllieExec_FRAMEWORKS = UIKit Foundation QuartzCore
OllieExec_CFLAGS = -fobjc-arc -I. -I$(LUAU_DIR)/Compiler/include -I$(LUAU_DIR)/Ast/include -I$(LUAU_DIR)/Common/include
OllieExec_CCFLAGS = -std=c++17 -I. -I$(LUAU_DIR)/Compiler/include -I$(LUAU_DIR)/Ast/include -I$(LUAU_DIR)/Common/include
OllieExec_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk
