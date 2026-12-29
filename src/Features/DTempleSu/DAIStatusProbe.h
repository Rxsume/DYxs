#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 三个通行凭证的真实状态检测。全部读客户端自己的运行时状态，不猜、不写死。
FOUNDATION_EXPORT BOOL DTCheckAccountActive(void);   ///< 当前是否已登录抖音账号（读到 userID 才算）
FOUNDATION_EXPORT BOOL DTCheckGrouponActive(void);   ///< 团购能力是否在当前客户端可用
FOUNDATION_EXPORT BOOL DTCheckPayActive(void);       ///< 支付能力是否在当前客户端可用

/// 账号标识（已登录时是 UID，未登录为 nil），给页面显示用
FOUNDATION_EXPORT NSString *_Nullable DTCheckAccountIdentifier(void);

/// 团购 / 支付能力对应的宿主类名，方便排查
FOUNDATION_EXPORT NSString *_Nullable DTCheckGrouponClass(void);
FOUNDATION_EXPORT NSString *_Nullable DTCheckPayClass(void);

NS_ASSUME_NONNULL_END
