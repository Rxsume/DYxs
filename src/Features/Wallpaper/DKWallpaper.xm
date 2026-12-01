//
//  DKWallpaper.xm
//  DYxs
//
//  壁纸系统（移植自 DySkin v1.6.0 的壁纸功能，按行为重写）：
//  - 相册/文件选图作页面背景，存 Documents/DYxsWallpaper/。
//  - 三个槽位：全局、主页、消息页；分页面开关关时主页/消息页都用全局图。
//  - 模糊强度 0–100：选图时用 vImage 预渲染模糊图并缓存，改强度时重渲染。
//  - 亮度自适应：采样图片平均亮度，亮图自动加深色遮罩，保证浅色文字可读。
//  - 挂载：主页 AWEProfileBaseContainerViewController、消息页
//    AWEIMChatListViewController，壁纸层插到根视图最底层并清掉主滚动视图底色。
//

#import "DouyinHeaders.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import "DKAppearance.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Accelerate/Accelerate.h>
#import <objc/runtime.h>

@interface AWEIMChatListViewController : UIViewController
@end

typedef NS_ENUM(NSInteger, DKWallpaperScope) {
    DKWallpaperScopeGlobal = 0,
    DKWallpaperScopeProfile,
    DKWallpaperScopeMessage,
    DKWallpaperScopeLight,
    DKWallpaperScopeDark,
};

static NSString *const DKWallpaperRevisionKey = @"DYxsWallpaperRevision";

static NSString *DKWallpaperDir(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"DYxsWallpaper"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return dir;
}

static NSString *DKWallpaperScopeName(DKWallpaperScope scope) {
    switch (scope) {
        case DKWallpaperScopeProfile: return @"profile";
        case DKWallpaperScopeMessage: return @"message";
        case DKWallpaperScopeLight: return @"light";
        case DKWallpaperScopeDark: return @"dark";
        default: return @"global";
    }
}

static NSString *DKWallpaperPath(DKWallpaperScope scope, BOOL blurred) {
    NSString *name = blurred
        ? [NSString stringWithFormat:@"%@-blur.jpg", DKWallpaperScopeName(scope)]
        : [NSString stringWithFormat:@"%@.jpg", DKWallpaperScopeName(scope)];
    return [DKWallpaperDir() stringByAppendingPathComponent:name];
}

static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }

static BOOL DKWallpaperEnabled(void) {
    return DKDySkinOn() && [NSUserDefaults.standardUserDefaults boolForKey:DKKeyWallpaperEnabled];
}

static BOOL DKWallpaperSeparate(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyWallpaperSeparate];
}

static BOOL DKWallpaperLightDarkOn(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyWallpaperLightDark];
}

// 内置默认壁纸：浅色「默认柔光」粉蓝渐变、深色「默认深空」深紫渐变，程序生成并缓存。
static UIImage *DKWallpaperDefaultImage(BOOL dark) {
    static UIImage *lightImage;
    static UIImage *darkImage;
    if (dark && darkImage) return darkImage;
    if (!dark && lightImage) return lightImage;
    CGSize size = UIScreen.mainScreen.bounds.size;
    UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    NSArray *colors = dark
        ? @[(__bridge id)[UIColor colorWithRed:0.10 green:0.08 blue:0.22 alpha:1].CGColor,
            (__bridge id)[UIColor colorWithRed:0.23 green:0.14 blue:0.38 alpha:1].CGColor,
            (__bridge id)[UIColor colorWithRed:0.06 green:0.05 blue:0.14 alpha:1].CGColor]
        : @[(__bridge id)[UIColor colorWithRed:0.78 green:0.85 blue:0.98 alpha:1].CGColor,
            (__bridge id)[UIColor colorWithRed:0.97 green:0.85 blue:0.90 alpha:1].CGColor,
            (__bridge id)[UIColor colorWithRed:0.98 green:0.90 blue:0.80 alpha:1].CGColor];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGColorSpaceRelease(space);
    if (gradient) {
        CGContextDrawLinearGradient(ctx, gradient, CGPointMake(0, 0), CGPointMake(size.width, size.height), 0);
        CGGradientRelease(gradient);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (dark) darkImage = image; else lightImage = image;
    return image;
}

static NSInteger DKWallpaperBlurPercent(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![defaults objectForKey:DKKeyWallpaperBlur]) return 20;
    return MAX(0, MIN(100, [defaults integerForKey:DKKeyWallpaperBlur]));
}

// 页面实际用的槽位：深浅分开时按外观模式取浅/深槽位；否则分页面开且该页有自己的图时用自己的，再否则用全局。
static DKWallpaperScope DKWallpaperEffectiveScope(DKWallpaperScope page) {
    if (DKWallpaperLightDarkOn()) {
        return DKAppearanceIsDark() ? DKWallpaperScopeDark : DKWallpaperScopeLight;
    }
    if (DKWallpaperSeparate() &&
        [NSFileManager.defaultManager fileExistsAtPath:DKWallpaperPath(page, NO)]) {
        return page;
    }
    return DKWallpaperScopeGlobal;
}

static BOOL DKWallpaperHasImage(DKWallpaperScope scope) {
    return [NSFileManager.defaultManager fileExistsAtPath:DKWallpaperPath(scope, NO)];
}

// 平均亮度 0–1：把图缩到 1×1 取像素。
static CGFloat DKWallpaperLuminance(UIImage *image) {
    if (!image.CGImage) return 0;
    unsigned char pixel[4] = {0, 0, 0, 0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!ctx) return 0;
    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), image.CGImage);
    CGContextRelease(ctx);
    return (0.2126 * pixel[0] + 0.7152 * pixel[1] + 0.0722 * pixel[2]) / 255.0;
}

// vImage 三次盒式模糊近似高斯；radius 为像素半径。
static UIImage *DKWallpaperBlurredImage(UIImage *image, CGFloat radius) {
    if (!image.CGImage || radius < 1) return image;
    CGImageRef src = image.CGImage;
    size_t width = CGImageGetWidth(src);
    size_t height = CGImageGetHeight(src);
    if (!width || !height) return image;
    vImage_Buffer inBuf = {0}, outBuf = {0};
    vImage_CGImageFormat format = {
        .bitsPerComponent = 8, .bitsPerPixel = 32,
        .colorSpace = CGColorSpaceCreateDeviceRGB(),
        .bitmapInfo = kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big,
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

// 缩放到屏幕尺寸并存为 JPEG；模糊版按当前强度一并生成。
static BOOL DKWallpaperStoreImage(UIImage *image, DKWallpaperScope scope) {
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
    if (![data writeToFile:DKWallpaperPath(scope, NO) atomically:YES]) return NO;
    CGFloat radius = DKWallpaperBlurPercent() / 100.0 * 40.0;
    UIImage *blurred = DKWallpaperBlurredImage(scaled, radius);
    NSData *blurData = UIImageJPEGRepresentation(blurred, 0.85);
    [blurData writeToFile:DKWallpaperPath(scope, YES) atomically:YES];
    return YES;
}

static void DKWallpaperRerenderBlur(void) {
    CGFloat radius = DKWallpaperBlurPercent() / 100.0 * 40.0;
    for (NSInteger scope = 0; scope <= 4; scope++) {
        NSString *path = DKWallpaperPath((DKWallpaperScope)scope, NO);
        UIImage *image = [UIImage imageWithContentsOfFile:path];
        if (!image) continue;
        UIImage *blurred = DKWallpaperBlurredImage(image, radius);
        [UIImageJPEGRepresentation(blurred, 0.85) writeToFile:DKWallpaperPath((DKWallpaperScope)scope, YES)
                                                   atomically:YES];
    }
}

static void DKWallpaperBumpRevision(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setInteger:[defaults integerForKey:DKWallpaperRevisionKey] + 1 forKey:DKWallpaperRevisionKey];
}

static UIImage *DKWallpaperImageForPage(DKWallpaperScope page, CGFloat *outScrimAlpha) {
    DKWallpaperScope scope = DKWallpaperEffectiveScope(page);
    NSString *path = DKWallpaperPath(scope, DKWallpaperBlurPercent() > 0);
    UIImage *image = [UIImage imageWithContentsOfFile:path];
    if (!image && DKWallpaperBlurPercent() > 0) {
        image = [UIImage imageWithContentsOfFile:DKWallpaperPath(scope, NO)];
    }
    // 深浅分开且该槽位没选图：用内置默认渐变。
    if (!image && DKWallpaperLightDarkOn()) {
        image = DKWallpaperDefaultImage(scope == DKWallpaperScopeDark);
    }
    if (outScrimAlpha) {
        CGFloat luminance = DKWallpaperLuminance(image);
        *outScrimAlpha = MAX(0.0, MIN(0.55, (luminance - 0.25) * 0.9));
    }
    return image;
}

// 已挂载壁纸的页面，设置变更时统一刷新。
static NSHashTable<UIViewController *> *gDKWallpaperPages;
static char kDKWallpaperImageViewKey;
static char kDKWallpaperScrimKey;
static char kDKWallpaperScopeKey;
static char kDKWallpaperOriginalBGKey;

static UIScrollView *DKWallpaperMainScrollView(UIView *view, int depth) {
    if (!view || depth > 6) return nil;
    if ([view isKindOfClass:UIScrollView.class] &&
        ([view isKindOfClass:UITableView.class] || [view isKindOfClass:UICollectionView.class])) {
        return (UIScrollView *)view;
    }
    for (UIView *sub in view.subviews) {
        UIScrollView *found = DKWallpaperMainScrollView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void DKWallpaperApply(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    DKWallpaperScope page = (DKWallpaperScope)[objc_getAssociatedObject(vc, &kDKWallpaperScopeKey) integerValue];
    UIImageView *imageView = objc_getAssociatedObject(vc, &kDKWallpaperImageViewKey);
    UIView *scrim = objc_getAssociatedObject(vc, &kDKWallpaperScrimKey);
    CGFloat scrimAlpha = 0;
    UIImage *image = DKWallpaperEnabled() ? DKWallpaperImageForPage(page, &scrimAlpha) : nil;
    if (!image) {
        [imageView removeFromSuperview];
        [scrim removeFromSuperview];
        UIColor *original = objc_getAssociatedObject(vc, &kDKWallpaperOriginalBGKey);
        if (original) vc.view.backgroundColor = original;
        return;
    }
    if (!imageView) {
        if (!objc_getAssociatedObject(vc, &kDKWallpaperOriginalBGKey) && vc.view.backgroundColor) {
            objc_setAssociatedObject(vc, &kDKWallpaperOriginalBGKey, vc.view.backgroundColor,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        imageView = [[UIImageView alloc] initWithFrame:vc.view.bounds];
        imageView.contentMode = UIViewContentModeScaleAspectFill;
        imageView.clipsToBounds = YES;
        imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        imageView.userInteractionEnabled = NO;
        [vc.view insertSubview:imageView atIndex:0];
        objc_setAssociatedObject(vc, &kDKWallpaperImageViewKey, imageView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        scrim = [[UIView alloc] initWithFrame:vc.view.bounds];
        scrim.backgroundColor = UIColor.blackColor;
        scrim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        scrim.userInteractionEnabled = NO;
        [vc.view insertSubview:scrim aboveSubview:imageView];
        objc_setAssociatedObject(vc, &kDKWallpaperScrimKey, scrim, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (imageView.superview != vc.view) {
        [vc.view insertSubview:imageView atIndex:0];
        [vc.view insertSubview:scrim aboveSubview:imageView];
    }
    imageView.frame = vc.view.bounds;
    scrim.frame = vc.view.bounds;
    imageView.image = image;
    scrim.alpha = scrimAlpha;
    vc.view.backgroundColor = UIColor.clearColor;
    UIScrollView *scroll = DKWallpaperMainScrollView(vc.view, 0);
    if (scroll) scroll.backgroundColor = UIColor.clearColor;
}

static void DKWallpaperRefreshAll(void) {
    for (UIViewController *vc in gDKWallpaperPages.allObjects) {
        DKWallpaperApply(vc);
    }
}

static void DKWallpaperTrack(UIViewController *vc, DKWallpaperScope page) {
    if (!gDKWallpaperPages) gDKWallpaperPages = [NSHashTable weakObjectsHashTable];
    objc_setAssociatedObject(vc, &kDKWallpaperScopeKey, @(page), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gDKWallpaperPages addObject:vc];
    DKWallpaperApply(vc);
}

%hook AWEProfileBaseContainerViewController

- (void)viewDidLoad {
    %orig;
    DKWallpaperTrack(self, DKWallpaperScopeProfile);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig(animated);
    DKWallpaperApply(self);
}

%end

%hook AWEIMChatListViewController

- (void)viewDidLoad {
    %orig;
    DKWallpaperTrack(self, DKWallpaperScopeMessage);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig(animated);
    DKWallpaperApply(self);
}

%end

#pragma mark - 选图

static char kDKWallpaperPickerRelay;
static BOOL gDKWallpaperPickerBusy;

static void DKWallpaperShowAlert(UIViewController *presenter, NSString *title, NSString *message) {
    if (!presenter.view.window) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

@interface DKWallpaperPickerRelay : NSObject <PHPickerViewControllerDelegate, UIDocumentPickerDelegate,
                                              UIAdaptivePresentationControllerDelegate>
@property (nonatomic, weak) UIViewController *presenter;
@property (nonatomic) DKWallpaperScope scope;
@end

@implementation DKWallpaperPickerRelay

- (void)importURL:(NSURL *)url {
    BOOL access = [url startAccessingSecurityScopedResource];
    NSNumber *length = nil;
    [url getResourceValue:&length forKey:NSURLFileSizeKey error:NULL];
    NSData *data = url && length && length.unsignedLongLongValue <= 32 * 1024 * 1024
        ? [NSData dataWithContentsOfURL:url options:0 error:NULL] : nil;
    if (access) [url stopAccessingSecurityScopedResource];
    DKWallpaperScope scope = self.scope;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *image = data ? [UIImage imageWithData:data] : nil;
        BOOL ok = DKWallpaperStoreImage(image, scope);
        dispatch_async(dispatch_get_main_queue(), ^{
            gDKWallpaperPickerBusy = NO;
            if (ok) {
                DKWallpaperBumpRevision();
                DKWallpaperRefreshAll();
                DKSettingsReloadCurrentPage();
            } else {
                DKWallpaperShowAlert(self.presenter, @"无法设置壁纸", @"无法读取这张图片，换一张试试。");
            }
        });
    });
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider = results.firstObject.itemProvider;
    [picker dismissViewControllerAnimated:YES completion:^{
        if (!provider) { gDKWallpaperPickerBusy = NO; return; }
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
    gDKWallpaperPickerBusy = NO;
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
    gDKWallpaperPickerBusy = NO;
}

@end

static void DKWallpaperPresentPicker(DKWallpaperScope scope, UIViewController *presenter, BOOL album) {
    if (!presenter.view.window || presenter.presentedViewController || gDKWallpaperPickerBusy) return;
    gDKWallpaperPickerBusy = YES;
    DKWallpaperPickerRelay *relay = [[DKWallpaperPickerRelay alloc] init];
    relay.presenter = presenter;
    relay.scope = scope;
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
    objc_setAssociatedObject(picker, &kDKWallpaperPickerRelay, relay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [presenter presentViewController:picker animated:YES completion:nil];
    picker.presentationController.delegate = relay;
}

static void DKWallpaperPickSource(DKWallpaperScope scope, UIViewController *presenter) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择壁纸图片" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从相册选择" style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        DKWallpaperPresentPicker(scope, presenter, YES);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从文件选择" style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        DKWallpaperPresentPicker(scope, presenter, NO);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:sheet animated:YES completion:nil];
}

static void DKWallpaperConfirmClear(UIViewController *presenter) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"清除壁纸"
                                                                   message:@"删除已设置的全部壁纸图片？"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"清除" style:UIAlertActionStyleDestructive
                                            handler:^(__unused UIAlertAction *action) {
        for (NSInteger scope = 0; scope <= 4; scope++) {
            [NSFileManager.defaultManager removeItemAtPath:DKWallpaperPath((DKWallpaperScope)scope, NO) error:NULL];
            [NSFileManager.defaultManager removeItemAtPath:DKWallpaperPath((DKWallpaperScope)scope, YES) error:NULL];
        }
        DKWallpaperBumpRevision();
        DKWallpaperRefreshAll();
        DKSettingsReloadCurrentPage();
    }]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

static AWESettingItemModel *DKWallpaperPickRow(NSString *key, NSString *title, DKWallpaperScope scope) {
    NSString *detail = DKWallpaperHasImage(scope) ? @"已设置，点击更换" : @"未设置";
    AWESettingItemModel *item = DKMakeAction(key, title, detail,
        ^(__unused AWESettingItemModel *it, UIViewController *presenter) {
            DKWallpaperPickSource(scope, presenter);
        });
    return DKSettingsWithoutBackup(item);
}

%ctor {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{DKKeyDySkinEnabled: @YES}];
    DKSettingsRegister(DKKeyDySkinEnabled, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyDySkinEnabled, @"主题与美化总开关", @"关掉后壁纸、消息页小组件、主页头部、悬浮胶囊底栏、氛围动效、玻璃染色全部不生效。");
    });
    DKSettingsRegister(DKKeyWallpaperEnabled, ^AWESettingItemModel *{
        AWESettingItemModel *item = DKMakeSwitch(DKKeyWallpaperEnabled, @"启用壁纸",
                                                 @"把选好的图片作主页与消息页的背景。");
        return DKSettingsOnChange(item, ^{ DKWallpaperRefreshAll(); });
    });
    DKSettingsRegister(DKKeyWallpaperPickGlobal, ^AWESettingItemModel *{
        return DKWallpaperPickRow(DKKeyWallpaperPickGlobal, @"全局壁纸", DKWallpaperScopeGlobal);
    });
    DKSettingsRegister(DKKeyWallpaperSeparate, ^AWESettingItemModel *{
        AWESettingItemModel *item = DKMakeSwitch(DKKeyWallpaperSeparate, @"分页面壁纸",
                                                 @"主页、消息页各用各的壁纸；没单独设的页面用全局壁纸。");
        return DKSettingsOnChange(item, ^{ DKWallpaperRefreshAll(); });
    });
    DKSettingsRegister(DKKeyWallpaperPickProfile, ^AWESettingItemModel *{
        return DKWallpaperPickRow(DKKeyWallpaperPickProfile, @"主页壁纸", DKWallpaperScopeProfile);
    });
    DKSettingsRegister(DKKeyWallpaperPickMessage, ^AWESettingItemModel *{
        return DKWallpaperPickRow(DKKeyWallpaperPickMessage, @"消息页壁纸", DKWallpaperScopeMessage);
    });
    DKSettingsRegister(DKKeyWallpaperLightDark, ^AWESettingItemModel *{
        AWESettingItemModel *item = DKMakeSwitch(DKKeyWallpaperLightDark, @"深浅分开",
                                                 @"按外观模式分别用浅色/深色壁纸；没选图时用内置默认柔光/深空渐变。");
        return DKSettingsOnChange(item, ^{ DKWallpaperRefreshAll(); });
    });
    DKSettingsRegister(DKKeyWallpaperPickLight, ^AWESettingItemModel *{
        return DKWallpaperPickRow(DKKeyWallpaperPickLight, @"浅色壁纸", DKWallpaperScopeLight);
    });
    DKSettingsRegister(DKKeyWallpaperPickDark, ^AWESettingItemModel *{
        return DKWallpaperPickRow(DKKeyWallpaperPickDark, @"深色壁纸", DKWallpaperScopeDark);
    });
    DKSettingsRegister(DKKeyAppearanceMode, ^AWESettingItemModel *{
        AWESettingItemModel *item = DKMakeChoice(DKKeyAppearanceMode, @"外观模式",
                                                 @[ @"跟随系统", @"浅色模式", @"深色模式" ]);
        return DKSettingsOnChange(item, ^{ DKWallpaperRefreshAll(); });
    });
    DKSettingsRegister(DKKeyLiquidGlassStyle, ^AWESettingItemModel *{
        return DKMakeChoice(DKKeyLiquidGlassStyle, @"液态玻璃样式",
                            @[ @"清透玻璃", @"标准液态", @"经典磨砂" ]);
    });
    DKSettingsRegister(DKKeyWallpaperBlur, ^AWESettingItemModel *{
        return DKMakePercentSlider(DKKeyWallpaperBlur, @"模糊强度", @"壁纸背景的模糊程度，0 为不模糊。",
                                   20, ^(__unused NSInteger percent) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                DKWallpaperRerenderBlur();
                dispatch_async(dispatch_get_main_queue(), ^{
                    DKWallpaperBumpRevision();
                    DKWallpaperRefreshAll();
                });
            });
        });
    });
    DKSettingsRegister(DKKeyWallpaperClear, ^AWESettingItemModel *{
        AWESettingItemModel *item = DKMakeAction(DKKeyWallpaperClear, @"清除壁纸", @"删除全部壁纸图片",
            ^(__unused AWESettingItemModel *it, UIViewController *presenter) {
                DKWallpaperConfirmClear(presenter);
            });
        return DKSettingsMarkDestructive(DKSettingsWithoutBackup(item));
    });
}
