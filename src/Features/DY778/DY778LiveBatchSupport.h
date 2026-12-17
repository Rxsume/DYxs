//
//  DY778LiveBatchSupport.h
//  DYxs — DY778 1.1-7 直播批（灯牌助手 / 粉丝团自动签到 / 直播自动领积分）
//  的 DYxs 侧支撑层。上游三个功能由 LiveTools 面板驱动，并依赖
//  LiveIdentity（游客身份）/ LiveTools / LiveEntries / LiveOverlays /
//  QuickSettings 框架；DYxs 不合并这些子系统（无游客身份、无直播悬浮
//  入口面板），这里只提供上游代码实际调用的符号的等价最小实现：
//  - 身份类守卫恒为「本人身份、无暂停」：DYxs 没有游客模式，不存在
//    上游需要拦截的游客自动化场景；PerformForRoom 直接执行动作。
//  - OwnerIsCurrent / IsRoomVisible 按上游可见性判据复刻（窗口、遮挡、
//    可见比例、应用前台），另加 presentedViewController 检查：DYxs 设置
//    面板盖住直播间时视为不可见，领积分随之暂停。
//  - 菜单/面板可见类查询恒 NO：DYxs 没有上游直播助手面板，领积分的
//    面板暂停改由上面的 presentedViewController 检查覆盖。
//  触发：hook IESLiveAudienceViewController 进房/离房（与福袋同一组
//  selector，DY778Hook 链式叠加、只装一次），进房调
//  DY778LampRefresh + DY778LivePointsBind，离房调 Deactivate/Unbind。
//

#import <UIKit/UIKit.h>

FOUNDATION_EXPORT void DY778InstallLiveBatchHooks(void);

// 以下符号名与上游一致，供上游 Lamp/LivePoints 源码原样调用。
FOUNDATION_EXPORT BOOL DY778LiveIdentityAutomaticActionsPaused(void);
FOUNDATION_EXPORT BOOL DY778LiveIdentityBlocksAutomationForRoom(NSString *roomID);
FOUNDATION_EXPORT BOOL DY778LiveIdentityGuestForRoom(NSString *roomID);
FOUNDATION_EXPORT BOOL DY778LiveIdentityHasRoom(NSString *roomID);
FOUNDATION_EXPORT void DY778LiveIdentityPerformForRoom(NSString *roomID, BOOL guest, dispatch_block_t action);
FOUNDATION_EXPORT BOOL DY778LiveToolsStealthActive(void);
FOUNDATION_EXPORT BOOL DY778LiveToolsOwnerIsCurrent(UIViewController *owner, NSString *roomID);
FOUNDATION_EXPORT BOOL DY778LiveToolsIsRoomVisible(NSString *roomID);
FOUNDATION_EXPORT BOOL DY778LiveEntriesMenuVisible(UIViewController *host);
FOUNDATION_EXPORT BOOL DY778LiveAssistantPanelIsPresented(UIViewController *host);
FOUNDATION_EXPORT BOOL DY778QuickOwnsController(UIViewController *controller);
