// 项目许可见 LICENSE，第三方声明见 NOTICE。
#import "DY778RadarNetwork.h"

FOUNDATION_EXPORT void DY778LiveRequestChecked(NSString *url, NSString *method, NSDictionary *parameters, NSString *owner, DY778RadarIsCurrent guard, DY778RadarReply completion);

FOUNDATION_EXPORT void DY778LiveRequestWithSubmission(NSString *url, NSString *method, NSDictionary *parameters, NSString *owner, DY778RadarIsCurrent guard, DY778RadarIsCurrent beginSubmission, DY778RadarReply completion);
FOUNDATION_EXPORT void DY778LiveRequest(NSString *url, NSString *method, NSDictionary *parameters, NSString *owner, DY778RadarReply completion);
