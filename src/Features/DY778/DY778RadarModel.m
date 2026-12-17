// 项目许可见 LICENSE，第三方声明见 NOTICE。
// DYxs 裁剪版：仅保留直播批传输层（RadarNetwork/LiveRequest）共用的
// 通用读取/动态调用 helpers 与 DY778RadarError；上游特别关注（Radar）
// 业务模型（Profile/Video/Changes 等）未合并。
#import "DY778RadarModel.h"
#import <objc/runtime.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

id DY778RadarRead(id object, NSString *key) {
    if (!object || object == NSNull.null) return nil;
    if ([object isKindOfClass:NSDictionary.class]) {
        id value = object[key];
        return value == NSNull.null ? nil : value;
    }
    if (![object respondsToSelector:NSSelectorFromString(key)]) return nil;
    @try { return [object valueForKey:key]; } @catch (__unused NSException *exception) { return nil; }
}
id DY778RadarFirst(id object, NSArray<NSString *> *keys) {
    for (NSString *key in keys) { id value = DY778RadarRead(object, key); if (value) return value; }
    return nil;
}
NSString *DY778RadarString(id value) {
    NSString *text = [value isKindOfClass:NSString.class] ? value :
        [value isKindOfClass:NSNumber.class] ? [value stringValue] : @"";
    return text.length > 8192 ? [text substringToIndex:8192] : text;
}
NSNumber *DY778RadarCount(id value) {
    if (![value isKindOfClass:NSString.class] && ![value isKindOfClass:NSNumber.class]) return nil;
    NSString *text = DY778RadarString(value);
    if (!text.length || text.length > 16 || [text rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location != NSNotFound) return nil;
    long long number = text.longLongValue;
    return number >= 0 && number <= 9007199254740991LL ? @(number) : nil;
}
BOOL DY778RadarIdentifier(id value) {
    if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 80) return NO;
    return [value rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location == NSNotFound;
}
BOOL DY778RadarSet(id object, NSString *key, id value) {
    if (!object) return NO;
    @try { [object setValue:value forKey:key]; return YES; } @catch (__unused NSException *exception) { return NO; }
}
BOOL DY778RadarHasMethod(id receiver, NSString *selector, const char *returns, const char *arguments) {
    NSMethodSignature *s = [receiver methodSignatureForSelector:NSSelectorFromString(selector)];
    if (!s || s.numberOfArguments != strlen(arguments) + 2 || !strchr(returns, s.methodReturnType[0])) return NO;
    for (NSUInteger i = 0; arguments[i]; i++) if ([s getArgumentTypeAtIndex:i + 2][0] != arguments[i]) return NO;
    return YES;
}
// 动态调用仅限已支持的 Objective-C ABI 类型。
id DY778RadarCall(id receiver, NSString *selector, NSArray *arguments) {
    SEL sel = NSSelectorFromString(selector);
    if (!receiver || ![receiver respondsToSelector:sel]) return nil;
    NSMethodSignature *s = [receiver methodSignatureForSelector:sel];
    if (!s || s.numberOfArguments != arguments.count + 2) return nil;
    @try {
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:s];
        inv.target = receiver; inv.selector = sel;
        for (NSUInteger i = 0; i < arguments.count; i++) {
            id arg = arguments[i] == NSNull.null ? nil : arguments[i];
            const char *type = [s getArgumentTypeAtIndex:i + 2];
            switch (type[0]) {
                case '@': case '#': { id v = arg; [inv setArgument:&v atIndex:i + 2]; break; }
                case 'B': case 'c': { BOOL v = [arg boolValue]; [inv setArgument:&v atIndex:i + 2]; break; }
                case 'i': { int v = [arg intValue]; [inv setArgument:&v atIndex:i + 2]; break; }
                case 'I': { unsigned int v = [arg unsignedIntValue]; [inv setArgument:&v atIndex:i + 2]; break; }
                case 'q': { long long v = [arg longLongValue]; [inv setArgument:&v atIndex:i + 2]; break; }
                case 'Q': { unsigned long long v = [arg unsignedLongLongValue]; [inv setArgument:&v atIndex:i + 2]; break; }
                case 'd': { double v = [arg doubleValue]; [inv setArgument:&v atIndex:i + 2]; break; }
                default: return nil;
            }
        }
        [inv retainArguments];
        [inv invoke];
        switch (s.methodReturnType[0]) {
            case '@': case '#': { __unsafe_unretained id v = nil; [inv getReturnValue:&v]; return v; }
            case 'B': case 'c': { BOOL v = NO; [inv getReturnValue:&v]; return @(v); }
            case 'i': { int v = 0; [inv getReturnValue:&v]; return @(v); }
            case 'I': { unsigned int v = 0; [inv getReturnValue:&v]; return @(v); }
            case 'q': { long long v = 0; [inv getReturnValue:&v]; return @(v); }
            case 'Q': { unsigned long long v = 0; [inv getReturnValue:&v]; return @(v); }
            default: return nil;
        }
    } @catch (__unused NSException *exception) { return nil; }
}
NSError *DY778RadarError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"DY778Radar" code:code userInfo:@{NSLocalizedDescriptionKey: message}];
}
