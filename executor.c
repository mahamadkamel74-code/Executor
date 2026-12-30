#include <stdio.h>
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

static lua_State *L = NULL;

int executor_init(void) {
    if (L) return 0;
    L = luaL_newstate();
    if (!L) return -1;
    luaL_openlibs(L);
    return 0;
}

int executor_run(const char *code) {
    if (!L || !code) return -1;
    int rc = luaL_dostring(L, code);
    if (rc != LUA_OK) {
        fprintf(stderr, "%s\n", lua_tostring(L, -1));
        lua_pop(L, 1);
    }
    return rc;
}

void executor_close(void) {
    if (L) lua_close(L);
    L = NULL;
}
