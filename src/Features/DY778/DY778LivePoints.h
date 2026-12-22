// 项目许可见 LICENSE，第三方声明见 NOTICE。
#import <UIKit/UIKit.h>
FOUNDATION_EXPORT void DY778LivePointsBind(UIViewController *host,NSString *room);
FOUNDATION_EXPORT void DY778LivePointsUnbind(UIViewController *host);
FOUNDATION_EXPORT void DY778LivePointsRegisterPanel(UIViewController *source, UIViewController *panel);
FOUNDATION_EXPORT void DY778LivePointsPauseOrUnbind(UIViewController *host);

FOUNDATION_EXPORT NSString *DY778LivePointsStatus(void);
