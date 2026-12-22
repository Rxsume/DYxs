// 项目许可见 LICENSE，第三方声明见 NOTICE。
#import <UIKit/UIKit.h>
FOUNDATION_EXPORT NSNotificationName const DY778FansCheckinChanged;
FOUNDATION_EXPORT void DY778StartFansCheckin(void);
FOUNDATION_EXPORT NSDictionary *DY778FansCheckinSnapshot(void);
FOUNDATION_EXPORT BOOL DY778FansCheckinRemoveMember(NSString *account,NSUInteger generation,NSString *uid);
FOUNDATION_EXPORT BOOL DY778FansCheckinSave(NSString *account,NSUInteger generation,NSArray *selected,NSInteger minutes,BOOL enabled);

FOUNDATION_EXPORT void DY778PresentFansCheckin(UIViewController *source);
FOUNDATION_EXPORT NSString *DY778FansCheckinGuide(void);
NSArray<NSArray<NSString *> *> *DY778FansCheckinStages(void);

FOUNDATION_EXPORT void DY778FansCheckinObserveContext(id schema);

FOUNDATION_EXPORT void DY778FansRosterInstall(void);
FOUNDATION_EXPORT void DY778FansCheckinLearnRoster(NSString *account,NSUInteger generation,id url,id body);

FOUNDATION_EXPORT void DY778FansCheckinRefreshRoster(NSString *account,NSUInteger generation,void (^completion)(BOOL complete,NSString *message));
FOUNDATION_EXPORT void DY778FansCheckinCatchUp(NSString *account, NSUInteger generation);
