// 个人主页悬浮功能菜单（DySkin 1.6.2 新增2 的行为重写）。
// 自己主页右/左侧悬浮一枚玻璃按钮：轻点展开功能卡（全部功能 + 原生功能区快捷项），
// 长按拖动、松手自动吸边；点卡外收起。默认关，受「主题与美化」总开关门控。
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "DKKeys.h"
#import "DKSettings.h"
#import "DouyinHeaders.h"

static BOOL DKFMOn(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    return [defaults boolForKey:DKKeyDySkinEnabled] && [defaults boolForKey:DKKeyFloatMenuEnabled];
}

static char kDKFMButtonKey;
static char kDKFMCardKey;
static char kDKFMShadeKey;

static NSArray<UIView *> *DKFMAllViews(UIView *root) {
    NSMutableArray<UIView *> *result = [NSMutableArray array];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count > 0) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        [result addObject:view];
        [stack addObjectsFromArray:view.subviews];
    }
    return result;
}

static NSString *DKFMFirstLabelText(UIView *view) {
    for (UIView *sub in DKFMAllViews(view)) {
        if ([sub isKindOfClass:UILabel.class]) {
            NSString *text = ((UILabel *)sub).text;
            if (text.length > 0) return text;
        }
    }
    return nil;
}

static UICollectionView *DKFMServiceCollectionView(UIView *root) {
    for (UIView *view in DKFMAllViews(root)) {
        if ([NSStringFromClass(view.class) containsString:@"ProvidedServiceCollectionView"]) {
            return (UICollectionView *)view;
        }
    }
    return nil;
}

// 模拟点按原生功能区里标题匹配的卡片。
static BOOL DKFMActivateServiceTitle(UIView *root, NSString *title) {
    UICollectionView *collection = DKFMServiceCollectionView(root);
    if (!collection) return NO;
    for (UICollectionViewCell *cell in collection.visibleCells) {
        NSString *text = DKFMFirstLabelText(cell);
        if (text && [text containsString:title]) {
            NSIndexPath *indexPath = [collection indexPathForCell:cell];
            id<UICollectionViewDelegate> delegate = collection.delegate;
            if (indexPath && [delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) {
                @try {
                    [delegate collectionView:collection didSelectItemAtIndexPath:indexPath];
                    return YES;
                } @catch (__unused NSException *exception) {
                }
            }
            return NO;
        }
    }
    return NO;
}

static void DKFMCollapseCard(UIViewController *vc) {
    UIView *card = objc_getAssociatedObject(vc, &kDKFMCardKey);
    UIView *shade = objc_getAssociatedObject(vc, &kDKFMShadeKey);
    [card removeFromSuperview];
    [shade removeFromSuperview];
    objc_setAssociatedObject(vc, &kDKFMCardKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(vc, &kDKFMShadeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@interface DKFMHandler : NSObject
@property (nonatomic, weak) UIViewController *vc;
@property (nonatomic, weak) UIView *button;
- (void)toggle:(UITapGestureRecognizer *)gesture;
- (void)collapse:(UITapGestureRecognizer *)gesture;
- (void)rowTapped:(UIButton *)sender;
- (void)longPressed:(UILongPressGestureRecognizer *)gesture;
- (void)panned:(UIPanGestureRecognizer *)gesture;
@end

@implementation DKFMHandler

- (void)toggle:(UITapGestureRecognizer *)gesture {
    UIViewController *vc = self.vc;
    if (!vc) return;
    if (objc_getAssociatedObject(vc, &kDKFMCardKey)) {
        DKFMCollapseCard(vc);
        return;
    }
    @try {
        // 遮罩：点卡外收起。
        UIView *shade = [[UIView alloc] initWithFrame:vc.view.bounds];
        shade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.18];
        shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [shade addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(collapse:)]];
        [vc.view addSubview:shade];

        // 功能卡：全部功能 + 原生功能区可见卡片标题。
        NSMutableArray<NSString *> *titles = [NSMutableArray arrayWithObject:@"全部功能"];
        UICollectionView *collection = DKFMServiceCollectionView(vc.view);
        if (collection) {
            for (UICollectionViewCell *cell in collection.visibleCells) {
                NSString *text = DKFMFirstLabelText(cell);
                if (text.length > 0 && ![titles containsObject:text]) [titles addObject:text];
            }
        }
        CGFloat rowHeight = 44;
        CGFloat cardWidth = 168;
        CGFloat cardHeight = rowHeight * MIN(titles.count, 8);
        UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        card.layer.cornerRadius = 18;
        card.layer.masksToBounds = YES;
        card.layer.borderWidth = 0.5;
        card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
        UIView *button = self.button;
        CGRect buttonFrame = button ? button.frame : CGRectMake(vc.view.bounds.size.width - 68, vc.view.bounds.size.height * 0.6, 52, 52);
        CGFloat cardX = (buttonFrame.origin.x + buttonFrame.size.width / 2 < vc.view.bounds.size.width / 2)
            ? buttonFrame.origin.x
            : CGRectGetMaxX(buttonFrame) - cardWidth;
        card.frame = CGRectMake(MAX(8, MIN(cardX, vc.view.bounds.size.width - cardWidth - 8)),
                                MAX(70, buttonFrame.origin.y - cardHeight - 10), cardWidth, cardHeight);
        for (NSUInteger i = 0; i < MIN(titles.count, 8); i++) {
            UIButton *row = [UIButton buttonWithType:UIButtonTypeSystem];
            row.frame = CGRectMake(0, i * rowHeight, cardWidth, rowHeight);
            [row setTitle:titles[i] forState:UIControlStateNormal];
            row.titleLabel.font = [UIFont systemFontOfSize:15];
            row.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            row.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 8);
            [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
            [card.contentView addSubview:row];
            if (i + 1 < MIN(titles.count, 8)) {
                UIView *line = [[UIView alloc] initWithFrame:CGRectMake(16, (i + 1) * rowHeight - 0.5, cardWidth - 32, 0.5)];
                line.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.25];
                [card.contentView addSubview:line];
            }
        }
        [vc.view addSubview:card];
        [vc.view bringSubviewToFront:self.button];
        objc_setAssociatedObject(vc, &kDKFMCardKey, card, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, &kDKFMShadeKey, shade, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *exception) {
    }
}

- (void)collapse:(UITapGestureRecognizer *)gesture {
    if (self.vc) DKFMCollapseCard(self.vc);
}

- (void)rowTapped:(UIButton *)sender {
    UIViewController *vc = self.vc;
    if (!vc) return;
    NSString *title = [sender titleForState:UIControlStateNormal];
    DKFMCollapseCard(vc);
    if (title.length > 0) DKFMActivateServiceTitle(vc.view, title);
}

- (void)longPressed:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [UIView animateWithDuration:0.15 animations:^{
            self.button.transform = CGAffineTransformMakeScale(1.12, 1.12);
        }];
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        [UIView animateWithDuration:0.15 animations:^{
            self.button.transform = CGAffineTransformIdentity;
        }];
    }
}

- (void)panned:(UIPanGestureRecognizer *)gesture {
    UIView *button = self.button;
    UIView *host = button.superview;
    if (!button || !host) return;
    CGPoint translation = [gesture translationInView:host];
    CGPoint center = button.center;
    center.x += translation.x;
    center.y += translation.y;
    center.x = MAX(26, MIN(center.x, host.bounds.size.width - 26));
    center.y = MAX(90, MIN(center.y, host.bounds.size.height - 120));
    button.center = center;
    [gesture setTranslation:CGPointZero inView:host];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        BOOL left = center.x < host.bounds.size.width / 2;
        CGFloat targetX = left ? 34 : host.bounds.size.width - 34;
        [UIView animateWithDuration:0.22 animations:^{
            button.center = CGPointMake(targetX, center.y);
        }];
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        [defaults setBool:left forKey:@"DYxsFloatMenuOnLeft"];
        [defaults setDouble:center.y / MAX(1, host.bounds.size.height) forKey:@"DYxsFloatMenuYFrac"];
    }
}

@end

static void DKFMEnsureButton(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    UIView *button = objc_getAssociatedObject(vc, &kDKFMButtonKey);
    if (button) {
        if (button.superview != vc.view) [vc.view addSubview:button];
        [vc.view bringSubviewToFront:button];
        return;
    }
    @try {
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        glass.layer.cornerRadius = 26;
        glass.layer.masksToBounds = YES;
        glass.layer.borderWidth = 0.5;
        glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.4].CGColor;
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"square.grid.2x2.fill"]];
        icon.tintColor = [UIColor labelColor];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.frame = CGRectMake(14, 14, 24, 24);
        icon.userInteractionEnabled = NO;
        [glass.contentView addSubview:icon];

        DKFMHandler *handler = [[DKFMHandler alloc] init];
        handler.vc = vc;
        handler.button = glass;
        objc_setAssociatedObject(glass, @selector(toggle:), handler, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:handler action:@selector(toggle:)];
        [glass addGestureRecognizer:tap];
        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:handler action:@selector(longPressed:)];
        longPress.minimumPressDuration = 0.3;
        [glass addGestureRecognizer:longPress];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:handler action:@selector(panned:)];
        [glass addGestureRecognizer:pan];
        [tap requireGestureRecognizerToFail:longPress];

        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        BOOL left = [defaults boolForKey:@"DYxsFloatMenuOnLeft"];
        CGFloat yFrac = [defaults doubleForKey:@"DYxsFloatMenuYFrac"];
        if (yFrac <= 0 || yFrac >= 1) yFrac = 0.62;
        CGFloat width = vc.view.bounds.size.width;
        CGFloat height = vc.view.bounds.size.height;
        glass.frame = CGRectMake(left ? 8 : width - 60, height * yFrac - 26, 52, 52);
        [vc.view addSubview:glass];
        objc_setAssociatedObject(vc, &kDKFMButtonKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *exception) {
    }
}

%hook AWEProfileBaseContainerViewController

- (void)viewDidLayoutSubviews {
    %orig;
    if (!DKFMOn()) return;
    if ([self respondsToSelector:@selector(isInUserHomePage)] && self.isInUserHomePage) {
        DKFMEnsureButton(self);
    }
}

%end

%ctor {
    DKSettingsRegister(DKKeyFloatMenuEnabled, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyFloatMenuEnabled, @"主页悬浮功能菜单", @"我主页悬浮一枚玻璃按钮，轻点展开全部功能与快捷项，长按可拖动、松手吸边。");
    });
}
