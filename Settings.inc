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
        BOOL installed=bridgeDevice()!=0;
        line(installed ? L(@"1　仮想カメラ · 有効",@"1   Virtual camera · Available") : L(@"1　仮想カメラを有効にする",@"1   Enable the virtual camera"),YES);
        if (!installed) {
            if (![NSBundle.mainBundle.bundlePath hasPrefix:@"/Applications/"])
                line(L(@"まずAudioIOを終了し、「アプリケーション」に移動してから開き直してください。",@"First quit AudioIO, move it to Applications and reopen it."),NO);
            else if (!self.approvalPending) {
                NSButton *enable=[NSButton buttonWithTitle:L(@"有効化を申請…",@"Request activation…") target:self action:@selector(extensionAction:)];
                [stack addArrangedSubview:enable];
            }
            if (self.videoMessage.length) line(self.videoMessage,NO);
        }
        if (@available(macOS 15,*)) {
            line(L(@"「ログイン項目」を下にスクロールし、機能拡張で AudioIO の ⓘ を開いてカメラ機能拡張をオンにします。見つからない場合は「カメラ機能拡張」で検索してください。",@"Scroll down to Extensions in Login Items. Click ⓘ for AudioIO and enable its camera extension. If missing, search for Camera Extensions."),NO);
            link(L(@"ログイン項目と機能拡張を開く ↗",@"Open Login Items & Extensions ↗"),@"com.apple.LoginItems-Settings.extension");
        } else {
            line(L(@"「プライバシーとセキュリティ」の下部でANYTOOLS, K.K.の拡張機能を許可します。",@"Under Privacy & Security, scroll down to allow the extension from ANYTOOLS, K.K."),NO);
            link(L(@"プライバシーとセキュリティを開く ↗",@"Open Privacy & Security ↗"),@"com.apple.settings.PrivacySecurity.extension");
        }
        AVAuthorizationStatus status=[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
        line(status==AVAuthorizationStatusAuthorized ? L(@"2　カメラへのアクセス · 許可済み",@"2   Camera access · Allowed") : L(@"2　カメラへのアクセスを許可する",@"2   Allow camera access"),YES);
        if (status==AVAuthorizationStatusNotDetermined)
            line(L(@"一覧にAudioIOがない場合は、メニューでカメラを選び「映像を開始」を押すと初回の許可画面が出ます。",@"If AudioIO is missing, select a camera in the menu and click Start Video to request access."),NO);
        else if (status==AVAuthorizationStatusRestricted)
            line(L(@"カメラの使用が制限されています。スクリーンタイムや管理者の設定を確認してください。",@"Camera access is restricted. Check Screen Time or contact your administrator."),NO);
        line(L(@"プライバシーとセキュリティ → カメラ → AudioIO をオンにします。",@"Privacy & Security → Camera → turn on AudioIO."),NO);
        link(L(@"カメラのアクセス設定を開く ↗",@"Open Camera Privacy Settings ↗"),@"com.apple.preference.security?Privacy_Camera");
        line(L(@"3　会議アプリで「AudioIO Camera」を選ぶ",@"3   Select AudioIO Camera in your meeting app"),YES);
        line(L(@"会議が終わったら、メニューバーで「映像を停止」を押してください。",@"After your call, click Stop Video in the menu bar to stop capture."),NO);
        [stack setCustomSpacing:20 afterView:stack.arrangedSubviews.lastObject];
    }
    line(L(@"サウンド",@"Sound"),YES);
    line(L(@"「出力」と「入力」で既定の機器を確認できます。音声の切り替えにマイクのアクセス許可は不要です。",@"Check default devices under Output and Input. Switching audio does not require microphone access."),NO);
    link(L(@"サウンド設定を開く ↗",@"Open Sound Settings ↗"),@"com.apple.preference.sound");
    NSSize size=stack.fittingSize;
    self.settings.contentView=stack;
    [self.settings setContentSize:size];
}
- (void)windowDidBecomeKey:(NSNotification *)notification {
    if (notification.object==self.settings) [self updateSettings];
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
}
