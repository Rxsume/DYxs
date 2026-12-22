// 项目许可见 LICENSE，第三方声明见 NOTICE。
// DYxs 裁剪版：仅通用 helpers（见 .m 说明），无特别关注业务模型。
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
id _Nullable DY778RadarRead(id _Nullable object, NSString *key);
id _Nullable DY778RadarFirst(id _Nullable object, NSArray<NSString *> *keys);
FOUNDATION_EXPORT NSString *DY778RadarString(id _Nullable value);
NSNumber * _Nullable DY778RadarCount(id _Nullable value);
FOUNDATION_EXPORT BOOL DY778RadarIdentifier(id _Nullable value);
FOUNDATION_EXPORT BOOL DY778RadarSet(id _Nullable object, NSString *key, id _Nullable value);
FOUNDATION_EXPORT BOOL DY778RadarHasMethod(id _Nullable receiver, NSString *selector, const char *returns, const char *arguments);
id _Nullable DY778RadarCall(id _Nullable receiver, NSString *selector, NSArray *arguments);
NSError *DY778RadarError(NSInteger code, NSString *message);
NS_ASSUME_NONNULL_END
