#import "Executor.h"
#import "fishhook.h"

#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>

#include <string.h>
#include <stdint.h>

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
typedef void (*t_lua_pushcclosure)(lua_State *, lua_CFunction, int);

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

static void logLine(NSString *msg) {
    NSLog(@"[exec] %@", msg);
    if (gOnLog) gOnLog(msg);
}

static uintptr_t fileoff_to_addr(const struct mach_header_64 *header,
                                 intptr_t slide,
                                 uint32_t fileoff) {
    const struct load_command *cmd =
        (const struct load_command *)((const uint8_t *)header + sizeof(struct mach_header_64));
    for (uint32_t c = 0; c < header->ncmds; c++) {
        if (cmd->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)cmd;
            if (fileoff >= seg->fileoff && fileoff < seg->fileoff + seg->filesize) {
                uint64_t off = fileoff - seg->fileoff;
                return (uintptr_t)((intptr_t)seg->vmaddr + slide + (intptr_t)off);
            }
        }
        cmd = (const struct load_command *)((const uint8_t *)cmd + cmd->cmdsize);
    }
    return 0;
}

// ── Find symbol across all images; supports prefix search too
static void *find_symbol(const char *name) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const struct mach_header_64 *header =
            (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!header || header->magic != MH_MAGIC_64) continue;

        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const struct load_command *cmd =
            (const struct load_command *)((const uint8_t *)header + sizeof(struct mach_header_64));

        const struct symtab_command *symtab = NULL;
        for (uint32_t c = 0; c < header->ncmds; c++) {
            if (cmd->cmd == LC_SYMTAB) { symtab = (const struct symtab_command *)cmd; break; }
            cmd = (const struct load_command *)((const uint8_t *)cmd + cmd->cmdsize);
        }
        if (!symtab) continue;

        uintptr_t symAddr = fileoff_to_addr(header, slide, symtab->symoff);
        uintptr_t strAddr = fileoff_to_addr(header, slide, symtab->stroff);
        if (!symAddr || !strAddr) continue;

        const struct nlist_64 *symbols = (const struct nlist_64 *)symAddr;
        const char *strtab = (const char *)strAddr;

        for (uint32_t s = 0; s < symtab->nsyms; s++) {
            uint32_t strx = symbols[s].n_un.n_strx;
            if (strx == 0 || strx >= symtab->strsize) continue;
            const char *symName = strtab + strx;
            if (strcmp(symName, name) == 0 && symbols[s].n_value != 0) {
                return (void *)((intptr_t)symbols[s].n_value + slide);
            }
        }
    }
    return NULL;
}

// ── Count & list any symbols containing "lua" (diagnostic)
static int dumpLuaSymbols(int maxToList) {
    int found = 0;
    int listed = 0;
    uint32_t count = _dyld_image_count();

    for (uint32_t i = 0; i < count; i++) {
        const struct mach_header_64 *header =
            (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!header || header->magic != MH_MAGIC_64) continue;

        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const char *imgName = _dyld_get_image_name(i);
        const struct load_command *cmd =
            (const struct load_command *)((const uint8_t *)header + sizeof(struct mach_header_64));

        const struct symtab_command *symtab = NULL;
        for (uint32_t c = 0; c < header->ncmds; c++) {
            if (cmd->cmd == LC_SYMTAB) { symtab = (const struct symtab_command *)cmd; break; }
            cmd = (const struct load_command *)((const uint8_t *)cmd + cmd->cmdsize);
        }
        if (!symtab) continue;

        uintptr_t symAddr = fileoff_to_addr(header, slide, symtab->symoff);
        uintptr_t strAddr = fileoff_to_addr(header, slide, symtab->stroff);
        if (!symAddr || !strAddr) continue;

        const struct nlist_64 *symbols = (const struct nlist_64 *)symAddr;
        const char *strtab = (const char *)strAddr;

        for (uint32_t s = 0; s < symtab->nsyms; s++) {
            uint32_t strx = symbols[s].n_un.n_strx;
            if (strx == 0 || strx >= symtab->strsize) continue;
            const char *symName = strtab + strx;
            if (strstr(symName, "lua") && symbols[s].n_value != 0) {
                found++;
                if (listed < maxToList) {
                    listed++;
                    logLine([NSString stringWithFormat:@"  sym: %s (%s)", symName, imgName ?: "?"]);
                }
            }
        }
    }
    return found;
}

static void resolveLuau(void) {
    logLine(@"resolving luau...");

    p_lua_newstate     = find_symbol("lua_newstate");
    p_luaL_loadbuffer  = find_symbol("luaL_loadbuffer");
    p_lua_pcall        = find_symbol("lua_pcall");
    p_lua_gettop       = find_symbol("lua_gettop");
    p_lua_settop       = find_symbol("lua_settop");
    p_lua_tolstring    = find_symbol("lua_tolstring");
    p_lua_getglobal    = find_symbol("lua_getglobal");
    p_lua_setglobal    = find_symbol("lua_setglobal");
    p_lua_type         = find_symbol("lua_type");
    p_lua_pushcclosure = find_symbol("lua_pushcclosure");

    logLine([NSString stringWithFormat:@"newstate=%p", p_lua_newstate]);
    logLine([NSString stringWithFormat:@"loadbuf=%p", p_luaL_loadbuffer]);
    logLine([NSString stringWithFormat:@"pcall=%p", p_lua_pcall]);
    logLine([NSString stringWithFormat:@"gettop=%p", p_lua_gettop]);
    logLine([NSString stringWithFormat:@"tolstring=%p", p_lua_tolstring]);

    if (!p_lua_pcall || !p_luaL_loadbuffer) {
        logLine(@"no luau syms — dumping lua* symbols...");
        int n = dumpLuaSymbols(30);
        logLine([NSString stringWithFormat:@"total lua* symbols: %d", n]);
    }
}

// ── Probe: Roblox LuaVM object pattern — scan for lua_State candidate
// Roblox stores its Lua VM state in a global. Try to walk _dyld images for
// any symbol whose name contains "Lua" and print the value at that address.

static void probeLuaGlobals(void) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const struct mach_header_64 *header =
            (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!header || header->magic != MH_MAGIC_64) continue;

        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const struct load_command *cmd =
            (const struct load_command *)((const uint8_t *)header + sizeof(struct mach_header_64));

        const struct symtab_command *symtab = NULL;
        for (uint32_t c = 0; c < header->ncmds; c++) {
            if (cmd->cmd == LC_SYMTAB) { symtab = (const struct symtab_command *)cmd; break; }
            cmd = (const struct load_command *)((const uint8_t *)cmd + cmd->cmdsize);
        }
        if (!symtab) continue;

        uintptr_t symAddr = fileoff_to_addr(header, slide, symtab->symoff);
        uintptr_t strAddr = fileoff_to_addr(header, slide, symtab->stroff);
        if (!symAddr || !strAddr) continue;

        const struct nlist_64 *symbols = (const struct nlist_64 *)symAddr;
        const char *strtab = (const char *)strAddr;

        for (uint32_t s = 0; s < symtab->nsyms; s++) {
            uint32_t strx = symbols[s].n_un.n_strx;
            if (strx == 0 || strx >= symtab->strsize) continue;
            const char *symName = strtab + strx;
            // Look for Roblox's Lua-global symbols — e.g. "g_luaState", "LuaState", "lua_State"
            if (strstr(symName, "LuaVM") || strstr(symName, "luaVM") ||
                strstr(symName, "LuaState") || strstr(symName, "luaState") ||
                strstr(symName, "g_Lua") || strstr(symName, "gLua")) {
                logLine([NSString stringWithFormat:@"global: %s", symName]);
            }
        }
    }
}

static void pushLog(lua_State *L, int idx) {
    if (!p_lua_tolstring) { logLine(@"tolstring null"); return; }
    size_t len = 0;
    const char *s = p_lua_tolstring(L, idx, &len);
    if (!s) return;
    NSString *msg = [[NSString alloc] initWithBytes:s length:len encoding:NSUTF8StringEncoding];
    if (msg) logLine(msg);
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
    logLine([parts componentsJoinedByString:@"\t"]);
    return 0;
}

void execLua(NSString *code) {
    logLine(@">>> execLua called");

    if (!gRobloxLuaState) {
        logLine(@"state=null — no lua_State captured");
        return;
    }
    if (!p_luaL_loadbuffer || !p_lua_pcall) {
        logLine(@"loadbuf or pcall missing");
        return;
    }

    if (p_lua_getglobal && p_lua_pushcclosure && p_lua_setglobal) {
        p_lua_getglobal(gRobloxLuaState, "print");
        if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2);
        p_lua_pushcclosure(gRobloxLuaState, lua_print, 0);
        p_lua_setglobal(gRobloxLuaState, "print");
    }

    int st = p_luaL_loadbuffer(gRobloxLuaState, code.UTF8String, code.length, "@ollie");
    if (st != 0) {
        pushLog(gRobloxLuaState, -1);
        if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2);
        return;
    }

    st = p_lua_pcall(gRobloxLuaState, 0, 0, 0);
    if (st != 0) {
        pushLog(gRobloxLuaState, -1);
        if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2);
    } else {
        logLine(@"✓ script executed");
    }
}

void startExecutorHooks(void) {
    @autoreleasepool {
        logLine(@"=== init ollie exec ===");
        resolveLuau();
        probeLuaGlobals();
        logLine(@"hooks ready");
    }
}

__attribute__((constructor)) static void executorInit(void) {
    @autoreleasepool {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            startExecutorHooks();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC),
                           dispatch_get_main_queue(), ^{
                showExecutorUI();
            });
        });
    }
}
