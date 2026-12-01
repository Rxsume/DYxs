//
//  DKElementStackHooks.xm
//  DYxs
//
//  播放交互层元素栈的统一布局入口：右侧互动区、左侧昵称文案、长按复制与播放页精简共用一处 layoutSubviews，
//  各自判定是不是自己的栈。新增作用于元素栈的功能在这里追加一行。
//  行内新增子视图时让所在栈重排一次，入口按行的新内容重新应用。
//
//  0.6.9.104 恢复：101 删 DKXS 缩放组时把本文件整删，误伤原生入口（收缩/发布时间地区/长按复制等
//  ApplyStack 全部失去调用方）。本次只恢复原生部分，DKXS 缩放段不回来。
//

#import "DouyinHeaders.h"
#import "DKInfoAppearance.h"
#import "DKInfoLongPressCopy.h"
#import "DKInteractionAppearance.h"
#import "DKPlaybackClean.h"
#import "DKPublishInfo.h"
#import "DKRelatedBarBackground.h"
#import "DKRelatedBarOffset.h"
#import "DKInteractionCollapse.h"

%hook AWEElementStackView

- (void)layoutSubviews {
    // 行的显隐在布局前落定，栈按最终的可见行排布一次。
    DKPlaybackCleanApplyStack(self);
    %orig;
    DKInteractionAppearanceApplyStack(self);
    DKInfoAppearanceApplyStack(self);
    DKInfoLongPressCopyApplyStack(self);
    DKPublishInfoApplyStack(self);
    DKRelatedBarOffsetApplyStack(self);
    DKRelatedBarBackgroundApplyStack(self);
    DKInteractionCollapseApplyStack(self);
}

%end

%hook AWEBaseElementView

// 元素在已有行内换内容时（如解除静音后「取消静音」换成音乐组件）行尺寸不变，抖音不重排栈。
- (void)didAddSubview:(UIView *)subview {
    %orig;
    UIView *stack = self.superview;
    if ([stack isKindOfClass:%c(AWEElementStackView)]) [stack setNeedsLayout];
}

%end
