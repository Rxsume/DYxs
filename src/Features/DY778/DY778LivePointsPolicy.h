// 项目许可见 LICENSE，第三方声明见 NOTICE。
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

enum { DY778LivePointsMaxMinutes = 1440 };
FOUNDATION_EXPORT NSUInteger DY778LivePointsMinutes(double value);
FOUNDATION_EXPORT BOOL DY778LivePointsParseMinutes(NSString *text, NSUInteger * _Nullable minutes);

id _Nullable DY778LivePointsNormalizeResponse(id _Nullable response);

NSDictionary * _Nullable DY778LivePointsParse(id _Nullable response);

NSNumber * _Nullable DY778LivePointsReceipt(id _Nullable response, NSString * _Nullable boxID);
FOUNDATION_EXPORT NSString *DY778LivePointsDay(NSDate *date);
NS_ASSUME_NONNULL_END
