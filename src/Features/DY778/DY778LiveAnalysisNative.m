// 项目许可见 LICENSE，第三方声明见 NOTICE。
// DYxs 裁剪版：仅保留灯牌助手用的原生 GET 通道
// （APIOrigin/SecUserID/Get/Cancel）；上游直播数据分析的 IM 消息观察
// （LANativeObserve）未合并。LAText/LAIdentifier 取自上游
// DY778LiveAnalysisModel 的同名小函数，避免整带分析模型。
#import "DY778LiveAnalysisNative.h"
#import "DY778Core.h"
#import <objc/message.h>
#include <string.h>

static NSString *DY778LAText(id v) { return [v isKindOfClass:NSString.class] ? v : [v isKindOfClass:NSNumber.class] ? [v stringValue] : @""; }
static NSString *DY778LAInteger(id v) {
    if ([v isKindOfClass:NSNumber.class] && ([v class]==[@(YES) class] || strchr("fd",[v objCType][0]))) return @"";
    NSString *s=DY778LAText(v); if (!s.length || s.length>20) return @"";
    for (NSUInteger i=0;i<s.length;i++) if ([s characterAtIndex:i]<'0' || [s characterAtIndex:i]>'9') return @"";
    if (s.length==20 && [s compare:@"18446744073709551615"]==NSOrderedDescending) return @"";
    return s;
}
static NSString *DY778LAIdentifier(id value) {
    NSString *s=DY778LAInteger(value);
    for (NSUInteger i=0;i<s.length;i++) if ([s characterAtIndex:i]!='0') return s;
    return nil;
}

NSNotificationName const DY778LANativeMessageNotification=@"DY778LANativeMessageNotification";
static BOOL LAHas(id target, SEL selector, const char *result, const char *args) {
    NSMethodSignature *sig=[target methodSignatureForSelector:selector];
    if (!sig || sig.numberOfArguments!=strlen(args)+2 || !strchr(result,sig.methodReturnType[0])) return NO;
    for (NSUInteger i=0;i<strlen(args);i++) {
        const char *type=[sig getArgumentTypeAtIndex:i+2]; while (*type && strchr("rnNoORV",*type)) type++;
        if (*type!=args[i]) return NO;
    } return YES;
}
static id LAGet(id object,NSString *name) {
    SEL sel=NSSelectorFromString(name); if (!object || !LAHas(object,sel,"@","")) return nil;
    @try { return ((id (*)(id,SEL))objc_msgSend)(object,sel); } @catch (__unused NSException *e) { return nil; }
}
NSString *DY778LANativeAPIOrigin(void) {
    id raw=LAGet(NSClassFromString(@"IESLiveHTTPClientWrapper"),@"getCurrentHostURL");
    NSString *text=[raw isKindOfClass:NSURL.class] ? [raw absoluteString] : DY778LAText(raw);
    NSURLComponents *url=[NSURLComponents componentsWithString:text]; NSString *host=url.host.lowercaseString;
    BOOL known=[host isEqual:@"webcast.amemv.com"] || ([host hasPrefix:@"webcast"] && [host hasSuffix:@".douyin.com"]);
    if (!known || ![url.scheme.lowercaseString isEqual:@"https"] || url.user || url.password || (url.port && url.port.integerValue!=443))
        return @"https://webcast.amemv.com";
    url.path=@""; url.query=nil; url.fragment=nil; return url.string;
}
NSString *DY778LANativeSecUserID(void) {
    NSString *owner=DY778LAIdentifier(DY778CurrentAccountID()); if (!owner) return @"";
    id service=LAGet(NSClassFromString(@"AWEUserService"),@"sharedService");
    for (NSString *selector in @[@"currentLoginUser",@"currentUser"]) {
        id user=LAGet(service,selector);
        NSString *uid=DY778LAIdentifier(LAGet(user,@"userID")); id raw=LAGet(user,@"secUserID");
        NSString *sec=[raw isKindOfClass:NSString.class] ? raw : nil;
        if (![uid isEqual:owner] || !sec.length || ![owner isEqual:DY778LAIdentifier(DY778CurrentAccountID())]) continue;
        return sec;
    }
    return @"";
}
BOOL DY778LANativeGet(NSString *path,NSDictionary *params,NSTimeInterval timeout,void (^reply)(id,NSError *),id *task) {
    if ([path isEqual:@"/webcast/ranklist/hour_detail/"]) {
        NSMutableDictionary *scoped=[params mutableCopy] ?: [NSMutableDictionary new];
        scoped[@"sec_user_id"]=DY778LANativeSecUserID(); params=scoped;
    }
    Class cls=NSClassFromString(@"AWENetworkService"); SEL sel=NSSelectorFromString(@"getWithURLString:params:timeout:completion:");
    if (!LAHas(cls,sel,"@","@@d@")) return NO;
    @try {
        NSString *origin=[path isEqual:@"/webcast/ranklist/hot"] ? @"https://webcast.amemv.com" : DY778LANativeAPIOrigin();
        id request=((id (*)(id,SEL,id,id,double,id))objc_msgSend)(cls,sel,[origin stringByAppendingString:path],params,timeout,reply);
        if (task) *task=request; return YES;
    } @catch (__unused NSException *e) { return NO; }
}
void DY778LANativeCancel(id task) {
    SEL sel=NSSelectorFromString(@"cancel"); if (!LAHas(task,sel,"v","")) return;
    @try { ((void (*)(id,SEL))objc_msgSend)(task,sel); } @catch (__unused NSException *e) {}
}

