//
//  DY778FansCheckinPage.m
//  DYxs — 粉丝团自动签到设置页。语义对齐上游 DY778Settings.m 的
//  fansCheckin 页：每日计划（启用/时间）、一键补签、刷新已有名单、
//  主播多选（已选置顶、左滑移除）、最近结果。计划按当前账号独立保存，
//  账号变化后页面只读并提示重新进入，不修改其他账号的计划。
//

#import "DY778FansCheckinPage.h"
#import "DY778FansCheckin.h"
#import "DY778FansCheckinPolicy.h"
#import "DY778AccountScope.h"
#import "DY778Core.h"

@interface DY778FansCheckinPage : UITableViewController
@property(nonatomic, copy) NSString *account;
@property(nonatomic) NSUInteger generation;
@property(nonatomic, strong) NSDictionary *snapshot;
@property(nonatomic) BOOL rosterLoading;
@property(nonatomic) BOOL rosterAutoRequested;
@end

@implementation DY778FansCheckinPage

- (BOOL)scopeCurrent {
    return self.account.length && DY778AccountScopeMatches(self.account, self.generation);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"粉丝团自动签到";
    DY778StyleController(self);
    self.tableView.backgroundColor = DY778Background();
    self.snapshot = DY778FansCheckinSnapshot();
    self.account = self.snapshot[@"account"] ?: @"";
    self.generation = [self.snapshot[@"generation"] unsignedIntegerValue];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(changed:) name:DY778FansCheckinChanged object:nil];
    [nc addObserver:self selector:@selector(changed:) name:DY778AccountScopeChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
    if (!self.rosterAutoRequested && [self scopeCurrent]) {
        self.rosterAutoRequested = YES;
        [self refreshRosterQuietly:YES];
    }
}

- (void)changed:(__unused NSNotification *)notification {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self changed:nil]; });
        return;
    }
    [self reload];
}

- (void)reload {
    self.snapshot = DY778FansCheckinSnapshot();
    [self.tableView reloadData];
}

- (NSArray<NSDictionary *> *)visibleEntries {
    if (![self scopeCurrent]) return @[];
    return DY778FCVisibleMembers(self.snapshot[@"entries"], self.snapshot[@"selected"], nil) ?: @[];
}

- (BOOL)saveSelected:(NSArray *)selected minutes:(NSNumber *)minutes enabled:(NSNumber *)enabled {
    if (![self scopeCurrent]) {
        DY778ShowToast(@"fansCheckin", @"账号已变化，请重新进入签到设置", NO, NO);
        [self reload];
        return NO;
    }
    BOOL saved = DY778FansCheckinSave(self.account, self.generation,
        selected ?: self.snapshot[@"selected"] ?: @[],
        minutes ? minutes.integerValue : [self.snapshot[@"minutes"] integerValue],
        enabled ? enabled.boolValue : [self.snapshot[@"enabled"] boolValue]);
    if (!saved) DY778ShowToast(@"fansCheckin", @"计划未保存，请检查当前账号后重试", NO, NO);
    [self reload];
    return saved;
}

- (void)refreshRosterQuietly:(BOOL)quiet {
    if (![self scopeCurrent] || self.rosterLoading) return;
    self.rosterLoading = YES;
    [self.tableView reloadData];
    NSString *account = self.account;
    NSUInteger generation = self.generation;
    __weak typeof(self) weak = self;
    DY778FansCheckinRefreshRoster(account, generation, ^(BOOL complete, NSString *message) {
        DY778FansCheckinPage *page = weak;
        if (!page) return;
        page.rosterLoading = NO;
        [page reload];
        if (!quiet && [page scopeCurrent])
            DY778ShowToast(@"fansCheckin", message ?: (complete ? @"名单已刷新" : @"名单刷新未完成"), NO, complete);
    });
}

- (void)editTime {
    if (![self scopeCurrent]) { [self saveSelected:nil minutes:nil enabled:nil]; return; }
    NSInteger minutes = [self.snapshot[@"minutes"] integerValue];
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"签到时间"
        message:@"24 小时制 · 手机本地时间"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(minutes / 60), (long)(minutes % 60)];
        field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        field.placeholder = @"09:00";
    }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) {
            NSString *text = alert.textFields.firstObject.text ?: @"";
            NSArray<NSString *> *parts = [text componentsSeparatedByString:@":"];
            NSInteger hour = parts.count == 2 ? parts[0].integerValue : -1;
            NSInteger minute = parts.count == 2 ? parts[1].integerValue : -1;
            BOOL valid = parts.count == 2 && parts[0].length && parts[1].length &&
                hour >= 0 && hour < 24 && minute >= 0 && minute < 60 &&
                [parts[0] rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound &&
                [parts[1] rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
            if (!valid) {
                DY778ShowToast(@"fansCheckin", @"请输入 00:00–23:59，原计划已保留", NO, NO);
                return;
            }
            if ([weak saveSelected:nil minutes:@(hour * 60 + minute) enabled:nil])
                DY778ShowToast(@"fansCheckin", @"每日签到时间已保存", NO, YES);
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 3; }

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    if (section == 1) return MAX((NSInteger)[self visibleEntries].count + 2, 3);
    return 1;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"每日计划";
    if (section == 1) {
        NSUInteger selected = [self scopeCurrent] ? [self.snapshot[@"selected"] count] : 0;
        return [NSString stringWithFormat:@"主播名单 · 已选 %lu 位", (unsigned long)selected];
    }
    return @"使用说明";
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"修改即时保存，计划与主播选择按当前账号独立保存。仅执行免费签到，不购买或续灯。";
    if (section == 1) return @"已选置顶，同组按灯牌等级排序。左滑删除仅从本机名单和签到计划移除。";
    return DY778FansCheckinGuide();
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"fansCheckin"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"fansCheckin"];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.backgroundColor = DY778CardBackground();
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.detailTextLabel.numberOfLines = 0;
    BOOL current = [self scopeCurrent];
    NSInteger minutes = [self.snapshot[@"minutes"] integerValue];

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"启用自动签到";
            cell.detailTextLabel.text = @"每天按所选时间为已选主播执行免费签到";
            UISwitch *toggle = [UISwitch new];
            toggle.on = current && [self.snapshot[@"enabled"] boolValue];
            toggle.enabled = current;
            [toggle addTarget:self action:@selector(toggleEnabled:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"签到时间";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%02ld:%02ld · 24小时制 · 手机本地时间",
                (long)(minutes / 60), (long)(minutes % 60)];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"当前状态";
            cell.detailTextLabel.text = current
                ? ([self.snapshot[@"catching_up"] boolValue] ? @"正在补签" : @"执行状态以实际签到结果为准；未取得名单时等待名单就绪。")
                : @"账号已变化，请重新进入设置。";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        return cell;
    }

    if (indexPath.section == 2) {
        cell.textLabel.text = @"免费签到说明";
        cell.detailTextLabel.text = @"官方禁用或要求送礼时跳过；已提交但回执不明确时当天不重复提交。";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    NSArray<NSDictionary *> *entries = [self visibleEntries];
    if (indexPath.row == 0) {
        BOOL catchingUp = [self.snapshot[@"catching_up"] boolValue];
        cell.textLabel.text = catchingUp ? @"正在补签" : @"一键补签已选主播";
        cell.detailTextLabel.text = catchingUp
            ? @"逐个核对当日状态并处理可免费补签的主播"
            : @"先刷新名单，再跳过已签到与不符合免费签到条件的主播";
        return cell;
    }
    if (indexPath.row == 1) {
        NSDictionary *roster = [self.snapshot[@"roster_refresh"] isKindOfClass:NSDictionary.class]
            ? self.snapshot[@"roster_refresh"] : @{};
        NSString *message = [roster[@"message"] isKindOfClass:NSString.class] ? roster[@"message"] : nil;
        cell.textLabel.text = self.rosterLoading ? @"正在刷新已有名单…" : @"刷新已有名单";
        cell.detailTextLabel.text = !current ? @"账号已变化，请返回后重新进入。"
            : message.length ? message : @"读取当前账号已有粉丝团；未完整取得时保留已有名单与选择。";
        return cell;
    }
    if (!entries.count) {
        cell.textLabel.text = current ? @"暂无已有主播" : @"账号已变化";
        cell.detailTextLabel.text = current
            ? @"取得当前账号已有粉丝团名单后，将在这里显示；可先设置每日时间。"
            : @"请返回后重新进入，当前页面不会修改其他账号的计划。";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    NSDictionary *entry = entries[indexPath.row - 2];
    NSString *uid = entry[@"uid"];
    NSArray *selected = self.snapshot[@"selected"] ?: @[];
    BOOL chosen = [selected containsObject:uid];
    cell.textLabel.text = entry[@"name"] ?: uid;
    NSString *detail = chosen ? @"已选择 · 点击取消" : @"未选择 · 点击加入每日计划";
    NSDictionary *result = self.snapshot[@"results"][uid];
    if ([result[@"message"] isKindOfClass:NSString.class] && [result[@"message"] length]) {
        detail = [detail stringByAppendingFormat:@"\n最近结果 %@ · %@",
            result[@"day"] ?: @"",
            [result[@"state"] isEqual:@"success"] ? @"粉丝团已签到" : result[@"message"]];
    }
    if ([result[@"state"] isEqual:@"success"] && [result[@"day"] isEqual:DY778FCDay(NSDate.date)])
        detail = [@"✓ 今日已签到 · " stringByAppendingString:detail];
    NSString *memberDetail = DY778FCMemberDisplayDetail(entry);
    if (memberDetail.length) detail = [detail stringByAppendingFormat:@"\n%@", memberDetail];
    cell.detailTextLabel.text = detail;
    cell.accessoryType = chosen ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)toggleEnabled:(UISwitch *)toggle {
    [self saveSelected:nil minutes:nil enabled:@(toggle.on)];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 1) { [self editTime]; return; }
    if (indexPath.section != 1) return;
    if (![self scopeCurrent]) { [self saveSelected:nil minutes:nil enabled:nil]; return; }
    if (indexPath.row == 0) {
        DY778FansCheckinCatchUp(self.account, self.generation);
        [self reload];
        return;
    }
    if (indexPath.row == 1) { [self refreshRosterQuietly:NO]; return; }
    NSArray<NSDictionary *> *entries = [self visibleEntries];
    if (indexPath.row - 2 >= (NSInteger)entries.count) return;
    NSString *uid = entries[indexPath.row - 2][@"uid"];
    NSMutableArray *selected = [self.snapshot[@"selected"] mutableCopy] ?: [NSMutableArray new];
    if ([selected containsObject:uid]) [selected removeObject:uid];
    else [selected addObject:uid];
    [self saveSelected:selected minutes:nil enabled:nil];
}

- (BOOL)tableView:(__unused UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1 && indexPath.row >= 2 && [self visibleEntries].count > 0;
}

- (void)tableView:(__unused UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSArray<NSDictionary *> *entries = [self visibleEntries];
    if (indexPath.row - 2 >= (NSInteger)entries.count) return;
    if (DY778FansCheckinRemoveMember(self.account, self.generation, entries[indexPath.row - 2][@"uid"]))
        [self reload];
}

@end

void DY778PresentFansCheckinPage(UIViewController *source) {
    DY778FansCheckinPage *page = [[DY778FansCheckinPage alloc] initWithStyle:UITableViewStyleInsetGrouped];
    if (source.navigationController) [source.navigationController pushViewController:page animated:YES];
    else DY778PresentController(source, page);
}
