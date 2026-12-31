// luau_compile.h
#pragma once
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
int  ollie_compile_luau(const char *src, size_t len, void **out, size_t *outlen);
void ollie_free_luau(void *p);
#ifdef __cplusplus
}
#endif
