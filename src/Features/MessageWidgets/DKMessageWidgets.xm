//
//  DKMessageWidgets.xm
//  DYxs
//
//  消息页小组件（移植自 DySkin v1.6.0 的消息页卡片，按行为重写）：
//  在消息列表顶部加一张玻璃卡片，内含可开关的小组件行：
//  时钟、倒计时、每日语录、运势、心情、习惯打卡、情侣天数。
//  数据全部本地（NSUserDefaults），不依赖抖音接口。
//  挂载：AWEIMChatListViewController 的 AWEIMChatTabTableView 表头。
//

#import "DouyinHeaders.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import <objc/runtime.h>

@interface AWEIMChatListViewController : UIViewController
@end

@interface AWEIMChatTabTableView : UITableView
@end

static char kDKWidgetCardKey;
static char kDKWidgetTimerKey;

void DKWInstallCard(UITableView *table);

static NSUserDefaults *DKWDefaults(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }
static BOOL DKWOn(NSString *key) { return DKDySkinOn() && [DKWDefaults() boolForKey:key]; }

static NSString *DKWTodayKey(void) {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"yyyyMMdd";
    return [f stringFromDate:NSDate.date];
}

static NSDate *DKWParseDate(NSString *text) {
    if (!text.length) return nil;
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"yyyy-MM-dd";
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    return [f dateFromString:text];
}

static NSInteger DKWDaysBetween(NSDate *from, NSDate *to) {
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDate *a = [cal startOfDayForDate:from];
    NSDate *b = [cal startOfDayForDate:to];
    return [cal components:NSCalendarUnitDay fromDate:a toDate:b options:0].day;
}

static UILabel *DKWLabel(NSString *text, CGFloat size, BOOL bold, UIColor *color) {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    label.textColor = color ?: UIColor.whiteColor;
    label.numberOfLines = 0;
    return label;
}

static UIView *DKWRow(NSArray<UIView *> *views, CGFloat height) {
    UIView *row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 2;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
        [stack.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [row.heightAnchor constraintEqualToConstant:height],
    ]];
    return row;
}

static UIView *DKWClockRow(void) {
    NSDateFormatter *timeF = [[NSDateFormatter alloc] init];
    timeF.dateFormat = @"HH:mm";
    NSDateFormatter *dateF = [[NSDateFormatter alloc] init];
    dateF.dateFormat = @"M月d日 EEEE";
    dateF.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    UILabel *time = DKWLabel([timeF stringFromDate:NSDate.date], 30, YES, nil);
    UILabel *date = DKWLabel([dateF stringFromDate:NSDate.date], 13, NO,
                             [UIColor colorWithWhite:1 alpha:0.75]);
    return DKWRow(@[ time, date ], 64);
}

static UIView *DKWCountdownRow(void) {
    NSString *title = [DKWDefaults() stringForKey:DKKeyWidgetCountdownTitle];
    if (!title.length) title = @"倒计时";
    NSDate *target = DKWParseDate([DKWDefaults() stringForKey:DKKeyWidgetCountdownDate]);
    NSString *value = @"在设置里填日期（年-月-日）";
    if (target) {
        NSInteger days = DKWDaysBetween(NSDate.date, target);
        value = days >= 0 ? [NSString stringWithFormat:@"还有 %ld 天", (long)days]
                          : [NSString stringWithFormat:@"已过 %ld 天", (long)-days];
    }
    return DKWRow(@[ DKWLabel(title, 13, NO, [UIColor colorWithWhite:1 alpha:0.75]),
                     DKWLabel(value, 20, YES, nil) ], 54);
}

static NSArray<NSArray<NSString *> *> *DKWQuotes(void) {
    return @[
        @[ @"山高路远，看世界，也找自己。", @"See the world, and find yourself." ],
        @[ @"慢慢来，比较快。", @"Slow is smooth, smooth is fast." ],
        @[ @"心有山海，静而不争。", @"Calm mind, wide heart." ],
        @[ @"把每一个平凡的日子，过成值得纪念的时光。", @"Make ordinary days worth remembering." ],
        @[ @"追光的人，终会光芒万丈。", @"Chase the light, become the light." ],
        @[ @"生活明朗，万物可爱。", @"Life is bright, everything is lovely." ],
        @[ @"不负时光，不负自己。", @"Live up to time, live up to yourself." ],
        @[ @"星光不问赶路人。", @"Stars never ask who is on the road." ],
        @[ @"愿你眼里有光，心中有爱。", @"May your eyes hold light and your heart hold love." ],
        @[ @"向内生长，向外绽放。", @"Grow inward, bloom outward." ],
        @[ @"今日事，今日毕。", @"Do today's work today." ],
        @[ @"保持热爱，奔赴山海。", @"Stay passionate, head for the mountains and seas." ],
        @[ @"好事多磨，静待花开。", @"Good things take time." ],
        @[ @"简单一点，快乐一点。", @"Simpler, happier." ],
    ];
}

static UIView *DKWQuoteRow(void) {
    NSArray *quotes = DKWQuotes();
    NSInteger day = [NSCalendar.currentCalendar ordinalityOfUnit:NSCalendarUnitDay
                                                         inUnit:NSCalendarUnitYear forDate:NSDate.date];
    NSArray<NSString *> *quote = quotes[day % quotes.count];
    return DKWRow(@[ DKWLabel(quote[0], 15, YES, nil),
                     DKWLabel(quote[1], 12, NO, [UIColor colorWithWhite:1 alpha:0.65]) ], 54);
}

static UIView *DKWFortuneRow(void) {
    NSArray<NSString *> *good = @[ @"表白", @"出行", @"学习", @"运动", @"购物", @"聚会", @"表白", @"创作", @"理财", @"休息" ];
    NSArray<NSString *> *bad = @[ @"熬夜", @"冲动消费", @"抬杠", @"拖延", @"暴饮暴食" ];
    NSUInteger seed = DKWTodayKey().hash;
    NSString *g1 = good[seed % good.count];
    NSString *g2 = good[(seed / 7 + 3) % good.count];
    if ([g2 isEqualToString:g1]) g2 = good[(seed / 7 + 4) % good.count];
    NSString *b1 = bad[(seed / 13) % bad.count];
    NSInteger luck = 60 + (seed % 41);
    NSString *line = [NSString stringWithFormat:@"今日运势 %ld%% · 宜 %@、%@ · 忌 %@",
                      (long)luck, g1, g2, b1];
    return DKWRow(@[ DKWLabel(@"运势", 13, NO, [UIColor colorWithWhite:1 alpha:0.75]),
                     DKWLabel(line, 15, YES, nil) ], 54);
}

@interface DKWMoodRelay : NSObject
+ (void)tap:(UIButton *)sender;
@end

@implementation DKWMoodRelay
+ (void)tap:(UIButton *)sender {
    [DKWDefaults() setInteger:sender.tag forKey:[@"DYxsWidgetMood-" stringByAppendingString:DKWTodayKey()]];
    // 选中态靠重建卡片刷新：找到宿主表并重挂表头。
    UIView *view = sender;
    while (view && ![view isKindOfClass:UITableView.class]) view = view.superview;
    if ([view isKindOfClass:UITableView.class]) DKWInstallCard((UITableView *)view);
}
@end

static UIView *DKWMoodRow(void) {
    NSArray<NSString *> *emojis = @[ @"😀", @"🙂", @"😐", @"😔", @"😤" ];
    NSInteger picked = [DKWDefaults() integerForKey:[@"DYxsWidgetMood-" stringByAppendingString:DKWTodayKey()]];
    UIStackView *buttons = [[UIStackView alloc] init];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.spacing = 10;
    buttons.distribution = UIStackViewDistributionFillEqually;
    for (NSInteger i = 0; i < emojis.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        [button setTitle:emojis[i] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:24];
        button.tag = i + 1;
        button.alpha = (picked == i + 1) ? 1.0 : 0.45;
        [button addTarget:DKWMoodRelay.class action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [buttons addArrangedSubview:button];
    }
    return DKWRow(@[ DKWLabel(@"今日心情", 13, NO, [UIColor colorWithWhite:1 alpha:0.75]), buttons ], 62);
}

@interface DKWHabitRelay : NSObject
+ (void)tap:(UIButton *)sender;
@end

@implementation DKWHabitRelay
+ (void)tap:(UIButton *)sender {
    NSUserDefaults *defaults = DKWDefaults();
    NSString *last = [defaults stringForKey:@"DYxsWidgetHabitLast"];
    NSString *today = DKWTodayKey();
    if (![last isEqualToString:today]) {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"yyyyMMdd";
        NSDate *lastDate = last.length ? [f dateFromString:last] : nil;
        NSInteger streak = [defaults integerForKey:@"DYxsWidgetHabitStreak"];
        streak = (lastDate && DKWDaysBetween(lastDate, NSDate.date) == 1) ? streak + 1 : 1;
        [defaults setInteger:streak forKey:@"DYxsWidgetHabitStreak"];
        [defaults setObject:today forKey:@"DYxsWidgetHabitLast"];
    }
    UIView *view = sender;
    while (view && ![view isKindOfClass:UITableView.class]) view = view.superview;
    if ([view isKindOfClass:UITableView.class]) DKWInstallCard((UITableView *)view);
}
@end

static UIView *DKWHabitRow(void) {
    NSString *name = [DKWDefaults() stringForKey:DKKeyWidgetHabitName];
    if (!name.length) name = @"习惯打卡";
    NSInteger streak = [DKWDefaults() integerForKey:@"DYxsWidgetHabitStreak"];
    BOOL done = [[DKWDefaults() stringForKey:@"DYxsWidgetHabitLast"] isEqualToString:DKWTodayKey()];
    UILabel *title = DKWLabel([NSString stringWithFormat:@"%@ · 连续 %ld 天", name, (long)streak],
                              15, YES, nil);
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:done ? @"今日已打卡" : @"打卡" forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.backgroundColor = done ? [UIColor colorWithWhite:1 alpha:0.18]
                                  : [UIColor colorWithRed:0.98 green:0.25 blue:0.35 alpha:1];
    button.layer.cornerRadius = 12;
    button.contentEdgeInsets = UIEdgeInsetsMake(6, 14, 6, 14);
    [button addTarget:DKWHabitRelay.class action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[ title, button ]];
    line.axis = UILayoutConstraintAxisHorizontal;
    line.alignment = UIStackViewAlignmentCenter;
    line.spacing = 10;
    return DKWRow(@[ line ], 48);
}

static UIView *DKWCoupleRow(void) {
    NSString *names = [DKWDefaults() stringForKey:DKKeyWidgetCoupleNames];
    if (!names.length) names = @"我们";
    NSDate *start = DKWParseDate([DKWDefaults() stringForKey:DKKeyWidgetCoupleDate]);
    NSString *value = @"在设置里填在一起的日期";
    if (start) {
        NSInteger days = DKWDaysBetween(start, NSDate.date) + 1;
        value = [NSString stringWithFormat:@"在一起第 %ld 天", (long)MAX(days, 1)];
    }
    return DKWRow(@[ DKWLabel(names, 13, NO, [UIColor colorWithWhite:1 alpha:0.75]),
                     DKWLabel(value, 20, YES, nil) ], 54);
}

static UIView *DKWBuildCard(CGFloat width) {
    NSMutableArray<UIView *> *rows = [NSMutableArray array];
    if (DKWOn(DKKeyWidgetClock)) [rows addObject:DKWClockRow()];
    if (DKWOn(DKKeyWidgetCountdown)) [rows addObject:DKWCountdownRow()];
    if (DKWOn(DKKeyWidgetQuote)) [rows addObject:DKWQuoteRow()];
    if (DKWOn(DKKeyWidgetFortune)) [rows addObject:DKWFortuneRow()];
    if (DKWOn(DKKeyWidgetMood)) [rows addObject:DKWMoodRow()];
    if (DKWOn(DKKeyWidgetHabit)) [rows addObject:DKWHabitRow()];
    if (DKWOn(DKKeyWidgetCouple)) [rows addObject:DKWCoupleRow()];
    if (!rows.count) return nil;

    UIView *container = [[UIView alloc] init];
    UIVisualEffectView *glass = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    glass.layer.cornerRadius = 18;
    glass.clipsToBounds = YES;
    glass.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:glass];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:rows];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [glass.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [glass.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:12],
        [glass.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-12],
        [glass.topAnchor constraintEqualToAnchor:container.topAnchor constant:10],
        [glass.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-10],
        [stack.leadingAnchor constraintEqualToAnchor:glass.contentView.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:glass.contentView.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:glass.contentView.topAnchor constant:6],
        [stack.bottomAnchor constraintEqualToAnchor:glass.contentView.bottomAnchor constant:-6],
    ]];
    // 分隔线：除最后一行外每行底部一条细线。
    for (NSInteger i = 0; i < (NSInteger)rows.count - 1; i++) {
        UIView *line = [[UIView alloc] init];
        line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
        line.translatesAutoresizingMaskIntoConstraints = NO;
        [rows[i] addSubview:line];
        [NSLayoutConstraint activateConstraints:@[
            [line.leadingAnchor constraintEqualToAnchor:rows[i].leadingAnchor constant:14],
            [line.trailingAnchor constraintEqualToAnchor:rows[i].trailingAnchor constant:-14],
            [line.bottomAnchor constraintEqualToAnchor:rows[i].bottomAnchor],
            [line.heightAnchor constraintEqualToConstant:0.5],
        ]];
    }
    CGSize size = [container systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                            withHorizontalFittingPriority:UILayoutPriorityRequired
                                  verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    container.frame = CGRectMake(0, 0, width, size.height);
    objc_setAssociatedObject(container, &kDKWidgetCardKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return container;
}

void DKWInstallCard(UITableView *table) {
    if (!table) return;
    if (!DKWOn(DKKeyWidgetEnabled)) {
        if (objc_getAssociatedObject(table.tableHeaderView, &kDKWidgetCardKey)) {
            table.tableHeaderView = nil;
        }
        return;
    }
    CGFloat width = table.bounds.size.width;
    if (width < 10) width = UIScreen.mainScreen.bounds.size.width;
    UIView *card = DKWBuildCard(width);
    if (card) table.tableHeaderView = card;
}

static UITableView *DKWFindTable(UIView *view, int depth) {
    if (!view || depth > 8) return nil;
    if ([view isKindOfClass:NSClassFromString(@"AWEIMChatTabTableView")]) return (UITableView *)view;
    for (UIView *sub in view.subviews) {
        UITableView *found = DKWFindTable(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void DKWSync(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    UITableView *table = DKWFindTable(vc.view, 0);
    if (table) DKWInstallCard(table);
}

%hook AWEIMChatListViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig(animated);
    DKWSync(self);
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (DKWOn(DKKeyWidgetEnabled)) {
        UITableView *table = DKWFindTable(self.view, 0);
        if (table && !objc_getAssociatedObject(table.tableHeaderView, &kDKWidgetCardKey)) {
            DKWInstallCard(table);
        }
    }
}

%end

%ctor {
    DKSettingsRegister(DKKeyWidgetEnabled, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetEnabled, @"启用小组件", @"在消息列表顶部显示一张小组件卡片。");
    });
    DKSettingsRegister(DKKeyWidgetClock, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetClock, @"时钟", nil);
    });
    DKSettingsRegister(DKKeyWidgetCountdown, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetCountdown, @"倒计时", nil);
    });
    DKSettingsRegister(DKKeyWidgetCountdownTitle, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyWidgetCountdownTitle, @"倒计时标题", @"倒计时", 0);
    });
    DKSettingsRegister(DKKeyWidgetCountdownDate, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyWidgetCountdownDate, @"倒计时日期", @"2027-01-01", 0);
    });
    DKSettingsRegister(DKKeyWidgetQuote, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetQuote, @"每日语录", nil);
    });
    DKSettingsRegister(DKKeyWidgetFortune, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetFortune, @"运势", nil);
    });
    DKSettingsRegister(DKKeyWidgetMood, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetMood, @"今日心情", nil);
    });
    DKSettingsRegister(DKKeyWidgetHabit, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetHabit, @"习惯打卡", nil);
    });
    DKSettingsRegister(DKKeyWidgetHabitName, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyWidgetHabitName, @"习惯名称", @"习惯打卡", 0);
    });
    DKSettingsRegister(DKKeyWidgetCouple, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyWidgetCouple, @"情侣天数", nil);
    });
    DKSettingsRegister(DKKeyWidgetCoupleNames, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyWidgetCoupleNames, @"情侣名字", @"我们", 0);
    });
    DKSettingsRegister(DKKeyWidgetCoupleDate, ^AWESettingItemModel *{
        return DKMakeTextInput(DKKeyWidgetCoupleDate, @"在一起的日期", @"2024-02-14", 0);
    });
}
