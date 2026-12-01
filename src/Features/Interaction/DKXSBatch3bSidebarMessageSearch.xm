//
//  DKXSBatch3bSidebarMessageSearch.xm
//  DYxs — 第 3 批 staging（尚未并入 DYxs 源码）
//  移植自上游 Wtrwx/DYYY（head 49867e1，2026-10-25）DYYY.xm，类/函数前缀 DYYY -> DKXS，
//  设置键 DYYY* -> DKXS*。抖音类名、ivar 名、accessibilityLabel 文案保持原样。
//  本文件不 import 上游 AwemeHeaders.h；只用 UIKit + objc/runtime + 最小前置声明。
//  详见同目录 REPORT.md（冲突核查、删减说明、布局建议）。
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 最小接口声明：以下被 hook 的类在本文件内读写 UIView/NSObject 成员（hidden、alpha、superview、subviews、tag、window 等）或调用同文件 %new 方法，
// 原先只有 Logos 前置声明，编译器找不到这些成员；基类按视图身份声明为 UIView（模型类为 NSObject），不 import DouyinHeaders。
@interface ACCStickerContainerView : UIView
@end
@interface AFDSkylightCellBubble : UIView
@end
@interface AWEFeedUnfollowFamiliarFollowAndDislikeView : UIView
@end
@interface AWEHPDiscoverFeedEntranceView : UIView
@end
@interface AWEHPSearchBubbleEntranceView : UIView
@end
@interface AWEHPTopTabItemBadgeContentView : UIView
@end
@interface AWEIMFansGroupTopDynamicDomainTemplateView : UIView
@end
@interface AWEIMInputActionBarInteractor : UIView
@end
@interface AWEIMMessageTabSideBarView : UIView
@end
@interface AWELeftSideBarEntranceView : UIView
@end
@interface AWELiveAutoEnterStyleAView : UIView
@end
@interface AWELiveFeedLabelTagView : UIView
@end
@interface AWELiveFeedStatusLabel : UIView
@end
@interface AWELiveStatusIndicatorView : UIView
@end
@interface AWENearbySkyLightCapsuleView : UIView
@end
@interface AWEPlayInteractionLiveExtendGuideView : UIView
@end
@interface AWEPlayInteractionSearchAnchorView : UIView
@end
@interface AWEPlayInteractionStrongifyShareContentView : UIView
@end
@interface AWEProfileMixItemCollectionViewCell : UIView
@end
@interface AWESearchEntranceView : UIView
@end
@interface AWELeftSideBarModel : NSObject
@end
// 上游 AwemeHeaders.h 中 AWELeftSideBarModuleModel / AWELeftSideBarItemModel 的声明：
// 本文件以 id 接收模块/条目对象，ARC 下调用未声明的方法会报
// "no known instance method for selector"（见 run 41512492199），故在此补最小声明。
@interface AWELeftSideBarModuleModel : NSObject
- (NSArray *)items;
- (NSString *)moduleID;
- (void)setItems:(NSArray *)items;
@end
@interface AWELeftSideBarItemModel : NSObject
- (NSString *)businessType;
@end

#define DKXSGetBool(key) [[NSUserDefaults standardUserDefaults] boolForKey:key]

%hook AFDSkylightCellBubble
- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideAvatarBubble")) {
        [self removeFromSuperview];
    }
    %orig;
}
%end

%hook AWEIMMessageTabOptPushBannerView

- (instancetype)initWithFrame:(CGRect)frame {
    if (DKXSGetBool(@"DKXSHidePushBanner")) {
        return %orig(CGRectMake(frame.origin.x, frame.origin.y, 0, 0));
    }
    return %orig;
}

%end

%hook AWEIMMessageTabSideBarView
- (void)layoutSubviews {
    %orig;

    if (!DKXSGetBool(@"DKXSHideMessageTabRedPacket")) {
        return;
    }

    UIView *parentView = self.superview;
    if (!parentView) {
        return;
    }

    NSArray<UIView *> *siblings = [parentView.subviews copy];
    if (siblings.count <= 1) {
        return;
    }

    for (UIView *subview in siblings) {
        if (subview != self) {
            [subview removeFromSuperview];
        }
    }
}
%end

%hook AWEProfileNavigationButton
- (void)setupUI {

    if (DKXSGetBool(@"DKXSHideButton")) {
        return;
    }
    %orig;
}
%end

%hook AWEFeedUnfollowFamiliarFollowAndDislikeView
- (void)showUnfollowFamiliarView {
    if (DKXSGetBool(@"DKXSHideFamiliar")) {
        self.hidden = YES;
        return;
    }
    %orig;
}
%end

%hook AWEPlayInteractionStrongifyShareContentView

- (void)layoutSubviews {
    %orig;
    if (DKXSGetBool(@"DKXSHideShareContentView")) {
        UIView *parentView = self.superview;
        if (parentView) {
            parentView.hidden = YES;
        } else {
            self.hidden = YES;
        }
    }
}

%end

%hook AWELeftSideBarEntranceView

- (void)layoutSubviews {
    %orig;

}

%end

%hook AWEIMSkylightListView
- (void)setFrame:(CGRect)frame {
    if (DKXSGetBool(@"DKXSHideAvatarList")) {
        CGFloat scale = [UIScreen mainScreen].scale ?: 2.0;
        CGFloat minH = MAX(1.0 / scale, 0.5);
        frame.size.height = minH;
    }
    %orig(frame);
}
%end

%hook AWEHPSearchBubbleEntranceView
- (void)layoutSubviews {
    %orig;

    if (DKXSGetBool(@"DKXSHideSearchBubble")) {
        [self removeFromSuperview];
        return;
    }
}

%end

%hook AWEPlayInteractionSearchAnchorView

- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideInteractionSearch")) {
        [self removeFromSuperview];
        return;
    }
    %orig;
}

%end

%hook AWEDiscoverFeedEntranceView
- (id)init {
    if (DKXSGetBool(@"DKXSHideInteractionSearch")) {
        return nil;
    }
    return %orig;
}
%end

%hook AWESearchEntranceView

- (void)layoutSubviews {

    if (DKXSGetBool(@"DKXSHideSearchEntrance")) {
        self.hidden = YES;
        return;
    }
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"DKXSHideSearchEntranceIndicator"]) {
        static char kDKXSSearchIndicatorKey;
        NSArray *indicatorViews = objc_getAssociatedObject(self, &kDKXSSearchIndicatorKey);
        if (!indicatorViews) {
            NSMutableArray *tmp = [NSMutableArray array];
            for (UIView *subviews in self.subviews) {
                if ([subviews isKindOfClass:%c(UIImageView)] && [NSStringFromClass([((UIImageView *)subviews).image class]) isEqualToString:@"_UIResizableImage"]) {
                    [tmp addObject:subviews];
                }
            }
            indicatorViews = [tmp copy];
            objc_setAssociatedObject(self, &kDKXSSearchIndicatorKey, indicatorViews, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }

        for (UIImageView *imgView in indicatorViews) {
            imgView.hidden = YES;
        }
    }

    %orig;
}

%end

%hook AWEHPDiscoverFeedEntranceView

- (void)layoutSubviews {
    %orig;

    if (DKXSGetBool(@"DKXSHideDiscover")) {
        UIView *firstSubview = self.subviews.firstObject;
        if ([firstSubview isKindOfClass:[UIImageView class]]) {
            ((UIImageView *)firstSubview).image = nil;
        }
    }
}

%end

%hook ACCStickerContainerView
- (void)layoutSubviews {
    %orig;
    if (DKXSGetBool(@"DKXSHideSearchSame")) {
        [self removeFromSuperview];
    }
}
%end

%hook AWENewLiveSkylightViewController

- (void)showSkylight:(BOOL)arg0 animated:(BOOL)arg1 actionMethod:(unsigned long long)arg2 {
    if (DKXSGetBool(@"DKXSHideLiveView")) {
        return;
    }
    %orig(arg0, arg1, arg2);
}

- (void)updateIsSkylightShowing:(BOOL)arg0 {
    if (DKXSGetBool(@"DKXSHideLiveView")) {
        %orig(NO);
    } else {
        %orig(arg0);
    }
}

%end

%hook AWELiveSkylightViewModel

- (id)dataSource {
	BOOL DKXSHideConcernCapsuleView = DKXSGetBool(@"DKXSHideConcernCapsuleView");
	if (DKXSHideConcernCapsuleView) {
		return nil;
	}
	return %orig;
}

- (void)setDataSource:(id)dataSource {
	BOOL DKXSHideConcernCapsuleView = DKXSGetBool(@"DKXSHideConcernCapsuleView");
	if (DKXSHideConcernCapsuleView) {
		%orig(nil);
		return;
	}
	%orig;
}

%end

%hook AWELiveAutoEnterStyleAView

- (void)layoutSubviews {
    %orig;

    if (DKXSGetBool(@"DKXSHideLiveView")) {
        self.hidden = YES;
        return;
    }
}

%end

%hook AWENearbyFullScreenViewModel

- (void)setShowSkyLight:(id)arg1 {
    if (DKXSGetBool(@"DKXSHideMenuView")) {
        arg1 = nil;
    }
    %orig(arg1);
}

- (void)setHaveSkyLight:(id)arg1 {
    if (DKXSGetBool(@"DKXSHideMenuView")) {
        arg1 = nil;
    }
    %orig(arg1);
}

%end

%hook AWENearbySkyLightCapsuleView
- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideNearbyCapsuleView")) {
        [self removeFromSuperview];
        return;
    }
    %orig;
}
%end

%hook AWELiveFeedStatusLabel
- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideEnterLive")) {
        UIView *parentView = self.superview;
        UIView *grandparentView = parentView.superview;

        if (grandparentView) {
            grandparentView.hidden = YES;
            return;
        } else if (parentView) {
            parentView.hidden = YES;
            return;
        } else {
            self.hidden = YES;
            return;
        }
    }
    %orig;
}
%end

%hook AWELiveFeedLabelTagView
- (void)layoutSubviews {

    if (DKXSGetBool(@"DKXSHideLiveCapsuleView")) {
        UIView *parentView = self.superview;
        if (parentView) {
            parentView.hidden = YES;
            return;
        } else {
            self.hidden = YES;
            return;
        }
    }
    %orig;
}

%end

%hook AWEPlayInteractionLiveExtendGuideView
- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideLiveCapsuleView")) {
        [self removeFromSuperview];
        return;
    }
    %orig;
}
%end

%hook AWEHPTopTabItemBadgeContentView
- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideConcernCapsuleView")) {
        self.hidden = YES;
        return;
    }
    %orig;
}
%end

%hook AWEIMFansGroupTopDynamicDomainTemplateView
- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideGroupShop")) {
        self.hidden = YES;
        return;
    }
    %orig;
}
%end

%hook AWEIMCellLiveStatusContainerView

- (void)p_initUI {
    if (!DKXSGetBool(@"DKXSHideGroupLiveIndicator"))
        %orig;
}
%end

%hook AWELiveStatusIndicatorView

- (void)layoutSubviews {
    if (DKXSGetBool(@"DKXSHideGroupLiveIndicator")) {
        self.hidden = YES;
        return;
    }
    %orig;
}
%end

%hook AWEIMInputActionBarInteractor

- (void)p_setupUI {
    if (DKXSGetBool(@"DKXSHideGroupInputActionBar")) {
        self.hidden = YES;
        return;
    }
    %orig;
}
%end

%hook AWEProfileMixItemCollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (DKXSGetBool(@"DKXSHidePostView")) {
        if ([self.accessibilityLabel isEqualToString:@"私密作品"]) {
            self.hidden = YES;
            return;
        }
    }
}
%end

%hook AWEProfilePublishGuideCollectionViewCell

- (void)didMoveToSuperview {
    %orig;
    if (DKXSGetBool(@"DKXSHidePostView")) {
        if ([(UIView *)self superview]) {
            [(UIView *)self setHidden:YES];
        }
    }
}

%end

%hook AWEUserProfileUGCTaskCardStyleListCollectionViewCell
- (BOOL)shouldShowPublishGuide {
    if (DKXSGetBool(@"DKXSHidePostView")) {
        return NO;
    }
    return %orig;
}
%end

%hook AWEProfileRichEmptyView

- (void)setTitle:(id)title {
    if (DKXSGetBool(@"DKXSHidePostView")) {
        return;
    }
    %orig(title);
}

- (void)setDetail:(id)detail {
    if (DKXSGetBool(@"DKXSHidePostView")) {
        return;
    }
    %orig(detail);
}
%end



%ctor {
    %init;
}
