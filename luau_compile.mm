#import <Foundation/Foundation.h>
#include <cstdlib>
#include <cstring>
#include <string>
#include "Luau/Compiler.h"

namespace {
const char* compile_to_alloc_buffer(const char* src, size_t len, size_t* out_len) {
    if (!src || len == 0 || !out_len) {
        if (out_len) *out_len = 0;
        return nullptr;
    }

    Luau::CompileOptions opts{};
    opts.optimizationLevel = 1;
    opts.debugLevel = 1;

    Luau::ParseOptions parse_opts{};

    std::string code(src, len);
    std::string bytecode = Luau::compile(code, opts, parse_opts);

    if (bytecode.empty()) {
        *out_len = 0;
        return nullptr;
    }

    char* out_buf = static_cast<char*>(std::malloc(bytecode.size()));
    if (!out_buf) {
        *out_len = 0;
        return nullptr;
    }

    std::memcpy(out_buf, bytecode.data(), bytecode.size());
    *out_len = bytecode.size();
    return out_buf;
}
}

extern "C" const char* ollie_compile_luau(const char* src, size_t len, size_t* out_len) {
    return compile_to_alloc_buffer(src, len, out_len);
}

extern "C" const char* compile_luau_bytecode(const char* src, size_t len, size_t* out_len) {
    return compile_to_alloc_buffer(src, len, out_len);
}
