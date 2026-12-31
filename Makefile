ARCHS = arm64
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = Roblox

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OllieExec

# ئەگەر ناو یان جێگەی فۆڵدەری Luau جیاوازە، لێرە بیگۆڕە
LUAU_DIR = luau

LUAU_INC = -I. \
           -I$(LUAU_DIR)/Compiler/include \
           -I$(LUAU_DIR)/Ast/include \
           -I$(LUAU_DIR)/Common/include \
           -I$(LUAU_DIR)/VM/include \
           -I$(LUAU_DIR)/CodeGen/include

LUAU_SRC = $(wildcard $(LUAU_DIR)/Compiler/src/*.cpp) \
           $(wildcard $(LUAU_DIR)/Ast/src/*.cpp) \
           $(wildcard $(LUAU_DIR)/Common/src/*.cpp)

OllieExec_FILES = Executor.m ExecutorUI.m luau_compile.mm $(LUAU_SRC)
OllieExec_FRAMEWORKS = UIKit Foundation QuartzCore
OllieExec_LIBRARIES = substrate

OllieExec_CFLAGS = -fobjc-arc $(LUAU_INC)
OllieExec_CXXFLAGS = -std=c++17 -fobjc-arc $(LUAU_INC)
OllieExec_CCFLAGS = -std=c++17 $(LUAU_INC)

include $(THEOS_MAKE_PATH)/tweak.mk
