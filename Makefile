LUAU_DIR = luau

LUAU_INC = -I. \
           -I$(LUAU_DIR) \
           -I$(LUAU_DIR)/Compiler/include \
           -I$(LUAU_DIR)/Ast/include \
           -I$(LUAU_DIR)/Common/include

LUAU_SRC = $(wildcard $(LUAU_DIR)/Compiler/src/*.cpp) \
           $(wildcard $(LUAU_DIR)/Ast/src/*.cpp) \
           $(wildcard $(LUAU_DIR)/Common/src/*.cpp)

EXTRA_CFLAGS += $(LUAU_INC)
EXTRA_CXXFLAGS += -std=c++17 $(LUAU_INC)
