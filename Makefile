export THEOS ?= $(HOME)/theos
ARCHS = arm64
TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OllieExec

LUAU_ROOT = luau

LUAU_INCLUDES = \
	-I. \
	-I$(LUAU_ROOT)/Compiler/include \
	-I$(LUAU_ROOT)/Compiler/src \
	-I$(LUAU_ROOT)/Ast/include \
	-I$(LUAU_ROOT)/Ast/src \
	-I$(LUAU_ROOT)/Common/include \
	-I$(LUAU_ROOT)/Common/src \
	-I$(LUAU_ROOT)/CodeGen/include \
	-I$(LUAU_ROOT)/VM/include

LUAU_SOURCES = \
	$(wildcard $(LUAU_ROOT)/Compiler/src/*.cpp) \
	$(wildcard $(LUAU_ROOT)/Ast/src/*.cpp) \
	$(wildcard $(LUAU_ROOT)/Common/src/*.cpp)

OllieExec_FILES = \
	Executor.m \
	ExecutorUI.m \
	luau_compile.mm \
	$(LUAU_SOURCES)

OllieExec_FRAMEWORKS = UIKit Foundation QuartzCore
OllieExec_LIBRARIES = substrate

OllieExec_CFLAGS = -fobjc-arc $(LUAU_INCLUDES)
OllieExec_CXXFLAGS = -std=c++17 -fobjc-arc $(LUAU_INCLUDES)
OllieExec_CCFLAGS = -std=c++17 $(LUAU_INCLUDES)

include $(THEOS_MAKE_PATH)/tweak.mk
