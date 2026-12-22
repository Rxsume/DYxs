// 项目许可见 LICENSE，第三方声明见 NOTICE。
#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSString *DY778FCDay(NSDate *date);
FOUNDATION_EXPORT BOOL DY778FCObserveURL(id url);
FOUNDATION_EXPORT BOOL DY778FCSubmission(id url,NSString *method);
FOUNDATION_EXPORT NSDictionary *DY778FCParameters(id url,id raw);
FOUNDATION_EXPORT NSDictionary *DY778FCBody(id raw);
NSArray<NSDictionary *> *DY778FCRoster(id body);
FOUNDATION_EXPORT NSDictionary *DY778FCState(id body);
FOUNDATION_EXPORT BOOL DY778FCSucceeded(id body);
FOUNDATION_EXPORT NSDictionary *DY778FCTemplate(id url,NSString *method,NSDictionary *parameters,id body,NSDate *date);
FOUNDATION_EXPORT NSDictionary *DY778FCRequest(NSDictionary *protocol,NSString *anchor,NSDate *date);
NSArray<NSString *> *DY778FCDue(NSDictionary *plan,NSDate *date,BOOL active);

FOUNDATION_EXPORT NSDictionary *DY778FCBusinessBody(id body);
FOUNDATION_EXPORT NSDictionary *DY778FCOfficialProtocol(NSString *anchor);
FOUNDATION_EXPORT NSDictionary *DY778FCCalendarRequest(NSString *anchor,NSDate *date);
FOUNDATION_EXPORT NSDictionary *DY778FCCalendarState(id body,NSString *anchor,NSDate *date);
FOUNDATION_EXPORT NSDictionary *DY778FCFreeContext(id schema);

FOUNDATION_EXPORT NSDictionary *DY778FCManagementPage(id body);
FOUNDATION_EXPORT NSArray *DY778FCVisibleMembers(NSArray *entries,NSArray *selected,NSString *query);
FOUNDATION_EXPORT NSString *DY778FCMemberDisplayDetail(NSDictionary *entry);
FOUNDATION_EXPORT BOOL DY778FCRosterURL(id url);
