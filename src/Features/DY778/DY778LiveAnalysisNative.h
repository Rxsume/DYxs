// 项目许可见 LICENSE，第三方声明见 NOTICE。
// DYxs 裁剪版：仅原生 GET 通道（见 .m 说明），无数据分析消息观察。
#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSString *DY778LANativeAPIOrigin(void);
FOUNDATION_EXPORT NSString *DY778LANativeSecUserID(void);
FOUNDATION_EXPORT BOOL DY778LANativeGet(NSString *path, NSDictionary *params, NSTimeInterval timeout, void (^reply)(id,NSError *), id *task);
FOUNDATION_EXPORT void DY778LANativeCancel(id task);
