// Executor.m — جێگرەوەی تەواو. Executor.h وەک خۆی.
#import "Executor.h"
#import <substrate.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <Foundation/Foundation.h>

#include <string.h>
#include <stdint.h>
#include <unistd.h>

#include "RbxOffsets.h"
#include "luau_compile.h"

void *gRobloxLuaState = NULL;
void (^gOnLog)(NSString *msg) = nil;

typedef int  (*t_luau_load)(void *, const char *, const char *, size_t, int);
typedef void *(*t_newthread)(void *);
typedef int  (*t_gettop)(void *);
typedef void (*t_settop)(void *, int);
typedef const char *(*t_tolstring)(void *, int, size_t *);
typedef int  (*t_task)(void *);

static t_luau_load p_luau_load = NULL;
static t_newthread p_newthread = NULL;
static t_gettop    p_gettop = NULL;
static t_settop    p_settop = NULL;
static t_tolstring p_tolstring = NULL;
static t_task      p_task_spawn = NULL;
static t_task      p_task_defer = NULL;

static NSMutableArray<NSString *> *gQueue = nil;
static NSMutableString *gPendingLog = nil;
static volatile BOOL gHooked = NO;
static __thread BOOL tls_draining = NO;

static void drainOnVM(void);

/* ---------- لۆگ ---------- */

static void logLine(NSString *msg) {
    NSLog(@"[ollie] %@", msg);

    if (!gPendingLog) gPendingLog = [NSMutableString new];
    @synchronized (gPendingLog) {
        [gPendingLog appendFormat:@"%@\n", msg];
        if (gPendingLog.length > 65536) [gPendingLog setString:@""];
    }

    if (gOnLog) {
        NSString *all = nil;
        @synchronized (gPendingLog) {
            all = [gPendingLog copy];
            [gPendingLog setString:@""];
        }
        for (NSString *line in [all componentsSeparatedByString:@"\n"]) {
            if (line.length) gOnLog(line);
        }
    }
}

/* ---------- یارمەتی میمۆری سەلامەت ---------- */

static int safeRead(uintptr_t addr, void *out, size_t n) {
    vm_size_t got = 0;
    kern_return_t kr = vm_read_overwrite(mach_task_self(),
                                         (vm_address_t)addr,
                                         (vm_size_t)n,
                                         (vm_address_t)(uintptr_t)out,
                                         &got);
    return (kr == KERN_SUCCESS && got == n);
}

static void safeWrite(uintptr_t addr, const void *src, size_t n) {
    vm_write(mach_task_self(),
             (vm_address_t)addr,
             (vm_offset_t)(uintptr_t)src,
             (mach_msg_type_number_t)n);
}

/* ---------- base ـی بینایی ---------- */

static uintptr_t rbxBase(void) {
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "RobloxLib.framework/RobloxLib"))
            return (uintptr_t)_dyld_get_image_header(i);
    }
    return 0;
}

/* ---------- identity ---------- */

static void setThreadIdentity(void *L) {
    uintptr_t es = 0;
    if (!safeRead((uintptr_t)L + RBX_LUA_EXTRASPACE_OFF, &es, sizeof(es)) || !es)
        return;

    int32_t oldId = 0;
    safeRead(es + RBX_ES_IDENTITY_OFF, &oldId, sizeof(oldId));

    int32_t id = RBX_EXECUTOR_IDENTITY;
    uint64_t caps = RBX_EXECUTOR_CAPS;
    safeWrite(es + RBX_ES_IDENTITY_OFF, &id, sizeof(id));
    safeWrite(es + RBX_ES_CAPS_OFF, &caps, sizeof(caps));

    logLine([NSString stringWithFormat:@"identity %d -> %d (es=%p)", oldId, id, (void *)es]);
}

/* ---------- جێبەجێکردن لەسەر VM thread ---------- */

static void runOnVM(NSString *src, int savedTop) {
    void *bc = NULL;
    size_t len = 0;

    if (ollie_compile_luau(src.UTF8String, src.length, &bc, &len) != 0) {
        logLine(@"compile failed");
        return;
    }

    void *T = p_newthread ? p_newthread(gRobloxLuaState) : NULL;
    if (!T) {
        free(bc);
        logLine(@"lua_newthread returned null");
        return;
    }

    setThreadIdentity(T);

    int rc = p_luau_load(T, "@ollie", (const char *)bc, len, 0);
    free(bc);

    if (rc != 0) {
        const char *err = p_tolstring ? p_tolstring(T, -1, NULL) : NULL;
        logLine([NSString stringWithFormat:@"luau_load error: %s", err ? err : "?"]);
        p_settop(gRobloxLuaState, savedTop);
        return;
    }

    int drc = p_task_spawn ? p_task_spawn(T)
                           : (p_task_defer ? p_task_defer(T) : -1);

    p_settop(gRobloxLuaState, savedTop);
    logLine([NSString stringWithFormat:@"scheduled %lu bytes (spawn rc=%d)",
             (unsigned long)src.length, drc]);
}

static void drainOnVM(void) {
    if (tls_draining || !gRobloxLuaState || !gQueue) return;
    if (gQueue.count == 0) return;
    if (!p_newthread || !p_luau_load || !p_settop) return;

    tls_draining = YES;

    for (;;) {
        NSString *src = nil;
        @synchronized (gQueue) {
            if (gQueue.count == 0) break;
            src = gQueue.firstObject;
            [gQueue removeObjectAtIndex:0];
        }
        int saved = p_gettop ? p_gettop(gRobloxLuaState) : 0;
        runOnVM(src, saved);
    }

    tls_draining = NO;
}

/* ---------- hooks ---------- */

static int hk_luau_load(void *L, const char *chunk, const char *data, size_t len, int env) {
    if (!gRobloxLuaState && L) {
        gRobloxLuaState = L;
        logLine([NSString stringWithFormat:@"lua_State captured: %p", L]);
    }
    if (gRobloxLuaState) drainOnVM();
    return p_luau_load(L, chunk, data, len, env);
}

static int hk_task_spawn(void *L) {
    if (gRobloxLuaState) drainOnVM();
    return p_task_spawn(L);
}

static int hk_task_defer(void *L) {
    if (gRobloxLuaState) drainOnVM();
    return p_task_defer(L);
}

static void installHooks(void) {
    uintptr_t base = rbxBase();
    if (!base) return;

    p_luau_load  = (t_luau_load)(base + RBX_RVA_LUAU_LOAD);
    p_newthread  = (t_newthread)(base + RBX_RVA_LUA_NEWTHREAD);
    p_gettop     = (t_gettop)(base + RBX_RVA_LUA_GETTOP);
    p_settop     = (t_settop)(base + RBX_RVA_LUA_SETTOP);
    p_tolstring  = (t_tolstring)(base + RBX_RVA_LUA_TOLSTRING);
    p_task_spawn = (t_task)(base + RBX_RVA_TASK_SPAWN);
    p_task_defer = (t_task)(base + RBX_RVA_TASK_DEFER);

    uint32_t insn = 0;
    if (!safeRead((uintptr_t)p_luau_load, &insn, sizeof(insn)) || insn == 0) {
        logLine(@"luau_load unreadable — RVAs are for a different Roblox build");
        return;
    }
    logLine([NSString stringWithFormat:@"luau_load %p first insn %08x",
             p_luau_load, insn]);

    void *orig = NULL;
    MSHookFunction((void *)p_luau_load, (void *)hk_luau_load, &orig);
    p_luau_load = (t_luau_load)orig;
    if (!p_luau_load) { logLine(@"MSHookFunction(luau_load) failed"); return; }

    orig = NULL;
    MSHookFunction((void *)p_task_spawn, (void *)hk_task_spawn, &orig);
    p_task_spawn = (t_task)orig;

    orig = NULL;
    MSHookFunction((void *)p_task_defer, (void *)hk_task_defer, &orig);
    p_task_defer = (t_task)orig;

    gHooked = YES;
    logLine(@"hooks installed: luau_load capture + task.spawn/defer drain");
}

/* ---------- گشتی ---------- */

void startExecutorHooks(void) {
    @autoreleasepool {
        if (!gQueue) gQueue = [NSMutableArray new];
        logLine(@"=== ollie exec boot ===");

        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            for (int i = 0; i < 600 && !gHooked; i++) {
                if (rbxBase()) installHooks();
                if (gHooked) break;
                usleep(100000);
            }
            if (!gHooked) logLine(@"gave up waiting for RobloxLib");
        });
    }
}

void execLua(NSString *code) {
    if (!code.length) return;
    if (!gQueue) gQueue = [NSMutableArray new];

    if (gOnLog && gPendingLog.length) {
        @synchronized (gPendingLog) {
            NSString *all = [gPendingLog copy];
            [gPendingLog setString:@""];
            for (NSString *line in [all componentsSeparatedByString:@"\n"])
                if (line.length) gOnLog(line);
        }
    }

    if (!gRobloxLuaState) {
        logLine(@"no lua_State yet — enter a game, hook fires on first luau_load");
        return;
    }

    @synchronized (gQueue) { [gQueue addObject:[code copy]]; }
    logLine([NSString stringWithFormat:@"queued %lu bytes", (unsigned long)code.length]);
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
