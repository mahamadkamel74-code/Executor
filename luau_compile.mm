#import <Foundation/Foundation.h>
#include <string>
#include "Luau/Compiler.h"

extern "C" const char* compile_luau_bytecode(const char* src, size_t len, size_t* out_len) {
    if (!src || len == 0 || !out_len) {
        if (out_len) *out_len = 0;
        return nullptr;
    }

    Luau::CompileOptions options{};
    options.optimizationLevel = 1;
    options.debugLevel = 1;

    Luau::ParseOptions parseOptions{};

    std::string source(src, len);
    std::string bytecode = Luau::compile(source, options, parseOptions);

    if (bytecode.empty()) {
        *out_len = 0;
        return nullptr;
    }

    char* buffer = (char*)malloc(bytecode.size());
    if (!buffer) {
        *out_len = 0;
        return nullptr;
    }

    memcpy(buffer, bytecode.data(), bytecode.size());
    *out_len = bytecode.size();
    return buffer;
}
