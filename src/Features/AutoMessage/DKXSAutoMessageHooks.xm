#import "DKXSAwemeHeaders.h"
#import "DKXSAutoMessage.h"
#import "DKXSIMService.h"
#import "DKXSIMConversationStore.h"
#import "DKXSUtils.h"

%hook AWEIMUserDBManager
- (id)init {
    id result = %orig;
    [DKXSIMService captureService:result role:@"contacts"];
    return result;
}
%end

%hook TIMXOConversationManager
- (id)initWithRootObject:(id)root {
    id result = %orig;
    [DKXSIMService captureService:result role:@"conversations"];
    return result;
}
%end

%hook TIMXOConversation
+ (id)cachedInstanceWithRootObject:(id)root identifier:(id)identifier {
    id result = %orig(root, identifier);
    [DKXSIMConversationStore observeNativeConversation:result root:root identifier:identifier];
    return result;
}
+ (id)instanceWithRootObject:(id)root identifier:(id)identifier {
    id result = %orig(root, identifier);
    [DKXSIMConversationStore observeNativeConversation:result root:root identifier:identifier];
    return result;
}
+ (id)instanceWithRootObject:(id)root pbModel:(id)model {
    id result = %orig(root, model);
    [DKXSIMConversationStore observeNativeConversation:result root:root identifier:nil];
    return result;
}
+ (id)instanceWithRootObject:(id)root modelORM:(id)model {
    id result = %orig(root, model);
    [DKXSIMConversationStore observeNativeConversation:result root:root identifier:nil];
    return result;
}
+ (id)instanceWithRootObject:(id)root identifier:(id)identifier modelProtocol:(id)model coreInfo:(id)core settingsInfo:(id)settings {
    id result = %orig(root, identifier, model, core, settings);
    [DKXSIMConversationStore observeNativeConversation:result root:root identifier:identifier];
    return result;
}
- (id)sendMessage:(id)model error:(void *)error {
    [DKXSIMService observeConversationSend:model conversation:self];
    return %orig;
}
- (id)sendMessage:(id)model isSaveDB:(BOOL)saveDB error:(void *)error {
    [DKXSIMService observeConversationSend:model conversation:self];
    return %orig;
}
%end

%hook IESIMMessageSender
- (id)init {
    id result = %orig;
    [DKXSIMService captureService:result role:@"sender"];
    return result;
}
- (id)sendMessage:(id)model {
    [DKXSIMService observeTextModel:model sender:self];
    return %orig;
}
- (void)asyncSendMessage:(id)model completion:(id)completion {
    [DKXSIMService observeTextModel:model sender:self];
    %orig;
}
- (void)message:(id)message inConversation:(id)conversation didReceiveResponse:(id)response error:(id)error {
    %orig;
    [DKXSIMService observeMessage:message conversation:conversation error:error];
}
- (void)message:(id)message inConversation:(id)conversation didReceiveAsyncResponse:(id)response error:(id)error {
    %orig;
    [DKXSIMService observeMessage:message conversation:conversation error:error];
}
%end

%hook TIMXOMessageManager
- (id)initWithRootObject:(id)root {
    id result = %orig;
    [DKXSIMService captureService:result role:@"messages"];
    return result;
}
- (id)messagesInConversation:(id)conversation excludeMessageTypes:(id)types limit:(unsigned long long)limit {
    [DKXSIMService observeHistoryQuery:conversation manager:self];
    id result = %orig;
    [DKXSIMService observeHistoryResults:result manager:self];
    return result;
}
%end

// 39.6.0 原生发送的另一条路径：独立 AutoMessage 插件 hook 的
// sendMessageWithInput:queue:（及单参形态），DYxs 此前只 hook 了 sendMessage:
// 系列，观测不到这条路径上的原生发送。按类是否响应再安装，避免在没有该
// 方法的版本上建 hook。
%group DKXSSendInputConversationHooks
%hook TIMXOConversation
- (id)sendMessageWithInput:(id)input queue:(id)queue {
    [DKXSIMService observeSendInput:input host:self];
    return %orig;
}
- (id)sendMessageWithInput:(id)input {
    [DKXSIMService observeSendInput:input host:self];
    return %orig;
}
%end
%end

%group DKXSSendInputSenderHooks
%hook IESIMMessageSender
- (id)sendMessageWithInput:(id)input queue:(id)queue {
    [DKXSIMService observeSendInput:input host:self];
    return %orig;
}
- (id)sendMessageWithInput:(id)input {
    [DKXSIMService observeSendInput:input host:self];
    return %orig;
}
%end
%end

// 另一条请求式发送路径 sendMessageWithRequest:completion:（独立 AutoMessage
// 插件也引用该选择器），DYxs 此前未 hook。同样按类是否响应再安装。
%group DKXSSendRequestSenderHooks
%hook IESIMMessageSender
- (void)sendMessageWithRequest:(id)request completion:(id)completion {
    [DKXSIMService observeSendRequest:request host:self];
    %orig;
}
%end
%end

%group DKXSSendRequestConversationHooks
%hook TIMXOConversation
- (void)sendMessageWithRequest:(id)request completion:(id)completion {
    [DKXSIMService observeSendRequest:request host:self];
    %orig;
}
%end
%end

%group DKXSSendRequestManagerHooks
%hook TIMXOConversationManager
- (void)sendMessageWithRequest:(id)request completion:(id)completion {
    [DKXSIMService observeSendRequest:request host:self];
    %orig;
}
%end
%end

// 自动消息仅由前台通知调度，不在切页和返回设置时重复执行。

%ctor {
    // 文件里既有未分组 hook 又有 %group：一旦用了 %group，未分组 hook
    // 不再自动安装，必须显式初始化 _ungrouped（否则编译报
    // non-initialized hook group: _ungrouped）。
    %init(_ungrouped);
    Class conversationClass = NSClassFromString(@"TIMXOConversation");
    BOOL conversationResponds = conversationClass && ([conversationClass instancesRespondToSelector:@selector(sendMessageWithInput:queue:)] ||
                              [conversationClass instancesRespondToSelector:@selector(sendMessageWithInput:)]);
    if (conversationResponds) {
        %init(DKXSSendInputConversationHooks);
    }
    Class senderClass = NSClassFromString(@"IESIMMessageSender");
    BOOL senderResponds = senderClass && ([senderClass instancesRespondToSelector:@selector(sendMessageWithInput:queue:)] ||
                        [senderClass instancesRespondToSelector:@selector(sendMessageWithInput:)]);
    if (senderResponds) {
        %init(DKXSSendInputSenderHooks);
    }
    [DKXSIMService recordSendInputHookStateConversation:conversationResponds sender:senderResponds];
    BOOL requestConversationResponds = conversationClass && [conversationClass instancesRespondToSelector:@selector(sendMessageWithRequest:completion:)];
    if (requestConversationResponds) {
        %init(DKXSSendRequestConversationHooks);
    }
    BOOL requestSenderResponds = senderClass && [senderClass instancesRespondToSelector:@selector(sendMessageWithRequest:completion:)];
    if (requestSenderResponds) {
        %init(DKXSSendRequestSenderHooks);
    }
    Class managerClass = NSClassFromString(@"TIMXOConversationManager");
    BOOL requestManagerResponds = managerClass && [managerClass instancesRespondToSelector:@selector(sendMessageWithRequest:completion:)];
    if (requestManagerResponds) {
        %init(DKXSSendRequestManagerHooks);
    }
    [DKXSIMService recordSendRequestHookStateConversation:requestConversationResponds sender:requestSenderResponds manager:requestManagerResponds];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [DKXSAutoMessage runDailyMessageCheckIfNeeded];
        });
    }];
}

