//
//  DKUpdateBlock.h
//  DYxs
//
//  屏蔽 App 更新：独立开关开启后，抖音版本检查不再弹出更新提示。
//  事件随摇一摇导出带出（见 DKDebugEntry.xm）。
//

#ifndef DKUpdateBlock_h
#define DKUpdateBlock_h

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

NSString *DKUpdateBlockText(void);

#ifdef __cplusplus
}
#endif

#endif /* DKUpdateBlock_h */
