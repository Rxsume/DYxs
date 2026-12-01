//
//  DKProfileHeader.xm
//  DYxs
//
//  主页头部样式（移植自 DySkin v1.6.0 的主页头部，按行为重写）：
//  - 头部封面卡：8 种样式（便当格/拍立得/杂志风/日历/明信片/波浪/画廊/拼贴），
//    封面图自选，标题/副标题自定义，挂在主页顶部并给列表加顶部内边距。
//  - 头像渐变光环：给头像加一圈渐变描边。
//  - 数据光效：给主页数据（关注/粉丝/获赞）格加流动渐变边框，速度可调。
//

#import "DouyinHeaders.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>

static NSUserDefaults *DKHDefaults(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }
static BOOL DKHOn(NSString *key) { return DKDySkinOn() && [DKHDefaults() boolForKey:key]; }
static NSInteger DKHStyle(void) { return [DKHDefaults() integerForKey:DKKeyHeaderStyle]; }

static NSString *DKHCoverPath(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"DYxsWallpaper"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return [dir stringByAppendingPathComponent:@"header.jpg"];
}

static UIImage *DKHCoverImage(void) {
    return [UIImage imageWithContentsOfFile:DKHCoverPath()];
}

static UILabel *DKHLabel(NSString *text, CGFloat size, BOOL bold, UIColor *color) {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    label.textColor = color ?: UIColor.whiteColor;
    label.numberOfLines = 0;
    return label;
}

static NSString *DKHTitleText(void) {
    NSString *title = [DKHDefaults() stringForKey:DKKeyHeaderTitle];
    return title.length ? title : @"我的主页";
}

static NSString *DKHSubtitleText(void) {
    NSString *sub = [DKHDefaults() stringForKey:DKKeyHeaderSubtitle];
    return sub.length ? sub : @"";
}

static UIImageView *DKHCoverView(CGFloat corner) {
    UIImageView *view = [[UIImageView alloc] initWithImage:DKHCoverImage()];
    view.contentMode = UIViewContentModeScaleAspectFill;
    view.clipsToBounds = YES;
    view.layer.cornerRadius = corner;
    view.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1];
    return view;
}

static UIView *DKHGlassCard(void) {
    UIVisualEffectView *glass = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    glass.layer.cornerRadius = 18;
    glass.clipsToBounds = YES;
    return glass;
}

static void DKHConstraints(UIView *view, UIView *parent, CGFloat l, CGFloat t, CGFloat r, CGFloat b) {
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [view.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:l],
        [view.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-r],
        [view.topAnchor constraintEqualToAnchor:parent.topAnchor constant:t],
        [view.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-b],
    ]];
}

// 每种样式返回卡片视图与高度。
static UIView *DKHBuildCard(NSInteger style, CGFloat width, CGFloat *outHeight) {
    UIView *card = [[UIView alloc] init];
    NSString *title = DKHTitleText();
    NSString *subtitle = DKHSubtitleText();
    switch (style) {
        case 1: { // 便当格：左图右文玻璃卡
            UIView *glass = DKHGlassCard();
            [card addSubview:glass];
            DKHConstraints(glass, card, 12, 8, 12, 8);
            UIImageView *image = DKHCoverView(14);
            [glass addSubview:image];
            image.translatesAutoresizingMaskIntoConstraints = NO;
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel(title, 20, YES, nil),
                DKHLabel(subtitle, 13, NO, [UIColor colorWithWhite:1 alpha:0.75]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.spacing = 4;
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            [glass addSubview:texts];
            [NSLayoutConstraint activateConstraints:@[
                [image.leadingAnchor constraintEqualToAnchor:glass.leadingAnchor constant:12],
                [image.centerYAnchor constraintEqualToAnchor:glass.centerYAnchor],
                [image.widthAnchor constraintEqualToConstant:96],
                [image.heightAnchor constraintEqualToConstant:96],
                [texts.leadingAnchor constraintEqualToAnchor:image.trailingAnchor constant:14],
                [texts.trailingAnchor constraintEqualToAnchor:glass.trailingAnchor constant:-12],
                [texts.centerYAnchor constraintEqualToAnchor:glass.centerYAnchor],
            ]];
            *outHeight = 136;
            break;
        }
        case 2: { // 拍立得：白框照片卡
            UIView *frame = [[UIView alloc] init];
            frame.backgroundColor = UIColor.whiteColor;
            frame.layer.cornerRadius = 6;
            frame.layer.shadowColor = UIColor.blackColor.CGColor;
            frame.layer.shadowOpacity = 0.35;
            frame.layer.shadowRadius = 10;
            frame.layer.shadowOffset = CGSizeMake(0, 4);
            [card addSubview:frame];
            frame.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [frame.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
                [frame.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
                [frame.widthAnchor constraintEqualToConstant:200],
                [frame.heightAnchor constraintEqualToConstant:240],
            ]];
            UIImageView *image = DKHCoverView(2);
            [frame addSubview:image];
            DKHConstraints(image, frame, 10, 10, 10, 48);
            UILabel *caption = DKHLabel(title, 15, YES, UIColor.blackColor);
            caption.textAlignment = NSTextAlignmentCenter;
            [frame addSubview:caption];
            caption.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [caption.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor constant:8],
                [caption.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor constant:-8],
                [caption.bottomAnchor constraintEqualToAnchor:frame.bottomAnchor constant:-12],
            ]];
            *outHeight = 260;
            break;
        }
        case 3: { // 杂志风：全幅图 + 大标题
            UIImageView *image = DKHCoverView(0);
            [card addSubview:image];
            DKHConstraints(image, card, 0, 0, 0, 0);
            UIView *scrim = [[UIView alloc] init];
            scrim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
            [card addSubview:scrim];
            DKHConstraints(scrim, card, 0, 0, 0, 0);
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel(title, 30, YES, nil),
                DKHLabel(subtitle, 14, NO, [UIColor colorWithWhite:1 alpha:0.85]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.spacing = 4;
            [card addSubview:texts];
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [texts.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
                [texts.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
                [texts.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
            ]];
            *outHeight = 220;
            break;
        }
        case 4: { // 日历：大日期 + 右图
            UIView *glass = DKHGlassCard();
            [card addSubview:glass];
            DKHConstraints(glass, card, 12, 8, 12, 8);
            NSDateFormatter *dayF = [[NSDateFormatter alloc] init];
            dayF.dateFormat = @"d";
            NSDateFormatter *monthF = [[NSDateFormatter alloc] init];
            monthF.dateFormat = @"M月 EEEE";
            monthF.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel([dayF stringFromDate:NSDate.date], 44, YES, nil),
                DKHLabel([monthF stringFromDate:NSDate.date], 14, NO, [UIColor colorWithWhite:1 alpha:0.8]),
                DKHLabel(title, 13, NO, [UIColor colorWithWhite:1 alpha:0.65]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.spacing = 2;
            [glass addSubview:texts];
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            UIImageView *image = DKHCoverView(14);
            [glass addSubview:image];
            image.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [texts.leadingAnchor constraintEqualToAnchor:glass.leadingAnchor constant:16],
                [texts.centerYAnchor constraintEqualToAnchor:glass.centerYAnchor],
                [image.trailingAnchor constraintEqualToAnchor:glass.trailingAnchor constant:-12],
                [image.centerYAnchor constraintEqualToAnchor:glass.centerYAnchor],
                [image.widthAnchor constraintEqualToConstant:110],
                [image.heightAnchor constraintEqualToConstant:110],
                [texts.trailingAnchor constraintLessThanOrEqualToAnchor:image.leadingAnchor constant:-10],
            ]];
            *outHeight = 146;
            break;
        }
        case 5: { // 明信片：图卡 + 邮票角 + 文字
            UIView *glass = DKHGlassCard();
            [card addSubview:glass];
            DKHConstraints(glass, card, 12, 8, 12, 8);
            UIImageView *image = DKHCoverView(12);
            [glass addSubview:image];
            image.translatesAutoresizingMaskIntoConstraints = NO;
            UILabel *stamp = DKHLabel(@"DYxs", 11, YES, UIColor.whiteColor);
            stamp.textAlignment = NSTextAlignmentCenter;
            stamp.backgroundColor = [UIColor colorWithRed:0.98 green:0.25 blue:0.35 alpha:1];
            stamp.layer.cornerRadius = 4;
            stamp.clipsToBounds = YES;
            [glass addSubview:stamp];
            stamp.translatesAutoresizingMaskIntoConstraints = NO;
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel(title, 18, YES, nil),
                DKHLabel(subtitle, 13, NO, [UIColor colorWithWhite:1 alpha:0.75]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.spacing = 4;
            [glass addSubview:texts];
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [image.leadingAnchor constraintEqualToAnchor:glass.leadingAnchor constant:12],
                [image.topAnchor constraintEqualToAnchor:glass.topAnchor constant:12],
                [image.bottomAnchor constraintEqualToAnchor:glass.bottomAnchor constant:-12],
                [image.widthAnchor constraintEqualToConstant:150],
                [stamp.trailingAnchor constraintEqualToAnchor:glass.trailingAnchor constant:-12],
                [stamp.topAnchor constraintEqualToAnchor:glass.topAnchor constant:12],
                [stamp.widthAnchor constraintEqualToConstant:48],
                [stamp.heightAnchor constraintEqualToConstant:28],
                [texts.leadingAnchor constraintEqualToAnchor:image.trailingAnchor constant:14],
                [texts.trailingAnchor constraintEqualToAnchor:glass.trailingAnchor constant:-12],
                [texts.centerYAnchor constraintEqualToAnchor:glass.centerYAnchor],
            ]];
            *outHeight = 156;
            break;
        }
        case 6: { // 波浪：渐变头 + 波浪底边
            CAGradientLayer *gradient = [CAGradientLayer layer];
            gradient.colors = @[
                (__bridge id)[UIColor colorWithRed:0.35 green:0.30 blue:0.95 alpha:1].CGColor,
                (__bridge id)[UIColor colorWithRed:0.95 green:0.35 blue:0.65 alpha:1].CGColor,
            ];
            gradient.startPoint = CGPointMake(0, 0);
            gradient.endPoint = CGPointMake(1, 1);
            gradient.frame = CGRectMake(0, 0, width, 170);
            CAShapeLayer *mask = [CAShapeLayer layer];
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(0, 0)];
            [path addLineToPoint:CGPointMake(width, 0)];
            [path addLineToPoint:CGPointMake(width, 140)];
            [path addCurveToPoint:CGPointMake(0, 140)
                    controlPoint1:CGPointMake(width * 0.7, 175)
                    controlPoint2:CGPointMake(width * 0.3, 105)];
            [path closePath];
            mask.path = path.CGPath;
            gradient.mask = mask;
            [card.layer addSublayer:gradient];
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel(title, 24, YES, nil),
                DKHLabel(subtitle, 13, NO, [UIColor colorWithWhite:1 alpha:0.85]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.spacing = 4;
            [card addSubview:texts];
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [texts.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
                [texts.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
                [texts.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
            ]];
            *outHeight = 170;
            break;
        }
        case 7: { // 画廊（coverFlow）：中间大卡 + 两侧倾斜小卡
            UIImageView *center = DKHCoverView(16);
            [card addSubview:center];
            center.translatesAutoresizingMaskIntoConstraints = NO;
            UIImageView *left = DKHCoverView(12);
            left.alpha = 0.55;
            left.transform = CGAffineTransformMakeRotation(-0.10);
            [card addSubview:left];
            left.translatesAutoresizingMaskIntoConstraints = NO;
            UIImageView *right = DKHCoverView(12);
            right.alpha = 0.55;
            right.transform = CGAffineTransformMakeRotation(0.10);
            [card addSubview:right];
            right.translatesAutoresizingMaskIntoConstraints = NO;
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel(title, 20, YES, nil),
                DKHLabel(subtitle, 13, NO, [UIColor colorWithWhite:1 alpha:0.75]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.alignment = UIStackViewAlignmentCenter;
            texts.spacing = 4;
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            [card addSubview:texts];
            [NSLayoutConstraint activateConstraints:@[
                [center.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
                [center.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
                [center.widthAnchor constraintEqualToConstant:150],
                [center.heightAnchor constraintEqualToConstant:110],
                [left.trailingAnchor constraintEqualToAnchor:center.leadingAnchor constant:-10],
                [left.centerYAnchor constraintEqualToAnchor:center.centerYAnchor],
                [left.widthAnchor constraintEqualToConstant:90],
                [left.heightAnchor constraintEqualToConstant:84],
                [right.leadingAnchor constraintEqualToAnchor:center.trailingAnchor constant:10],
                [right.centerYAnchor constraintEqualToAnchor:center.centerYAnchor],
                [right.widthAnchor constraintEqualToConstant:90],
                [right.heightAnchor constraintEqualToConstant:84],
                [texts.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
                [texts.topAnchor constraintEqualToAnchor:center.bottomAnchor constant:8],
            ]];
            *outHeight = 176;
            break;
        }
        case 8: { // 拼贴（pieces）：大小不一的图块拼贴 + 标题压底
            CGFloat gap = 6;
            CGFloat tileW = (width - 24 - gap * 2) / 3.0;
            for (NSInteger i = 0; i < 3; i++) {
                UIImageView *tile = DKHCoverView(10);
                tile.frame = CGRectMake(12 + i * (tileW + gap), 8, tileW, i == 1 ? 118 : 92);
                [card addSubview:tile];
            }
            UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[
                DKHLabel(title, 19, YES, nil),
                DKHLabel(subtitle, 12, NO, [UIColor colorWithWhite:1 alpha:0.75]),
            ]];
            texts.axis = UILayoutConstraintAxisVertical;
            texts.spacing = 3;
            texts.translatesAutoresizingMaskIntoConstraints = NO;
            [card addSubview:texts];
            [NSLayoutConstraint activateConstraints:@[
                [texts.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
                [texts.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
                [texts.topAnchor constraintEqualToAnchor:card.topAnchor constant:134],
            ]];
            *outHeight = 182;
            break;
        }
        default:
            return nil;
    }
    card.frame = CGRectMake(0, 0, width, *outHeight);
    return card;
}

static char kDKHCardKey;
static char kDKHOriginalTopInsetKey;
static char kDKHStyleKey;

static void DKHApply(AWEProfileBaseContainerViewController *vc) {
    if (!vc.isViewLoaded) return;
    if (![vc respondsToSelector:@selector(isInUserHomePage)] || !vc.isInUserHomePage) return;
    UICollectionView *collection = [vc respondsToSelector:@selector(awe_baseCollectionView)]
        ? [vc awe_baseCollectionView] : nil;
    UIView *existing = objc_getAssociatedObject(vc, &kDKHCardKey);
    NSInteger style = DKHStyle();
    NSNumber *appliedStyle = objc_getAssociatedObject(vc, &kDKHStyleKey);
    if (style <= 0) {
        [existing removeFromSuperview];
        objc_setAssociatedObject(vc, &kDKHCardKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, &kDKHStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSNumber *savedTop = objc_getAssociatedObject(vc, &kDKHOriginalTopInsetKey);
        if (collection && savedTop) {
            UIEdgeInsets insets = collection.contentInset;
            insets.top = savedTop.doubleValue;
            collection.contentInset = insets;
        }
        return;
    }
    if (existing && appliedStyle.integerValue == style) return;
    [existing removeFromSuperview];
    CGFloat width = vc.view.bounds.size.width;
    if (width < 10) width = UIScreen.mainScreen.bounds.size.width;
    CGFloat height = 0;
    UIView *card = DKHBuildCard(style, width, &height);
    if (!card) return;
    CGFloat top = vc.view.safeAreaInsets.top;
    card.frame = CGRectMake(0, top, width, height);
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [vc.view addSubview:card];
    objc_setAssociatedObject(vc, &kDKHCardKey, card, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(vc, &kDKHStyleKey, @(style), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (collection) {
        NSNumber *savedTop = objc_getAssociatedObject(vc, &kDKHOriginalTopInsetKey);
        if (!savedTop) {
            savedTop = @(collection.contentInset.top);
            objc_setAssociatedObject(vc, &kDKHOriginalTopInsetKey, savedTop, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        UIEdgeInsets insets = collection.contentInset;
        insets.top = savedTop.doubleValue + height;
        collection.contentInset = insets;
    }
}

%hook AWEProfileBaseContainerViewController

- (void)viewDidLoad {
    %orig;
    DKHApply(self);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig(animated);
    DKHApply(self);
}

%end

#pragma mark - 头像光环

static char kDKHRingKey;

static UIImageView *DKHFindAvatar(UIView *view, int depth) {
    if (!view || depth > 6) return nil;
    if ([view isKindOfClass:UIImageView.class]) {
        CGSize size = view.bounds.size;
        if (size.width >= 40 && fabs(size.width - size.height) < 4) return (UIImageView *)view;
    }
    for (UIView *sub in view.subviews) {
        UIImageView *found = DKHFindAvatar(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void DKHApplyRing(UIView *cell) {
    if (!DKHOn(DKKeyHeaderAvatarRing)) return;
    UIImageView *avatar = DKHFindAvatar(cell, 0);
    if (!avatar || !avatar.superview) return;
    if (objc_getAssociatedObject(avatar, &kDKHRingKey)) return;
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[
        (__bridge id)[UIColor colorWithRed:0.98 green:0.45 blue:0.65 alpha:1].CGColor,
        (__bridge id)[UIColor colorWithRed:0.55 green:0.35 blue:0.98 alpha:1].CGColor,
        (__bridge id)[UIColor colorWithRed:0.30 green:0.65 blue:0.98 alpha:1].CGColor,
    ];
    gradient.startPoint = CGPointMake(0, 0);
    gradient.endPoint = CGPointMake(1, 1);
    CGRect frame = CGRectInset(avatar.frame, -3, -3);
    gradient.frame = frame;
    gradient.cornerRadius = frame.size.width / 2;
    CAShapeLayer *ringMask = [CAShapeLayer layer];
    ringMask.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(gradient.bounds, 1.5, 1.5)].CGPath;
    ringMask.fillColor = UIColor.clearColor.CGColor;
    ringMask.strokeColor = UIColor.whiteColor.CGColor;
    ringMask.lineWidth = 3;
    gradient.mask = ringMask;
    [avatar.superview.layer insertSublayer:gradient below:avatar.layer];
    objc_setAssociatedObject(avatar, &kDKHRingKey, gradient, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook AWEProfileAvatarSectionControllerV2

- (void)configCell:(id)cell index:(NSInteger)index model:(id)model {
    %orig;
    if ([cell isKindOfClass:UIView.class]) {
        dispatch_async(dispatch_get_main_queue(), ^{ DKHApplyRing((UIView *)cell); });
    }
}

%end

#pragma mark - 数据光效

static char kDKHGlowKey;

static void DKHApplyGlow(UIView *cell) {
    CAGradientLayer *existing = objc_getAssociatedObject(cell, &kDKHGlowKey);
    if (!DKHOn(DKKeyHeaderStatsGlow)) {
        [existing removeFromSuperlayer];
        objc_setAssociatedObject(cell, &kDKHGlowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (existing) {
        existing.frame = cell.bounds;
        return;
    }
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[
        (__bridge id)[UIColor colorWithRed:0.98 green:0.45 blue:0.65 alpha:1].CGColor,
        (__bridge id)[UIColor colorWithRed:0.55 green:0.35 blue:0.98 alpha:1].CGColor,
        (__bridge id)[UIColor colorWithRed:0.30 green:0.65 blue:0.98 alpha:1].CGColor,
        (__bridge id)[UIColor colorWithRed:0.98 green:0.45 blue:0.65 alpha:1].CGColor,
    ];
    gradient.startPoint = CGPointMake(0, 0.5);
    gradient.endPoint = CGPointMake(1, 0.5);
    gradient.frame = cell.bounds;
    gradient.cornerRadius = 12;
    CAShapeLayer *borderMask = [CAShapeLayer layer];
    borderMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(cell.bounds, 1, 1)
                                                 cornerRadius:12].CGPath;
    borderMask.fillColor = UIColor.clearColor.CGColor;
    borderMask.strokeColor = UIColor.whiteColor.CGColor;
    borderMask.lineWidth = 2;
    gradient.mask = borderMask;
    NSInteger speed = [DKHDefaults() objectForKey:DKKeyHeaderStatsGlowSpeed]
        ? [DKHDefaults() integerForKey:DKKeyHeaderStatsGlowSpeed] : 30;
    CABasicAnimation *flow = [CABasicAnimation animationWithKeyPath:@"locations"];
    flow.fromValue = @[ @0.0, @0.33, @0.66, @1.0 ];
    flow.toValue = @[ @0.33, @0.66, @1.0, @1.33 ];
    flow.duration = MAX(1.0, 12.0 - speed / 10.0);
    flow.repeatCount = HUGE_VALF;
    [gradient addAnimation:flow forKey:@"dkhGlowFlow"];
    [cell.layer addSublayer:gradient];
    objc_setAssociatedObject(cell, &kDKHGlowKey, gradient, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook AWEProfileHeaderSocialStatisticCollectionViewCellV2

- (void)layoutSubviews {
    %orig;
    DKHApplyGlow(self);
}

%end

#pragma mark - 封面选图

static char kDKHPickerRelay;
static BOOL gDKHPickerBusy;

@interface DKHPickerRelay : NSObject <PHPickerViewControllerDelegate, UIDocumentPickerDelegate,
                                      UIAdaptivePresentationControllerDelegate>
@property (nonatomic, weak) UIViewController *presenter;
@end

@implementation DKHPickerRelay

- (void)importURL:(NSURL *)url {
    BOOL access = [url startAccessingSecurityScopedResource];
    NSNumber *length = nil;
    [url getResourceValue:&length forKey:NSURLFileSizeKey error:NULL];
    NSData *data = url && length && length.unsignedLongLongValue <= 32 * 1024 * 1024
        ? [NSData dataWithContentsOfURL:url options:0 error:NULL] : nil;
    if (access) [url stopAccessingSecurityScopedResource];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *image = data ? [UIImage imageWithData:data] : nil;
        BOOL ok = NO;
        if (image) {
            CGFloat maxSide = 1290;
            CGFloat ratio = MIN(1.0, maxSide / MAX(image.size.width, image.size.height));
            CGSize target = CGSizeMake(image.size.width * ratio, image.size.height * ratio);
            UIGraphicsBeginImageContextWithOptions(target, YES, 1.0);
            [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
            UIImage *scaled = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            ok = [UIImageJPEGRepresentation(scaled, 0.85) writeToFile:DKHCoverPath() atomically:YES];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            gDKHPickerBusy = NO;
            if (ok) DKSettingsReloadCurrentPage();
        });
    });
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider = results.firstObject.itemProvider;
    [picker dismissViewControllerAnimated:YES completion:^{
        if (!provider) { gDKHPickerBusy = NO; return; }
        [provider loadFileRepresentationForTypeIdentifier:UTTypeImage.identifier
                                        completionHandler:^(NSURL *url, NSError *error) {
            [self importURL:url];
        }];
    }];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    [controller dismissViewControllerAnimated:YES completion:^{
        [self importURL:url];
    }];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    gDKHPickerBusy = NO;
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
    gDKHPickerBusy = NO;
}

@end

static void DKHPresentPicker(UIViewController *presenter, BOOL album) {
    if (!presenter.view.window || presenter.presentedViewController || gDKHPickerBusy) return;
    gDKHPickerBusy = YES;
    DKHPickerRelay *relay = [[DKHPickerRelay alloc] init];
    relay.presenter = presenter;
    UIViewController *picker;
    if (album) {
        PHPickerConfiguration *configuration = [[PHPickerConfiguration alloc] init];
        configuration.filter = PHPickerFilter.imagesFilter;
        configuration.selectionLimit = 1;
        PHPickerViewController *photos = [[PHPickerViewController alloc] initWithConfiguration:configuration];
        photos.delegate = relay;
        picker = photos;
    } else {
        UIDocumentPickerViewController *files = [[UIDocumentPickerViewController alloc]
            initForOpeningContentTypes:@[ UTTypeImage ] asCopy:YES];
        files.delegate = relay;
        picker = files;
    }
    objc_setAssociatedObject(picker, &kDKHPickerRelay, relay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [presenter presentViewController:picker animated:YES completion:nil];
    picker.presentationController.delegate = relay;
}

static void DKHPickSource(UIViewController *presenter) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择封面图片" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从相册选择" style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        DKHPresentPicker(presenter, YES);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从文件选择" style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        DKHPresentPicker(presenter, NO);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:sheet animated:YES completion:nil];
}

%ctor {
    DKSettingsRegister(DKKeyHeaderStyle, ^AWESettingItemModel *{
        return DKMakeChoice(DKKeyHeaderStyle, @"头部样式",
                            @[ @"关闭", @"便当格", @"拍立得", @"杂志风", @"日历", @"明信片", @"波浪", @"画廊", @"拼贴" ]);
    });
    DKSettingsRegister(DKKeyHeaderPickCover, ^AWESettingItemModel *{
        NSString *detail = DKHCoverImage() ? @"已设置，点击更换" : @"未设置";
        AWESettingItemModel *item = DKMakeAction(DKKeyHeaderPickCover, @"封面图", detail,
            ^(__unused AWESettingItemModel *it, UIViewController *presenter) {
                DKHPickSource(presenter);
            });
        return DKSettingsWithoutBackup(item);
    });
    DKSettingsRegister(DKKeyHeaderTitle, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyHeaderTitle, @"头部标题", @"我的主页", 0);
    });
    DKSettingsRegister(DKKeyHeaderSubtitle, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyHeaderSubtitle, @"头部副标题", @"留空不显示", 0);
    });
    DKSettingsRegister(DKKeyHeaderAvatarRing, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyHeaderAvatarRing, @"头像渐变光环", nil);
    });
    DKSettingsRegister(DKKeyHeaderStatsGlow, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyHeaderStatsGlow, @"数据光效", @"给主页数据格加流动渐变边框。");
    });
    DKSettingsRegister(DKKeyHeaderStatsGlowSpeed, ^AWESettingItemModel *{
        return DKMakePercentSlider(DKKeyHeaderStatsGlowSpeed, @"光效速度", @"数值越大流动越快。", 30, nil);
    });
}
