//
//  DKPlaybackResume.h
//  DYxs
//
//  回前台自动恢复播放：切后台回来后若推荐页播放器停住，补一次抖音
//  自己的 playIfActive 触发。事件随摇一摇导出带出（见 DKDebugEntry.xm）。
//

#ifndef DKPlaybackResume_h
#define DKPlaybackResume_h

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

NSString *DKPlaybackResumeText(void);

#ifdef __cplusplus
}
#endif

#endif /* DKPlaybackResume_h */
