// All selection and permission decisions happen on the main thread.
- (void)refreshCameras {
    self.videoDevices=videoDevices();
    if (self.sending && ![self.choice activeIn:self.videoDevices]) {
        [self stopCamera:nil];
        self.videoMessage=L(@"接続が切れたため停止しました。再接続後に開始してください。",@"Disconnected. Start again after reconnecting.");
    }
    [self refreshTitle];
}
- (void)stopCamera:(id)sender {
    self.sending=NO;
    self.videoMessage=nil;
    [self.feed stop];
    self.feed=nil;
    [self refreshTitle];
}
- (void)startCamera {
    [self.feed stop];
    CameraFeed *feed=[CameraFeed new];
    self.feed=feed;
    self.sending=YES;
    self.videoMessage=nil;
    __weak AudioIO *weakSelf=self;
    __weak CameraFeed *weakFeed=feed;
    feed.failure=^(NSString *reason){
        AudioIO *app=weakSelf;
        if (!weakFeed || app.feed!=weakFeed) return;
        [app stopCamera:nil];
        app.videoMessage=reason;
    };
    [feed start:self.choice.uid];
    [self refreshTitle];
}
- (void)beginCamera:(id)sender {
    [self refreshCameras];
    NSString *uid=[self.choice activeIn:self.videoDevices];
    if (!uid || !bridgeDevice() || self.sending) return;
    NSAlert *alert=[NSAlert new];
    alert.messageText=L(@"AudioIO Cameraを開始しますか？",@"Start AudioIO Camera?");
    alert.informativeText=[NSString stringWithFormat:L(@"「%@」の映像を仮想カメラへ送ります。会議アプリでAudioIO Cameraを選択してください。会議終了後も動作します。メニューから停止してください。映像の保存・通信は行いません。",@"Send video from %@ to the virtual camera. Select AudioIO Camera in your meeting app. Capture continues after calls until stopped in the menu. No recording or network transfer."),self.videoDevices[uid]];
    [alert addButtonWithTitle:L(@"開始",@"Start")];
    [alert addButtonWithTitle:L(@"キャンセル",@"Cancel")];
    if ([alert runModal]!=NSAlertFirstButtonReturn) return;
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted){
        dispatch_async(dispatch_get_main_queue(),^{
            if (!granted) { self.videoMessage=L(@"システム設定でカメラへのアクセスを許可してください",@"Allow camera access in System Settings"); [self showSettings:nil]; }
            else if ([uid isEqual:[self.choice activeIn:videoDevices()]]) [self startCamera];
        });
    }];
}
- (void)pickCamera:(NSMenuItem *)sender {
    if (![self.choice choose:sender.representedObject available:videoDevices()]) {
        self.videoMessage=L(@"固定を解除し接続を確認してください",@"Unpin and check the connection");
        return;
    }
    self.videoMessage=nil;
    if (self.sending) [self startCamera];
    [self refreshCameras];
    [self updateSettings];
}
- (void)pinCamera:(NSMenuItem *)sender {
    if (![self.choice togglePin:sender.representedObject available:videoDevices()])
        self.videoMessage=L(@"選択を確認してください",@"Check your selection");
    [self refreshCameras];
    [self updateSettings];
}
- (void)extensionAction:(NSMenuItem *)sender {
    if (@available(macOS 13,*)) {
        [self stopCamera:nil];
        OSSystemExtensionRequest *r=sender.tag ?
          [OSSystemExtensionRequest deactivationRequestForExtension:CameraExtensionID queue:dispatch_get_main_queue()] :
          [OSSystemExtensionRequest activationRequestForExtension:CameraExtensionID queue:dispatch_get_main_queue()];
        self.change=r;
        r.delegate=self;
        self.videoMessage=L(@"拡張の処理中…",@"Processing extension request…");
        [OSSystemExtensionManager.sharedManager submitRequest:r];
    }
}
- (void)requestNeedsUserApproval:(OSSystemExtensionRequest *)request {
    self.approvalPending=YES;
    self.videoMessage=L(@"システム設定でAudioIO Cameraを許可してください",@"Approve AudioIO Camera in System Settings");
    [self showSettings:nil];
}
- (OSSystemExtensionReplacementAction)request:(OSSystemExtensionRequest *)r actionForReplacingExtension:(OSSystemExtensionProperties *)old withExtension:(OSSystemExtensionProperties *)new {
    return [new.bundleVersion compare:old.bundleVersion options:NSNumericSearch]==NSOrderedAscending ? OSSystemExtensionReplacementActionCancel : OSSystemExtensionReplacementActionReplace;
}
- (void)request:(OSSystemExtensionRequest *)r didFinishWithResult:(OSSystemExtensionRequestResult)result {
    if (r!=self.change) {
        if (self.probe==r) self.probe=nil;
        return;
    }
    self.change=nil;
    self.approvalPending=NO;
    self.videoMessage=result==OSSystemExtensionRequestCompleted ? nil : L(@"Macを再起動してください",@"Restart your Mac");
    [self refreshCameras];
    [self updateSettings];
}
- (void)request:(OSSystemExtensionRequest *)r didFailWithError:(NSError *)error {
    if (r!=self.change) {
        if (self.probe==r) self.probe=nil;
        return;
    }
    self.change=nil;
    self.approvalPending=NO;
    self.videoMessage=[NSString stringWithFormat:L(@"拡張エラー %ld。アプリケーションから起動してください",@"Extension error %ld. Launch from Applications"),(long)error.code];
    [self showSettings:nil];
    NSAlert *alert=[NSAlert alertWithError:error];
    [alert runModal];
}
- (void)appendCameras:(NSMenu *)menu {
    [self addText:@"📷 AudioIO Camera" to:menu];
    if (@available(macOS 13,*)) {
        BOOL installed=bridgeDevice()!=0;
        NSDictionary *devices=self.videoDevices;
        NSCountedSet *names=[[NSCountedSet alloc] initWithArray:devices.allValues];
        int i=0;
        for (NSString *uid in [devices.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            NSString *name=devices[uid];
            i++;
            if ([names countForObject:name]>1) name=[NSString stringWithFormat:@"%@ (%d)",name,i];
            NSMenuItem *row=[menu addItemWithTitle:name action:@selector(pickCamera:) keyEquivalent:@""];
            row.representedObject=uid;
            row.target=self;
            row.state=[uid isEqual:self.choice.uid] ? NSControlStateValueOn : NSControlStateValueOff;
            row.enabled=!self.choice.pinned;
        }
        BOOL active=[self.choice activeIn:devices]!=nil;
        if (!devices.count) [self addText:L(@"カメラがありません",@"No cameras available") to:menu];
        if (self.choice.uid && !active)
            [self addText:[NSString stringWithFormat:L(@"未接続：%@",@"Disconnected: %@"),self.choice.name] to:menu];
        NSString *text=self.choice.pinned ? L(@"カメラの固定を解除",@"Unpin camera") : L(@"選択したカメラを固定",@"Pin selected camera");
        NSMenuItem *pin=[menu addItemWithTitle:text action:@selector(pinCamera:) keyEquivalent:@""];
        pin.target=self; pin.representedObject=self.choice.uid; pin.enabled=active || self.choice.pinned;
        if (self.sending || installed) {
            NSMenuItem *toggle=[menu addItemWithTitle:self.sending ? L(@"🔴 映像を停止",@"🔴 Stop video") : L(@"映像を開始…",@"Start video…") action:self.sending ? @selector(stopCamera:) : @selector(beginCamera:) keyEquivalent:@""];
            toggle.target=self; toggle.enabled=self.sending || active;
        }
        if (!self.sending) {
            installed=installed || self.extensionEnabled.boolValue;
            NSMenuItem *setup=[menu addItemWithTitle:installed ? L(@"仮想カメラを削除…",@"Remove virtual camera…") : L(@"仮想カメラを有効にする…",@"Enable virtual camera…") action:@selector(extensionAction:) keyEquivalent:@""];
            setup.target=self; setup.tag=installed;
        }
        if (self.videoMessage) [self addText:self.videoMessage to:menu];
    } else [self addText:L(@"カメラはmacOS 13以降に対応",@"Camera requires macOS 13 or later") to:menu];
}
