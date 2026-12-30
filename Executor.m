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

// ── Luau function pointer types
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

// ── Convert file offset to loaded address via LC_SEGMENT_64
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

// ── Find symbol by name across all loaded Mach-O images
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
            if (cmd->cmd == LC_SYMTAB) {
                symtab = (const struct symtab_command *)cmd;
                break;
            }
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

// ── Safe AOB scan inside __TEXT of loaded images
static void *scan_pattern_in_images(const uint8_t *pattern,
                                    const uint8_t *mask,
                                    size_t len) {
    uint32_t count = _dyld_image_count();

    for (uint32_t i = 0; i < count; i++) {
        const struct mach_header_64 *header =
            (const struct mach_header_64 *)_dyld_get_image_header(i);

        if (!header || header->magic != MH_MAGIC_64) continue;

        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const struct load_command *cmd =
            (const struct load_command *)((const uint8_t *)header + sizeof(struct mach_header_64));

        for (uint32_t c = 0; c < header->ncmds; c++) {
            if (cmd->cmd == LC_SEGMENT_64) {
                const struct segment_command_64 *seg = (const struct segment_command_64 *)cmd;

                if (strncmp(seg->segname, "__TEXT", 16) == 0) {
                    const uint8_t *start =
                        (const uint8_t *)((intptr_t)seg->vmaddr + slide);
                    uint64_t size = seg->vmsize;

                    if (size < len) continue;

                    const uint8_t *end = start + size;

                    for (const uint8_t *p = start; p + len <= end; p++) {
                        BOOL ok = YES;
                        for (size_t k = 0; k < len; k++) {
                            if ((p[k] & mask[k]) != (pattern[k] & mask[k])) {
                                ok = NO;
                                break;
                            }
                        }
                        if (ok) return (void *)p;
                    }
                }
            }
            cmd = (const struct load_command *)((const uint8_t *)cmd + cmd->cmdsize);
        }
    }

    return NULL;
}

static void resolveLuau(void) {
    p_lua_newstate     = (t_lua_newstate)find_symbol("lua_newstate");
    p_luaL_loadbuffer  = (t_luaL_loadbuffer)find_symbol("luaL_loadbuffer");
    p_lua_pcall        = (t_lua_pcall)find_symbol("lua_pcall");
    p_lua_gettop       = (t_lua_gettop)find_symbol("lua_gettop");
    p_lua_settop       = (t_lua_settop)find_symbol("lua_settop");
    p_lua_tolstring    = (t_lua_tolstring)find_symbol("lua_tolstring");
    p_lua_getglobal    = (t_lua_getglobal)find_symbol("lua_getglobal");
    p_lua_setglobal    = (t_lua_setglobal)find_symbol("lua_setglobal");
    p_lua_type         = (t_lua_type)find_symbol("lua_type");
    p_lua_pushcclosure = (t_lua_pushcclosure)find_symbol("lua_pushcclosure");

    // fallback: pattern scan
    if (!p_luaL_loadbuffer) {
        uint8_t pat[] = { 0xFC, 0x1F, 0x00, 0xF9, 0xFD, 0x03, 0x00, 0xAA };
        uint8_t mask[] = { 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };

        void *hit = scan_pattern_in_images(pat, mask, sizeof(pat));
        if (hit) {
            NSLog(@"[exec] pattern hit %p — verify in IDA", hit);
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

    NSString *msg = [[NSString alloc] initWithBytes:s
                                             length:len
                                           encoding:NSUTF8StringEncoding];
    if (gOnLog) gOnLog(msg);
}

static int lua_print(lua_State *L) {
    int n = p_lua_gettop ? p_lua_gettop(L) : 0;
    NSMutableArray *parts = [NSMutableArray array];

    for (int i = 1; i <= n; i++) {
        if (p_lua_tolstring) {
            size_t len = 0;
            const char *s = p_lua_tolstring(L, i, &len);
            if (s) {
                [parts addObject:[[NSString alloc] initWithBytes:s
                                                          length:len
                                                        encoding:NSUTF8StringEncoding]];
            } else {
                [parts addObject:@"nil"];
            }
        }
    }

    NSString *line = [parts componentsJoinedByString:@"\t"];
    if (gOnLog) gOnLog(line);
    return 0;
}

void execLua(NSString *code) {
    if (!gRobloxLuaState) {
        if (gOnLog) gOnLog(@"no state");
        return;
    }

    if (!p_luaL_loadbuffer || !p_lua_pcall) {
        if (gOnLog) gOnLog(@"symbols missing");
        return;
    }

    if (p_lua_getglobal && p_lua_pushcclosure && p_lua_setglobal) {
        p_lua_getglobal(gRobloxLuaState, "print");
        if (p_lua_settop) p_lua_settop(gRobloxLuaState, -2);
        p_lua_pushcclosure(gRobloxLuaState, lua_print, 0);
        p_lua_setglobal(gRobloxLuaState, "print");
    }

    int st = p_luaL_loadbuffer(gRobloxLuaState,
                               code.UTF8String,
                               code.length,
                               "@ollie");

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
        if (gOnLog) gOnLog(@"✓ ran");
    }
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
                           dispatch_get_main_queue(), ^{
                showExecutorUI();
            });
        });
    }
}
