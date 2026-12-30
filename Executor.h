#import <Foundation/Foundation.h>

extern void *gRobloxLuaState;
extern void (^gOnLog)(NSString *msg);

void execLua(NSString *code);
void startExecutorHooks(void);
void showExecutorUI(void);
void hideExecutorUI(void);
