// RbxOffsets.h — ژمارەکانی هەر build لێرەن. لە هەر ئەپدەیتێک ڕۆبلۆکس دووبارە dump بکە.
#pragma once
#include <stdint.h>
#include <stddef.h>

/* ئامانج: com.roblox.robloxmobile 2.750.2040، RobloxLib arm64 (__TEXT vmaddr 0x0)
   لە IDA: RobloxLib بکەرەوە، luau_load بدۆزەرەوە لە ڕێی string "bytecode version mismatch"
   لە ناو deserializer، image base کەم بکەرەوە، RVA لێرە دابنێ. */

#define RBX_RVA_LUAU_LOAD        0x18d2930  /* int luau_load(L, chunk, data, len, env) */
#define RBX_RVA_LUA_NEWTHREAD    0x18af96c
#define RBX_RVA_LUA_GETTOP       0x18afa78
#define RBX_RVA_LUA_SETTOP       0x18afa8c
#define RBX_RVA_LUA_TOLSTRING    0x18b0620
#define RBX_RVA_TASK_SPAWN       0x23f5664  /* int task.spawn(lua_State*) */
#define RBX_RVA_TASK_DEFER       0x23f51c4  /* int task.defer(lua_State*) */

/* lua_State -> ExtraSpace -> identity/capabilities، 2.750.2040 */
#define RBX_LUA_EXTRASPACE_OFF   0x60
#define RBX_ES_IDENTITY_OFF      0x78
#define RBX_ES_CAPS_OFF          0x40
#define RBX_EXECUTOR_IDENTITY    8
#define RBX_EXECUTOR_CAPS        0x203fffffffffff3fULL

/* opcode ـی ڕۆبلۆکس = (canonical Luau opcode * 227) & 0xff */
#define RBX_OPCODE_ENCODE_KEY    227
