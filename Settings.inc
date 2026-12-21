- (void)askForCamera:(id)sender {
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted){
        dispatch_async(dispatch_get_main_queue(),^{ [self updateSettings]; });
    }];
}
- (void)request:(OSSystemExtensionRequest *)request foundProperties:(NSArray<OSSystemExtensionProperties *> *)properties {
    if (request!=self.probe) return;
    self.probe=nil;
    if (@available(macOS 13,*)) {
        BOOL enabled=NO, present=NO;
        for (OSSystemExtensionProperties *item in properties) {
            if (item.isUninstalling) continue;
            present=YES;
            enabled |= item.isEnabled;
        }
        if ([self.extensionEnabled isEqual:@(enabled)] && self.extensionPresent==present) return;
        self.extensionEnabled=@(enabled);
        self.extensionPresent=present;
        if (self.settings.visible) [self updateSettings];
    }
}
- (void)checkSetup {
#ifndef AUDIOIO_TEST
    if (@available(macOS 13,*)) {
        if (!self.probe) {
            self.probe=[OSSystemExtensionRequest propertiesRequestForExtension:CameraExtensionID queue:dispatch_get_main_queue()];
            self.probe.delegate=self;
            [OSSystemExtensionManager.sharedManager submitRequest:self.probe];
        }
        if (self.lastAccess!=[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo] || self.lastBridge!=(bridgeDevice()!=0))
            [self updateSettings];
    }
#endif
}
- (void)windowWillClose:(NSNotification *)note {
    if (note.object!=self.settings) return;
    [self.settingsTimer invalidate];
    self.settingsTimer=nil;
}
- (void)openPane:(NSButton *)button {
    NSString *pane=button.identifier;
    NSURL *url=[NSURL URLWithString:[@"x-apple.systempreferences:" stringByAppendingString:pane]];
    if (![NSWorkspace.sharedWorkspace openURL:url]) {
        NSAlert *alert=[NSAlert new];
        alert.messageText=L(@"システム設定を開けませんでした",@"Could not open System Settings");
        alert.informativeText=L(@"アップルメニューからシステム設定を開き、表示された手順に沿ってください。",@"Open System Settings from the Apple menu and follow the steps in AudioIO.");
        [alert beginSheetModalForWindow:self.settings completionHandler:nil];
    }
}
- (void)updateSettings {
    if (!self.settings) return;
    NSStackView *stack=[NSStackView stackViewWithViews:@[]];
    stack.orientation=NSUserInterfaceLayoutOrientationVertical;
    stack.alignment=NSLayoutAttributeLeading;
    stack.spacing=9;
    stack.edgeInsets=NSEdgeInsetsMake(20,24,22,24);
    void (^line)(NSString *,BOOL)=^(NSString *text, BOOL heading){
        NSTextField *label=[NSTextField wrappingLabelWithString:text];
        label.font=heading ? [NSFont boldSystemFontOfSize:15] : [NSFont systemFontOfSize:13];
        label.textColor=heading ? NSColor.labelColor : NSColor.secondaryLabelColor;
        label.preferredMaxLayoutWidth=430;
        [label.widthAnchor constraintEqualToConstant:430].active=YES;
        [stack addArrangedSubview:label];
    };
    void (^link)(NSString *,NSString *)=^(NSString *title,NSString *pane){
        NSButton *b=[NSButton buttonWithTitle:title target:self action:@selector(openPane:)];
        b.identifier=pane;
        [stack addArrangedSubview:b];
        [stack setCustomSpacing:20 afterView:b];
    };
    if (@available(macOS 13,*)) {
        self.lastBridge=bridgeDevice()!=0;
        BOOL enabled=self.extensionEnabled ? self.extensionEnabled.boolValue : self.lastBridge;
        if (enabled) {
            line(L(@"1　メディア機能拡張　✓ 完了",@"1   Media Extension   ✓ Complete"),YES);
            if (!self.lastBridge)
                line(L(@"拡張はオンです。仮想カメラはまだ認識されていません。",@"Enabled. The virtual camera is not yet available."),NO);
        } else {
            line(L(@"1　メディア機能拡張をオンにする",@"1   Turn on Media Extension"),YES);
            if (!self.extensionPresent && !self.approvalPending) {
                if (![NSBundle.mainBundle.bundlePath hasPrefix:@"/Applications/"])
                    line(L(@"AudioIOを「アプリケーション」に移動して開き直してください。",@"Move AudioIO to Applications and reopen it."),NO);
                else {
                    NSButton *enable=[NSButton buttonWithTitle:L(@"有効化を申請…",@"Request activation…") target:self action:@selector(extensionAction:)];
                    [stack addArrangedSubview:enable];
                }
            }
            if (self.videoMessage.length) line(self.videoMessage,NO);
            if (@available(macOS 15,*)) {
                line(L(@"「一般」→「ログイン項目」を下にスクロールし、「機能拡張」の「アプリ別」を選びます。",@"Go to General → Login Items. Scroll to Extensions and select By App."),NO);
                line(L(@"AudioIO の右の ⓘ を開き、「メディア機能拡張」をオンにして「完了」を押します。",@"Click ⓘ next to AudioIO, turn on Media Extension, then click Done."),NO);
                link(L(@"ログイン項目を開く ↗",@"Open Login Items ↗"),@"com.apple.LoginItems-Settings.extension");
            } else {
                line(L(@"「プライバシーとセキュリティ」でANYTOOLS, K.K.の拡張機能を許可します。",@"Allow the extension from ANYTOOLS, K.K. in Privacy & Security."),NO);
                link(L(@"プライバシーとセキュリティを開く ↗",@"Open Privacy & Security ↗"),@"com.apple.settings.PrivacySecurity.extension");
            }
        }
        self.lastAccess=[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
        if (self.lastAccess==AVAuthorizationStatusAuthorized) {
            line(L(@"2　カメラへのアクセス　✓ 完了",@"2   Camera access   ✓ Complete"),YES);
        } else {
            line(L(@"2　カメラへのアクセスを許可する",@"2   Allow camera access"),YES);
            if (self.lastAccess==AVAuthorizationStatusNotDetermined) {
                line(L(@"下のボタンを押し、確認画面で「許可」を選びます。撮影は始まりません。",@"Click below and choose Allow. This does not start video."),NO);
                [stack addArrangedSubview:[NSButton buttonWithTitle:L(@"カメラの許可を申請…",@"Request Camera Access…") target:self action:@selector(askForCamera:)]];
            } else {
                if (self.lastAccess==AVAuthorizationStatusRestricted)
                    line(L(@"スクリーンタイムや管理者の設定を確認してください。",@"Check Screen Time or contact your administrator."),NO);
                line(L(@"「プライバシーとセキュリティ」→「カメラ」で AudioIO をオンにします。",@"Turn on AudioIO under Privacy & Security → Camera."),NO);
                link(L(@"カメラを開く ↗",@"Open Camera ↗"),@"com.apple.preference.security?Privacy_Camera");
            }
        }
        [stack setCustomSpacing:20 afterView:stack.arrangedSubviews.lastObject];
        line(L(@"3　会議アプリで「AudioIO Camera」を選ぶ",@"3   Select AudioIO Camera in your meeting app"),YES);
        line(L(@"会議が終わったら、メニューバーで「映像を停止」を押してください。",@"After your call, click Stop Video in the menu bar to stop capture."),NO);
        [stack setCustomSpacing:20 afterView:stack.arrangedSubviews.lastObject];
    }
    line(L(@"サウンド",@"Sound"),YES);
    NSButton *follow=[NSButton checkboxWithTitle:L(@"サウンドエフェクトの再生装置を出力装置と同じにする",@"Play sound effects through the selected output") target:self action:@selector(toggleEffects:)];
    follow.state=followsOutput() ? NSControlStateValueOn : NSControlStateValueOff;
    [stack addArrangedSubview:follow];
    line([self effectsDetail],NO);
    self.effectsLabel=(NSTextField *)stack.arrangedSubviews.lastObject;
    self.effectsLabel.maximumNumberOfLines=2;
    [self.effectsLabel.heightAnchor constraintEqualToConstant:36].active=YES;
    if (self.effectsStatus) self.effectsLabel.textColor=NSColor.systemOrangeColor;
    link(L(@"サウンド設定を開く ↗",@"Open Sound Settings ↗"),@"com.apple.preference.sound");
    NSSize size=stack.fittingSize;
    self.settings.contentView=stack;
    [self.settings setContentSize:size];
}
- (void)windowDidBecomeKey:(NSNotification *)notification {
    if (notification.object==self.settings) [self checkSetup];
}
- (void)showSettings:(id)sender {
    if (!self.settings) {
        self.settings=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,478,540) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        self.settings.releasedWhenClosed=NO;
        self.settings.title=L(@"AudioIO の設定",@"AudioIO Settings");
        self.settings.delegate=self;
    }
    [self updateSettings];
    if (!self.settings.visible) [self.settings center];
    [NSApp activateIgnoringOtherApps:YES];
    [self.settings makeKeyAndOrderFront:nil];
    [self checkSetup];
    if (!self.settingsTimer)
        self.settingsTimer=[NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *timer){ [self checkSetup]; }];
}
