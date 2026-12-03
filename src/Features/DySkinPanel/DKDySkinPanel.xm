//
//  DKDySkinPanel.xm
//  DySkin 独立控制面板：消息页导航栏 ✨ 按钮打开，与 DYxs 设置分离。
//  面板直接读写各模块的 NSUserDefaults 键（与原「主题与美化」设置页同一套键），
//  壁纸选图写入 Documents/DYxsWallpaper/ 同名文件并同步生成模糊版、递增修订号。
//

#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>
#import <Accelerate/Accelerate.h>
#import <objc/runtime.h>
#import "DKKeys.h"
#import "DKUtils.h"
#import "DKColorScheme.h"

static const void *kDKSPKeyAssoc = &kDKSPKeyAssoc;
static const void *kDKSPIndexAssoc = &kDKSPIndexAssoc;
static const void *kDKSPReleaseAssoc = &kDKSPReleaseAssoc;
static NSString *const DKSPRevisionKey = @"DYxsWallpaperRevision";

#pragma mark - 偏好读写

static BOOL DKSPBool(NSString *key) { return DKPrefBool(key); }
static void DKSPSetBool(NSString *key, BOOL value) {
    [NSUserDefaults.standardUserDefaults setBool:value forKey:key];
}
static NSInteger DKSPInt(NSString *key) { return DKPrefInteger(key); }
static void DKSPSetInt(NSString *key, NSInteger value) {
    [NSUserDefaults.standardUserDefaults setInteger:value forKey:key];
}
static NSInteger DKSPPercent(NSString *key, NSInteger def) {
    id raw = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return raw ? MAX(0, MIN(100, [raw integerValue])) : def;
}
static NSString *DKSPString(NSString *key) {
    id raw = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return [raw isKindOfClass:[NSString class]] ? raw : @"";
}
static void DKSPSetString(NSString *key, NSString *value) {
    [NSUserDefaults.standardUserDefaults setObject:value ?: @"" forKey:key];
}

#pragma mark - 壁纸文件（与 DKWallpaper 同一套文件名与模糊算法）

static NSString *DKSPWallpaperDir(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"DYxsWallpaper"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static UIImage *DKSPBlurredImage(UIImage *image, CGFloat radius) {
    if (!image.CGImage || radius < 1) return image;
    CGImageRef src = image.CGImage;
    size_t width = CGImageGetWidth(src);
    size_t height = CGImageGetHeight(src);
    if (!width || !height) return image;
    vImage_Buffer inBuf = {0}, outBuf = {0};
    vImage_CGImageFormat format = {
        .bitsPerComponent = 8, .bitsPerPixel = 32,
        .colorSpace = CGColorSpaceCreateDeviceRGB(),
        .bitmapInfo = kCGImageAlphaPremultipliedLast | kCGImageByteOrder32Big,
        .version = 0, .decode = NULL, .renderingIntent = kCGRenderingIntentDefault,
    };
    if (vImageBuffer_InitWithCGImage(&inBuf, &format, NULL, src, kvImageNoFlags) != kvImageNoError) {
        CGColorSpaceRelease(format.colorSpace);
        return image;
    }
    if (vImageBuffer_Init(&outBuf, height, width, 32, kvImageNoFlags) != kvImageNoError) {
        free(inBuf.data);
        CGColorSpaceRelease(format.colorSpace);
        return image;
    }
    uint32_t kernel = (uint32_t)(radius * 2 + 1) | 1;
    for (int i = 0; i < 3; i++) {
        vImageBoxConvolve_ARGB8888(&inBuf, &outBuf, NULL, 0, 0, kernel, kernel, NULL, kvImageEdgeExtend);
        vImage_Buffer tmp = inBuf; inBuf = outBuf; outBuf = tmp;
    }
    CGImageRef result = vImageCreateCGImageFromBuffer(&inBuf, &format, NULL, NULL, kvImageNoFlags, NULL);
    free(inBuf.data);
    free(outBuf.data);
    CGColorSpaceRelease(format.colorSpace);
    if (!result) return image;
    UIImage *blurred = [UIImage imageWithCGImage:result scale:image.scale orientation:image.imageOrientation];
    CGImageRelease(result);
    return blurred;
}

static void DKSPBumpRevision(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setInteger:[defaults integerForKey:DKSPRevisionKey] + 1 forKey:DKSPRevisionKey];
}

static void DKSPRegenBlurs(void) {
    CGFloat radius = DKSPPercent(DKKeyWallpaperBlur, 20) / 100.0 * 40.0;
    for (NSString *scope in @[ @"global", @"profile", @"message", @"light", @"dark" ]) {
        NSString *path = [DKSPWallpaperDir() stringByAppendingPathComponent:[scope stringByAppendingString:@".jpg"]];
        UIImage *image = [UIImage imageWithContentsOfFile:path];
        if (!image) continue;
        UIImage *blurred = DKSPBlurredImage(image, radius);
        NSString *blurPath = [DKSPWallpaperDir() stringByAppendingPathComponent:[scope stringByAppendingString:@"-blur.jpg"]];
        [UIImageJPEGRepresentation(blurred, 0.85) writeToFile:blurPath atomically:YES];
    }
}

static BOOL DKSPStoreImage(UIImage *image, NSString *scope) {
    if (!image) return NO;
    CGSize screen = UIScreen.mainScreen.bounds.size;
    CGFloat scale = UIScreen.mainScreen.scale;
    CGFloat maxSide = MAX(screen.width, screen.height) * scale;
    CGSize size = image.size;
    CGFloat ratio = MIN(1.0, maxSide / MAX(size.width, size.height));
    CGSize target = CGSizeMake(size.width * ratio, size.height * ratio);
    UIGraphicsBeginImageContextWithOptions(target, YES, 1.0);
    [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
    UIImage *scaled = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!scaled) return NO;
    NSData *data = UIImageJPEGRepresentation(scaled, 0.85);
    NSString *path = [DKSPWallpaperDir() stringByAppendingPathComponent:[scope stringByAppendingString:@".jpg"]];
    if (![data writeToFile:path atomically:YES]) return NO;
    if (![scope isEqualToString:@"header"]) {
        CGFloat radius = DKSPPercent(DKKeyWallpaperBlur, 20) / 100.0 * 40.0;
        UIImage *blurred = DKSPBlurredImage(scaled, radius);
        NSString *blurPath = [DKSPWallpaperDir() stringByAppendingPathComponent:[scope stringByAppendingString:@"-blur.jpg"]];
        [UIImageJPEGRepresentation(blurred, 0.85) writeToFile:blurPath atomically:YES];
    }
    DKSPBumpRevision();
    return YES;
}

static void DKSPClearWallpapers(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *scope in @[ @"global", @"profile", @"message", @"light", @"dark" ]) {
        [fm removeItemAtPath:[DKSPWallpaperDir() stringByAppendingPathComponent:[scope stringByAppendingString:@".jpg"]] error:nil];
        [fm removeItemAtPath:[DKSPWallpaperDir() stringByAppendingPathComponent:[scope stringByAppendingString:@"-blur.jpg"]] error:nil];
    }
    DKSPBumpRevision();
}

#pragma mark - 面板控制器

@interface DKDySkinPanelViewController : UIViewController <PHPickerViewControllerDelegate, UITextFieldDelegate>
@end

@implementation DKDySkinPanelViewController {
    UIScrollView *_scrollView;
    UIStackView *_stack;
    UISegmentedControl *_tabs;
    NSMutableDictionary<NSString *, NSArray<UIButton *> *> *_choiceButtons;
    NSMutableDictionary<NSString *, NSArray<UIButton *> *> *_colorButtons;
    NSString *_pendingScope;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    _choiceButtons = [NSMutableDictionary dictionary];
    _colorButtons = [NSMutableDictionary dictionary];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 56)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *sparkle = [[UILabel alloc] initWithFrame:CGRectMake(16, 14, 28, 28)];
    sparkle.text = @"✨";
    sparkle.font = [UIFont systemFontOfSize:20];
    [header addSubview:sparkle];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(48, 14, 120, 28)];
    title.text = @"DySkin";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    [header addSubview:title];
    UILabel *badge = [[UILabel alloc] initWithFrame:CGRectMake(122, 20, 64, 16)];
    badge.text = DK_VERSION;
    badge.textColor = UIColor.whiteColor;
    badge.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.backgroundColor = [UIColor colorWithRed:0.2 green:0.5 blue:1 alpha:1];
    badge.layer.cornerRadius = 8;
    badge.clipsToBounds = YES;
    [header addSubview:badge];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(self.view.bounds.size.width - 52, 10, 36, 36);
    close.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [close setTitle:@"✕" forState:UIControlStateNormal];
    [close setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    close.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    close.layer.cornerRadius = 18;
    [close addTarget:self action:@selector(dksp_close) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:close];
    [self.view addSubview:header];

    _tabs = [[UISegmentedControl alloc] initWithItems:@[ @"外观", @"消息页", @"个人页" ]];
    _tabs.frame = CGRectMake(16, 64, self.view.bounds.size.width - 32, 34);
    _tabs.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _tabs.selectedSegmentIndex = 0;
    [_tabs addTarget:self action:@selector(dksp_tabChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:_tabs];

    _scrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 106, self.view.bounds.size.width, self.view.bounds.size.height - 106)];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:_scrollView];

    _stack = [[UIStackView alloc] init];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 12;
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_scrollView addSubview:_stack];
    [NSLayoutConstraint activateConstraints:@[
        [_stack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:12],
        [_stack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:16],
        [_stack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-16],
        [_stack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24],
        [_stack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-32],
    ]];

    [self dksp_buildTab:0];
}

- (void)dksp_close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)dksp_tabChanged {
    [self dksp_buildTab:_tabs.selectedSegmentIndex];
}

#pragma mark 行构建

- (UIView *)dksp_section:(NSString *)title {
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    card.layer.cornerRadius = 14;
    UIStackView *inner = [[UIStackView alloc] init];
    inner.axis = UILayoutConstraintAxisVertical;
    inner.spacing = 2;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:8],
        [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [inner.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-8],
    ]];
    UILabel *label = [UILabel new];
    label.text = title;
    label.textColor = [UIColor colorWithWhite:1 alpha:0.55];
    label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    [inner addArrangedSubview:label];
    objc_setAssociatedObject(card, kDKSPKeyAssoc, inner, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return card;
}

- (UIStackView *)dksp_inner:(UIView *)card {
    return objc_getAssociatedObject(card, kDKSPKeyAssoc);
}

- (UILabel *)dksp_rowLabel:(NSString *)title {
    UILabel *label = [UILabel new];
    label.text = title;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:15];
    label.numberOfLines = 2;
    return label;
}

- (UIView *)dksp_switchRow:(NSString *)title key:(NSString *)key {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 10;
    [row addArrangedSubview:[self dksp_rowLabel:title]];
    UISwitch *sw = [UISwitch new];
    sw.on = DKSPBool(key);
    objc_setAssociatedObject(sw, kDKSPKeyAssoc, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [sw addTarget:self action:@selector(dksp_switchChanged:) forControlEvents:UIControlEventValueChanged];
    [row addArrangedSubview:sw];
    [row setCustomSpacing:0 afterView:row.arrangedSubviews.firstObject];
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [row insertArrangedSubview:spacer atIndex:1];
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:40].active = YES;
    return row;
}

- (void)dksp_switchChanged:(UISwitch *)sw {
    NSString *key = objc_getAssociatedObject(sw, kDKSPKeyAssoc);
    if (key) DKSPSetBool(key, sw.isOn);
}

- (UIView *)dksp_choiceRow:(NSString *)title key:(NSString *)key options:(NSArray<NSString *> *)options {
    UIStackView *col = [[UIStackView alloc] init];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 6;
    [col addArrangedSubview:[self dksp_rowLabel:title]];
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.showsHorizontalScrollIndicator = NO;
    [scroll.heightAnchor constraintEqualToConstant:36].active = YES;
    UIStackView *chips = [[UIStackView alloc] init];
    chips.axis = UILayoutConstraintAxisHorizontal;
    chips.spacing = 8;
    chips.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:chips];
    [NSLayoutConstraint activateConstraints:@[
        [chips.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [chips.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [chips.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [chips.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [chips.heightAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.heightAnchor],
    ]];
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    NSInteger selected = DKSPInt(key);
    for (NSInteger i = 0; i < (NSInteger)options.count; i++) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:options[i] forState:UIControlStateNormal];
        [chip setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        chip.contentEdgeInsets = UIEdgeInsetsMake(6, 12, 6, 12);
        chip.layer.cornerRadius = 10;
        chip.layer.borderWidth = 1.5;
        objc_setAssociatedObject(chip, kDKSPKeyAssoc, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(chip, kDKSPIndexAssoc, @(i), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [chip addTarget:self action:@selector(dksp_choiceTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self dksp_styleChip:chip selected:(i == selected)];
        [chips addArrangedSubview:chip];
        [buttons addObject:chip];
    }
    _choiceButtons[key] = buttons;
    [col addArrangedSubview:scroll];
    [col.heightAnchor constraintGreaterThanOrEqualToConstant:64].active = YES;
    return col;
}

- (void)dksp_styleChip:(UIButton *)chip selected:(BOOL)selected {
    chip.backgroundColor = selected ? [UIColor colorWithRed:0.2 green:0.5 blue:1 alpha:0.25]
                                    : [UIColor colorWithWhite:1 alpha:0.08];
    chip.layer.borderColor = selected ? [UIColor colorWithRed:0.2 green:0.5 blue:1 alpha:1].CGColor
                                      : [UIColor colorWithWhite:1 alpha:0.15].CGColor;
}

- (void)dksp_choiceTapped:(UIButton *)chip {
    NSString *key = objc_getAssociatedObject(chip, kDKSPKeyAssoc);
    NSInteger index = [objc_getAssociatedObject(chip, kDKSPIndexAssoc) integerValue];
    if (!key) return;
    DKSPSetInt(key, index);
    for (UIButton *button in _choiceButtons[key]) {
        [self dksp_styleChip:button selected:([objc_getAssociatedObject(button, kDKSPIndexAssoc) integerValue] == index)];
    }
}

- (UIView *)dksp_sliderRow:(NSString *)title key:(NSString *)key default:(NSInteger)def onRelease:(void (^)(void))onRelease {
    UIStackView *col = [[UIStackView alloc] init];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 2;
    UIStackView *head = [[UIStackView alloc] init];
    head.axis = UILayoutConstraintAxisHorizontal;
    [head addArrangedSubview:[self dksp_rowLabel:title]];
    UILabel *value = [UILabel new];
    value.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    value.font = [UIFont systemFontOfSize:13];
    value.text = [NSString stringWithFormat:@"%ld%%", (long)DKSPPercent(key, def)];
    [head addArrangedSubview:value];
    [col addArrangedSubview:head];
    UISlider *slider = [UISlider new];
    slider.minimumValue = 0;
    slider.maximumValue = 100;
    slider.value = DKSPPercent(key, def);
    objc_setAssociatedObject(slider, kDKSPKeyAssoc, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(slider, kDKSPIndexAssoc, value, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (onRelease) objc_setAssociatedObject(slider, kDKSPReleaseAssoc, onRelease, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [slider addTarget:self action:@selector(dksp_sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self action:@selector(dksp_sliderReleased:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [col addArrangedSubview:slider];
    [col.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
    return col;
}

- (void)dksp_sliderChanged:(UISlider *)slider {
    NSString *key = objc_getAssociatedObject(slider, kDKSPKeyAssoc);
    UILabel *value = objc_getAssociatedObject(slider, kDKSPIndexAssoc);
    NSInteger percent = (NSInteger)lround(slider.value);
    if (key) DKSPSetInt(key, percent);
    value.text = [NSString stringWithFormat:@"%ld%%", (long)percent];
}

- (void)dksp_sliderReleased:(UISlider *)slider {
    void (^block)(void) = objc_getAssociatedObject(slider, kDKSPReleaseAssoc);
    if (block) block();
}

- (UIView *)dksp_textRow:(NSString *)title key:(NSString *)key placeholder:(NSString *)placeholder {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 10;
    [row addArrangedSubview:[self dksp_rowLabel:title]];
    UITextField *field = [UITextField new];
    field.text = DKSPString(key);
    field.placeholder = placeholder;
    field.textColor = UIColor.whiteColor;
    field.font = [UIFont systemFontOfSize:14];
    field.textAlignment = NSTextAlignmentRight;
    field.returnKeyType = UIReturnKeyDone;
    field.delegate = self;
    objc_setAssociatedObject(field, kDKSPKeyAssoc, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [field addTarget:self action:@selector(dksp_textChanged:) forControlEvents:UIControlEventEditingChanged];
    [field.widthAnchor constraintEqualToConstant:150].active = YES;
    [row addArrangedSubview:field];
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [row insertArrangedSubview:spacer atIndex:1];
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:40].active = YES;
    return row;
}

- (void)dksp_textChanged:(UITextField *)field {
    NSString *key = objc_getAssociatedObject(field, kDKSPKeyAssoc);
    if (key) DKSPSetString(key, field.text ?: @"");
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (UIView *)dksp_actionRow:(NSString *)title scope:(NSString *)scope {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:[UIColor colorWithRed:0.35 green:0.65 blue:1 alpha:1] forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:15];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    objc_setAssociatedObject(button, kDKSPKeyAssoc, scope, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [button addTarget:self action:@selector(dksp_pickTapped:) forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:40].active = YES;
    return button;
}

- (void)dksp_pickTapped:(UIButton *)button {
    _pendingScope = objc_getAssociatedObject(button, kDKSPKeyAssoc);
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
    config.selectionLimit = 1;
    config.filter = [PHPickerFilter imagesFilter];
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *result = results.firstObject;
    if (!result || !_pendingScope) return;
    NSString *scope = _pendingScope;
    _pendingScope = nil;
    [result.itemProvider loadObjectOfClass:[UIImage class] completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
        if (![object isKindOfClass:[UIImage class]]) return;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            DKSPStoreImage((UIImage *)object, scope);
        });
    }];
}

- (UIView *)dksp_clearRow {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"清除壁纸" forState:UIControlStateNormal];
    [button setTitleColor:[UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1] forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:15];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [button addTarget:self action:@selector(dksp_clearTapped) forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:40].active = YES;
    return button;
}

- (void)dksp_clearTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"清除壁纸"
                                                                   message:@"删除全部壁纸图片？"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"清除" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        DKSPClearWallpapers();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (UIView *)dksp_colorRow:(NSString *)title key:(NSString *)key {
    UIStackView *col = [[UIStackView alloc] init];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 6;
    [col addArrangedSubview:[self dksp_rowLabel:title]];
    UIStackView *swatches = [[UIStackView alloc] init];
    swatches.axis = UILayoutConstraintAxisHorizontal;
    swatches.spacing = 10;
    NSArray<NSString *> *hexes = @[ @"#8B5CF6", @"#3B82F6", @"#EC4899", @"#22C55E", @"#F97316", @"#EF4444", @"#FFFFFF", @"#000000" ];
    NSString *current = DKColorSchemeStoredColor(key, NO);
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    for (NSString *hex in hexes) {
        UIButton *dot = [UIButton buttonWithType:UIButtonTypeSystem];
        dot.backgroundColor = DKColorSchemeRGB(hex);
        dot.layer.cornerRadius = 14;
        dot.layer.borderWidth = 2;
        dot.layer.borderColor = [hex isEqualToString:current] ? UIColor.whiteColor.CGColor : [UIColor colorWithWhite:1 alpha:0.2].CGColor;
        [dot.widthAnchor constraintEqualToConstant:28].active = YES;
        [dot.heightAnchor constraintEqualToConstant:28].active = YES;
        objc_setAssociatedObject(dot, kDKSPKeyAssoc, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(dot, kDKSPIndexAssoc, hex, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [dot addTarget:self action:@selector(dksp_colorTapped:) forControlEvents:UIControlEventTouchUpInside];
        [swatches addArrangedSubview:dot];
        [buttons addObject:dot];
    }
    _colorButtons[key] = buttons;
    [col addArrangedSubview:swatches];
    [col.heightAnchor constraintGreaterThanOrEqualToConstant:64].active = YES;
    return col;
}

- (void)dksp_colorTapped:(UIButton *)dot {
    NSString *key = objc_getAssociatedObject(dot, kDKSPKeyAssoc);
    NSString *hex = objc_getAssociatedObject(dot, kDKSPIndexAssoc);
    if (!key || !hex) return;
    DKSPSetString(key, hex);
    for (UIButton *button in _colorButtons[key]) {
        NSString *buttonHex = objc_getAssociatedObject(button, kDKSPIndexAssoc);
        button.layer.borderColor = [buttonHex isEqualToString:hex] ? UIColor.whiteColor.CGColor : [UIColor colorWithWhite:1 alpha:0.2].CGColor;
    }
}

#pragma mark 页签内容

- (void)dksp_buildTab:(NSInteger)tab {
    for (UIView *view in _stack.arrangedSubviews) {
        [_stack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    [_choiceButtons removeAllObjects];
    [_colorButtons removeAllObjects];

    if (tab == 0) {
        UIView *master = [self dksp_section:@"总开关"];
        [[self dksp_inner:master] addArrangedSubview:[self dksp_switchRow:@"主题与美化总开关" key:DKKeyDySkinEnabled]];
        [_stack addArrangedSubview:master];

        UIView *appearance = [self dksp_section:@"外观与玻璃"];
        [[self dksp_inner:appearance] addArrangedSubview:[self dksp_choiceRow:@"外观模式" key:DKKeyAppearanceMode options:@[ @"跟随系统", @"浅色模式", @"深色模式" ]]];
        [[self dksp_inner:appearance] addArrangedSubview:[self dksp_choiceRow:@"液态玻璃样式" key:DKKeyLiquidGlassStyle options:@[ @"清透玻璃", @"标准液态", @"经典磨砂" ]]];
        [_stack addArrangedSubview:appearance];

        UIView *wallpaper = [self dksp_section:@"壁纸"];
        UIStackView *w = [self dksp_inner:wallpaper];
        [w addArrangedSubview:[self dksp_switchRow:@"启用壁纸" key:DKKeyWallpaperEnabled]];
        [w addArrangedSubview:[self dksp_actionRow:@"全局壁纸" scope:@"global"]];
        [w addArrangedSubview:[self dksp_switchRow:@"分页面壁纸" key:DKKeyWallpaperSeparate]];
        [w addArrangedSubview:[self dksp_actionRow:@"主页壁纸" scope:@"profile"]];
        [w addArrangedSubview:[self dksp_actionRow:@"消息页壁纸" scope:@"message"]];
        [w addArrangedSubview:[self dksp_switchRow:@"深浅分开" key:DKKeyWallpaperLightDark]];
        [w addArrangedSubview:[self dksp_actionRow:@"浅色壁纸" scope:@"light"]];
        [w addArrangedSubview:[self dksp_actionRow:@"深色壁纸" scope:@"dark"]];
        [w addArrangedSubview:[self dksp_sliderRow:@"模糊强度" key:DKKeyWallpaperBlur default:20 onRelease:^{
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                DKSPRegenBlurs();
                DKSPBumpRevision();
            });
        }]];
        [w addArrangedSubview:[self dksp_clearRow]];
        [_stack addArrangedSubview:wallpaper];

        UIView *tint = [self dksp_section:@"玻璃染色"];
        UIStackView *t = [self dksp_inner:tint];
        [t addArrangedSubview:[self dksp_switchRow:@"启用玻璃染色" key:DKKeyGlassTintEnabled]];
        [t addArrangedSubview:[self dksp_colorRow:@"染色颜色" key:DKKeyGlassTintColor]];
        [t addArrangedSubview:[self dksp_sliderRow:@"染色浓度" key:DKKeyGlassTintAlpha default:25 onRelease:nil]];
        [_stack addArrangedSubview:tint];
    } else if (tab == 1) {
        UIView *widgets = [self dksp_section:@"小组件"];
        UIStackView *w = [self dksp_inner:widgets];
        [w addArrangedSubview:[self dksp_switchRow:@"启用小组件" key:DKKeyWidgetEnabled]];
        [w addArrangedSubview:[self dksp_switchRow:@"时钟" key:DKKeyWidgetClock]];
        [w addArrangedSubview:[self dksp_switchRow:@"倒计时" key:DKKeyWidgetCountdown]];
        [w addArrangedSubview:[self dksp_textRow:@"倒计时标题" key:DKKeyWidgetCountdownTitle placeholder:@"倒计时"]];
        [w addArrangedSubview:[self dksp_textRow:@"倒计时日期" key:DKKeyWidgetCountdownDate placeholder:@"2027-01-01"]];
        [w addArrangedSubview:[self dksp_switchRow:@"每日语录" key:DKKeyWidgetQuote]];
        [w addArrangedSubview:[self dksp_switchRow:@"运势" key:DKKeyWidgetFortune]];
        [w addArrangedSubview:[self dksp_switchRow:@"今日心情" key:DKKeyWidgetMood]];
        [w addArrangedSubview:[self dksp_switchRow:@"习惯打卡" key:DKKeyWidgetHabit]];
        [w addArrangedSubview:[self dksp_textRow:@"习惯名称" key:DKKeyWidgetHabitName placeholder:@"习惯打卡"]];
        [w addArrangedSubview:[self dksp_switchRow:@"情侣天数" key:DKKeyWidgetCouple]];
        [w addArrangedSubview:[self dksp_textRow:@"情侣名字" key:DKKeyWidgetCoupleNames placeholder:@"我们"]];
        [w addArrangedSubview:[self dksp_textRow:@"在一起的日期" key:DKKeyWidgetCoupleDate placeholder:@"2024-02-14"]];
        [_stack addArrangedSubview:widgets];

        UIView *banner = [self dksp_section:@"消息横幅"];
        [[self dksp_inner:banner] addArrangedSubview:[self dksp_switchRow:@"消息横幅美化" key:DKKeyBannerGlassEnabled]];
        [_stack addArrangedSubview:banner];
    } else {
        UIView *header = [self dksp_section:@"主页头部"];
        UIStackView *h = [self dksp_inner:header];
        [h addArrangedSubview:[self dksp_choiceRow:@"头部样式" key:DKKeyHeaderStyle options:@[ @"关闭", @"便当格", @"拍立得", @"杂志风", @"日历", @"明信片", @"波浪", @"画廊", @"拼贴" ]]];
        [h addArrangedSubview:[self dksp_actionRow:@"封面图" scope:@"header"]];
        [h addArrangedSubview:[self dksp_textRow:@"头部标题" key:DKKeyHeaderTitle placeholder:@"我的主页"]];
        [h addArrangedSubview:[self dksp_textRow:@"头部副标题" key:DKKeyHeaderSubtitle placeholder:@"留空不显示"]];
        [h addArrangedSubview:[self dksp_switchRow:@"头像渐变光环" key:DKKeyHeaderAvatarRing]];
        [h addArrangedSubview:[self dksp_switchRow:@"数据光效" key:DKKeyHeaderStatsGlow]];
        [h addArrangedSubview:[self dksp_sliderRow:@"光效速度" key:DKKeyHeaderStatsGlowSpeed default:30 onRelease:nil]];
        [_stack addArrangedSubview:header];

        UIView *components = [self dksp_section:@"主页组件"];
        UIStackView *c = [self dksp_inner:components];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏资料区" key:DKKeyProfileHideNameArea]];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏简介" key:DKKeyProfileHideSignature]];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏统计数据" key:DKKeyProfileHideStats]];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏标签区" key:DKKeyProfileHideTags]];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏快捷入口" key:DKKeyProfileHideShortcuts]];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏服务区" key:DKKeyProfileHideServices]];
        [c addArrangedSubview:[self dksp_switchRow:@"隐藏提醒横幅" key:DKKeyProfileHideRemindBanner]];
        [_stack addArrangedSubview:components];

        UIView *floatMenu = [self dksp_section:@"悬浮菜单"];
        [[self dksp_inner:floatMenu] addArrangedSubview:[self dksp_switchRow:@"主页悬浮功能菜单" key:DKKeyFloatMenuEnabled]];
        [_stack addArrangedSubview:floatMenu];

        UIView *tabs = [self dksp_section:@"作品栏标签"];
        UIStackView *tb = [self dksp_inner:tabs];
        [tb addArrangedSubview:[self dksp_switchRow:@"作品栏标签隐藏" key:DKKeyProfileTabHideEnabled]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「作品」" key:DKKeyProfileTabHideWorks]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「动态」" key:DKKeyProfileTabHideDynamics]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「喜欢」" key:DKKeyProfileTabHideLikes]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「收藏」" key:DKKeyProfileTabHideFavorites]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「合集」" key:DKKeyProfileTabHideCollections]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「商品」" key:DKKeyProfileTabHideGoods]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「音乐」" key:DKKeyProfileTabHideMusic]];
        [tb addArrangedSubview:[self dksp_switchRow:@"隐藏「专辑」" key:DKKeyProfileTabHideAlbums]];
        [_stack addArrangedSubview:tabs];

        UIView *other = [self dksp_section:@"他人主页"];
        UIStackView *o = [self dksp_inner:other];
        [o addArrangedSubview:[self dksp_choiceRow:@"他人主页美化" key:DKKeyOtherProfileStyle options:@[ @"关闭", @"星幕画报", @"玻璃档案卡", @"电影海报" ]]];
        [o addArrangedSubview:[self dksp_switchRow:@"深浅色自适应" key:DKKeyOtherProfileAdaptiveScrim]];
        [o addArrangedSubview:[self dksp_switchRow:@"合集悬浮胶囊" key:DKKeyOtherProfileCollectionCapsule]];
        [o addArrangedSubview:[self dksp_switchRow:@"轻点复制抖音号" key:DKKeyOtherProfileCopyID]];
        [o addArrangedSubview:[self dksp_switchRow:@"喜欢小锁" key:DKKeyOtherProfileLikeLock]];
        [o addArrangedSubview:[self dksp_switchRow:@"关注按钮玫瑰玻璃" key:DKKeyOtherProfileRoseFollow]];
        [_stack addArrangedSubview:other];

        UIView *pill = [self dksp_section:@"胶囊底栏"];
        UIStackView *p = [self dksp_inner:pill];
        [p addArrangedSubview:[self dksp_switchRow:@"胶囊指示器" key:DKKeyPillIndicator]];
        [p addArrangedSubview:[self dksp_choiceRow:@"指示器样式" key:DKKeyPillIndicatorStyle options:@[ @"半透白", @"品牌红", @"渐变" ]]];
        [_stack addArrangedSubview:pill];

        UIView *ambience = [self dksp_section:@"氛围动效"];
        UIStackView *a = [self dksp_inner:ambience];
        [a addArrangedSubview:[self dksp_switchRow:@"光球" key:DKKeyAmbienceOrbs]];
        [a addArrangedSubview:[self dksp_switchRow:@"光球视差" key:DKKeyAmbienceParallax]];
        [a addArrangedSubview:[self dksp_switchRow:@"星点粒子" key:DKKeyAmbienceSparkles]];
        [a addArrangedSubview:[self dksp_sliderRow:@"粒子密度" key:DKKeyAmbienceSparkleDensity default:30 onRelease:nil]];
        [a addArrangedSubview:[self dksp_choiceRow:@"作用页面" key:DKKeyAmbiencePages options:@[ @"主页和消息页", @"仅主页", @"仅消息页" ]]];
        [_stack addArrangedSubview:ambience];
    }
    [_scrollView setContentOffset:CGPointZero animated:NO];
}

@end

#pragma mark - 消息页入口

@interface UIViewController (DKDySkinPanelEntry)
- (void)dksp_openPanel;
@end

static const NSInteger kDKSPEntryTag = 0xD51C;

static void DKSPInstallEntry(UIViewController *vc) {
    if (!vc) return;
    UINavigationItem *item = vc.navigationItem;
    if (!item) return;
    for (UIBarButtonItem *existing in item.rightBarButtonItems) {
        if (existing.tag == kDKSPEntryTag) return;
    }
    UIBarButtonItem *button = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"]
                                                               style:UIBarButtonItemStylePlain
                                                              target:vc
                                                              action:@selector(dksp_openPanel)];
    button.tag = kDKSPEntryTag;
    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray arrayWithObject:button];
    if (item.rightBarButtonItems.count) [items addObjectsFromArray:item.rightBarButtonItems];
    item.rightBarButtonItems = items;
}

// 41.3.0 消息页外层是 AWEIMMessageTabViewController，聊天列表是其子控制器：
// 导航栏显示的是外层控制器的 navigationItem，只挂内层会看不见入口，两层都挂。
%hook AWEIMMessageTabViewController

- (void)viewDidLoad {
    %orig;
    DKSPInstallEntry((UIViewController *)self);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    DKSPInstallEntry((UIViewController *)self);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    DKSPInstallEntry((UIViewController *)self);
}

%new
- (void)dksp_openPanel {
    DKDySkinPanelViewController *panel = [DKDySkinPanelViewController new];
    panel.modalPresentationStyle = UIModalPresentationPageSheet;
    [(UIViewController *)self presentViewController:panel animated:YES completion:nil];
}

%end

%hook AWEIMChatListViewController

- (void)viewDidLoad {
    %orig;
    DKSPInstallEntry((UIViewController *)self);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    DKSPInstallEntry((UIViewController *)self);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    DKSPInstallEntry((UIViewController *)self);
}

%new
- (void)dksp_openPanel {
    DKDySkinPanelViewController *panel = [DKDySkinPanelViewController new];
    panel.modalPresentationStyle = UIModalPresentationPageSheet;
    [(UIViewController *)self presentViewController:panel animated:YES completion:nil];
}

%end
