#import "Executor.h"
#import "fishhook.h"
#import <mach-o/dyld.h>
#import <mach-o/nlist.h>
#import <string.h>

#include "lua.h"
#include "lualib.h"

void *gRobloxLuaState = NULL;
void (^gOnLog)(NSString *msg) = nil;

typedef lua_State *(*t_lua_newstate)(void *, void *);
typedef int (*t_luaL_loadbuffer)(lua_State *, const char *, size_t, const char *);
typedef int (*t_lua_pcall)(lua_State *, int, int, int);
typedef int (*t_lua_gettop)(lua_State *);
typedef void (*t_lua_settop)(lua_State *, int);
typedef const char *(*t_lua_tolstring)(lua_State *, int, size_t *);
typedef void (*t_lua_getglobal)(lua_State *, const char *);
typedef void (*t_lua_setglobal)(lua_State *, const char *);
typedef int (*t_lua_type)(lua_State *, int);
typedef void (*t_lua_pushcclosure)(lua_State *, void *, int);

static t_lua_newstate      p_lua_newstate = NULL;
static t_luaL_loadbuffer   p_luaL_loadbuffer = NULL;
static t_lua_pcall         p_lua_pcall = NULL;
static t_lua_gettop        p_lua_gettop = NULL;
static t_lua_settop        p_lua_settop = NULL;
static t_lua_tolstring     p_lua_tolstring = NULL;
static t_lua_getglobal     p_lua_getglobal = NULL;
static t_lua_setglobal     p_lua_setglobal = NULL;
static t_lua_type          p_lua_type = NULL;
static t_lua_pushcclosure  p_lua_pushcclosure = NULL;

static lua_State *(*orig_lua_newstate)(void *, void *) = NULL;
static int (*orig_lua_pcall)(lua_State *, int, int, int) = NULL;

static lua_State *hk_lua_newstate(void *f, void *ud) {
    lua_State *L = orig_lua_newstate ? orig_lua_newstate(f, ud) : NULL;
    if (L && !gRobloxLuaState) {
        gRobloxLuaState = L;
        if (gOnLog) gOnLog([NSString stringWithFormat:@"state captured %p", L]);
    }
    return L;
}

static int hk_lua_pcall(lua_State *L, int na, int nr, int ef) {
    if (L && !gRobloxLuaState) {
        gRobloxLuaState = L;
        if (gOnLog) gOnLog([NSString stringWithFormat:@"state via pcall %p", L]);
    }
    return orig_lua_pcall ? orig_lua_pcall(L, na, nr, ef) : -1;
}

// ── AOB pattern scan — پاشەکەوت ئەگەر dlsym شکست
static void *scanPattern(const uint8_t *pattern, const char *mask, size_t len) {
    for (uintptr_t base = 0x100000000; base < 0x1B0000000; base += 0x1000) {
        const uint8_t *p = (const uint8_t *)base;
        BOOL ok = YES;
        size_t i = 0;
        while (i < len) {
            uint8_t b = p[i];
            if ((b & mask[i]) != (pattern[i] & mask[i])) { ok = NO; break; }
            i++;
        }
        if (ok) return (void *)p;
    }
    return NULL;
}

static void resolveLuau(void) {
    void *h = dlopen(NULL, RTLD_NOW);
    if (h) {
        p_lua_newstate     = dlsym(h, "lua_newstate");
        p_luaL_loadbuffer  = dlsym(h, "luaL_loadbuffer");
        p_lua_pcall        = dlsym(h, "lua_pcall");
        p_lua_gettop       = dlsym(h, "lua_gettop");
        p_lua_settop       = dlsym(h, "lua_settop");
        p_lua_tolstring    = dlsym(h, "lua_tolstring");
        p_lua_getglobal    = dlsym(h, "lua_getglobal");
        p_lua_setglobal    = dlsym(h, "lua_setglobal");
        p_lua_type         = dlsym(h, "lua_type");
        p_lua_pushcclosure = dlsym(h, "lua_pushcclosure");
    }

    // fallback: pattern scan — پێویستت بە patternـی دروست هەیە بۆ Luauی Roblox
    if (!p_luaL_loadbuffer) {
        // starter signature — بە IDA/ghidra verify بکە
        uint8_t pat[] = { 0xFC, 0x1F, 0x00, 0xF9, 0xFD, 0x03, 0x00, 0xAA };
        char mask[]   = { 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };
        void *hit = scanPattern(pat, mask, sizeof(pat));
        if (hit) {
            NSLog(@"[exec] pattern hit %p — verify with ida", hit);
            p_luaL_loadbuffer = (t_luaL_loadbuffer)hit;
        }
    }

    NSLog(@"[exec] newstate=%p loadbuf=%p pcall=%p",
          p_lua_newstate, p_luaL_loadbuffer, p_lua_pcall);
}

static void pushLog(lua_State *L, int idx) {
    if (!p_lua_tolstring) return;
    size_t len = 0;
    const char *s = p_lua_tolstring(L, idx, &len);
    if (!s) return;
    NSString *msg = [[NSString alloc] initWithBytes:s length:len encoding:NSUTF8StringEncoding];
    if (gOnLog) gOnLog(msg);
}

static int lua_print(lua_State *L) {
    int n = p_lua_gettop ? p_lua_gettop(L) : 0;
    NSMutableArray *parts = [NSMutableArray array];
    for (int i = 1; i <= n; i++) {
        if (p_lua_tolstring) {
            size_t len = 0;
            const char *s = p_lua_tolstring(L, i, &len);
            if (s) [parts addObject:[[NSString alloc] initWithBytes:s length:len encoding:NSUTF8StringEncoding]];
            else [parts addObject:@"nil"];
        }
    }
    NSString *line = [parts componentsJoinedByString:@"\t"];
    if (gOnLog) gOnLog(line);
    return 0;
}

void execLua(NSString *code) {
    if (!gRobloxLuaState) { if (gOnLog) gOnLog(@"no state"); return; }
    if (!p_luaL_loadbuffer || !p_lua_pcall) { if (gOnLog) gOnLog(@"symbols missing"); return; }

    if (p_lua_getglobal && p_lua_pushcclosure && p_lua_setglobal) {
        p_lua_getglobal(gRobloxLuaState, "print");
        if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2);
        p_lua_pushcclosure(gRobloxLuaState, (void *)lua_print, 0);
        p_lua_setglobal(gRobloxLuaState, "print");
    }

    int st = p_luaL_loadbuffer(gRobloxLuaState, code.UTF8String, code.length, "@ollie");
    if (st != 0) { pushLog(gRobloxLuaState, -1); if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2); return; }

    st = p_lua_pcall(gRobloxLuaState, 0, 0, 0);
    if (st != 0) { pushLog(gRobloxLuaState, -1); if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2); }
    else { if (gOnLog) gOnLog(@"✓ ran"); }
}

void startExecutorHooks(void) {
    @autoreleasepool {
        resolveLuau();
        struct rebinding rebinds[2] = {
            {"lua_newstate", (void *)hk_lua_newstate, (void **)&orig_lua_newstate},
            {"lua_pcall",    (void *)hk_lua_pcall,    (void **)&orig_lua_pcall},
        };
        rebind_symbols(rebinds, 2);
    }
}

__attribute__((constructor)) static void executorInit(void) {
    @autoreleasepool {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            startExecutorHooks();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC),
                           dispatch_get_main_queue(), ^{ showExecutorUI(); });
        });
    }
}
