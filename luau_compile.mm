// luau_compile.mm
#include "luau_compile.h"
#include "RbxOffsets.h"

#include "Luau/Compiler.h"
#include "Luau/BytecodeBuilder.h"

#include <string>
#include <cstdlib>
#include <cstring>

class RbxEncoder final : public Luau::BytecodeEncoder {
public:
    uint8_t encodeOp(uint8_t op) override {
        return static_cast<uint8_t>((op * RBX_OPCODE_ENCODE_KEY) & 0xff);
    }
};

extern "C" int ollie_compile_luau(const char *src, size_t len, void **out, size_t *outlen) {
    if (!src || !len || !out || !outlen) return -1;

    Luau::CompileOptions opts;
    opts.optimizationLevel = 1;
    opts.debugLevel = 1;
    opts.typeInfoLevel = 0;

    RbxEncoder enc;
    std::string bc = Luau::compile(std::string(src, len), opts, {}, &enc);
    if (bc.empty()) return -2;

    void *buf = std::malloc(bc.size());
    if (!buf) return -3;
    std::memcpy(buf, bc.data(), bc.size());

    *out = buf;
    *outlen = bc.size();
    return 0;
}

extern "C" void ollie_free_luau(void *p) { std::free(p); }
