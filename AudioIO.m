#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
#include <stdlib.h>

static BOOL japanese(void) {
    return [NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"];
}
#define L(ja,en) (japanese() ? (ja) : (en))

// Each direction has its own retry budget. Stop if another app keeps overriding us.
typedef struct { double start; unsigned attempts; } RestoreBudget;
static BOOL allowRestore(RestoreBudget *b, double now) {
    if (!b->attempts || now - b->start >= 10) *b = (RestoreBudget){now,0};
    if (b->attempts >= 3) return NO;
    b->attempts++;
    return YES;
}
static BOOL compact(void) { return [NSUserDefaults.standardUserDefaults boolForKey:@"Compact"]; }
static NSString *trimName(NSString *name) {
    if (name.length <= 18) return name;
    NSRange r = [name rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,15)];
    return [[name substringWithRange:r] stringByAppendingString:@"…"];
}
static AudioObjectPropertyAddress addr(AudioObjectPropertySelector selector, AudioObjectPropertyScope scope) {
    return (AudioObjectPropertyAddress){ selector, scope, kAudioObjectPropertyElementMain };
}
static AudioObjectPropertyAddress defaultAddress(BOOL input) {
    return addr(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
                kAudioObjectPropertyScopeGlobal);
}
static NSString *const followKey = @"FollowSoundEffects";
static BOOL followsOutput(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:followKey];
}
static AudioObjectPropertyAddress effectsAddress(void) {
    return addr(kAudioHardwarePropertyDefaultSystemOutputDevice,kAudioObjectPropertyScopeGlobal);
}
#ifdef AUDIOIO_TEST
#include "tests/Devices.h"
#else
static OSStatus readEffects(AudioDeviceID *idOut) {
    AudioObjectPropertyAddress p=effectsAddress();
    UInt32 size=sizeof(*idOut);
    return AudioObjectGetPropertyData(kAudioObjectSystemObject,&p,0,NULL,&size,idOut);
}
static BOOL acceptsEffects(AudioDeviceID device) {
    AudioObjectPropertyAddress p=addr(kAudioDevicePropertyDeviceCanBeDefaultSystemDevice,kAudioDevicePropertyScopeOutput);
    UInt32 allowed=0, size=sizeof(allowed);
    return AudioObjectGetPropertyData(device,&p,0,NULL,&size,&allowed)==noErr && allowed;
}
static OSStatus currentDevice(BOOL input, AudioDeviceID *device) {
    AudioObjectPropertyAddress property = defaultAddress(input);
    UInt32 size = sizeof(*device);
    return AudioObjectGetPropertyData(kAudioObjectSystemObject, &property, 0, NULL, &size, device);
}
static BOOL supports(AudioDeviceID device, BOOL input) {
    AudioObjectPropertyScope scope = input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput;
    AudioObjectPropertyAddress streams = addr(kAudioDevicePropertyStreams, scope);
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(device, &streams, 0, NULL, &size) != noErr || size == 0) return NO;
    AudioObjectPropertyAddress canDefault = addr(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope);
    UInt32 eligible = 0;
    size = sizeof(eligible);
    OSStatus status = AudioObjectGetPropertyData(device, &canDefault, 0, NULL, &size, &eligible);
    return status != noErr || eligible != 0;
}
static NSArray<NSNumber *> *availableDevices(void) {
    AudioObjectPropertyAddress property = addr(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal);
    for (int attempt = 0; attempt < 2; attempt++) {
        UInt32 size = 0;
        if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &property, 0, NULL, &size) != noErr) continue;
        if (size == 0) return @[];
        AudioDeviceID *ids = malloc(size);
        if (!ids) return nil;
        OSStatus status = AudioObjectGetPropertyData(kAudioObjectSystemObject, &property, 0, NULL, &size, ids);
        NSMutableArray<NSNumber *> *result = [NSMutableArray array];
        if (status == noErr) {
            for (size_t i = 0; i < size / sizeof(*ids); i++) [result addObject:@(ids[i])];
        }
        free(ids);
        if (status == noErr) return result;
    }
    return nil;
}
static NSString *deviceName(AudioDeviceID device) {
    AudioObjectPropertyAddress property = addr(kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal);
    CFStringRef value = NULL;
    UInt32 size = sizeof(value);
    if (AudioObjectGetPropertyData(device, &property, 0, NULL, &size, &value) == noErr && value) {
        return CFBridgingRelease(value);
    }
    return [NSString stringWithFormat:L(@"オーディオ機器 %u", @"Audio device %u"), (unsigned int)device];
}

static NSString *deviceUID(AudioDeviceID device) {
    if (!device) return nil;
    AudioObjectPropertyAddress p = addr(kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal);
    CFStringRef uid = NULL;
    UInt32 size = sizeof(uid);
    if (AudioObjectGetPropertyData(device, &p, 0, NULL, &size, &uid)) return nil;
    return CFBridgingRelease(uid);
}
#endif

#import "CameraFeed.h"
@interface AudioIO : NSObject <NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, OSSystemExtensionRequestDelegate> {
    RestoreBudget budget[2], effectsBudget;
    AudioDeviceID effectsTarget;
    BOOL listenerFailed;
    BOOL launched;
    unsigned selectionGeneration[2];
}

@property (strong) NSWindow *settings;
@property BOOL approvalPending;
@property (strong) OSSystemExtensionRequest *probe;
@property (strong) OSSystemExtensionRequest *change;
@property (strong) NSTimer *settingsTimer;
@property (strong) NSNumber *extensionEnabled;
@property BOOL extensionPresent;
@property NSInteger lastAccess;
@property BOOL lastBridge;
@property (strong) CameraChoice *choice;
@property (strong) CameraFeed *feed;
@property (copy) NSString *videoMessage;
@property (copy) NSDictionary *videoDevices;
@property BOOL sending;
@property (copy) NSString *effectsStatus;
@property (weak) NSTextField *effectsLabel;
@property (copy) NSString *inputStatus;
@property (copy) NSString *outputStatus;
@property (strong) NSStatusItem *statusItem;
@end
static NSString *routeName(BOOL input) {
    AudioDeviceID device = 0;
    if (currentDevice(input, &device)) return L(@"取得不可", @"Unavailable");
    return device ? deviceName(device) : L(@"未設定", @"None");
}
static NSString *pinKey(BOOL input) {
    return input ? @"PinnedInput" : @"PinnedOutput";
}
static NSDictionary *pin(BOOL input) {
    return [NSUserDefaults.standardUserDefaults dictionaryForKey:pinKey(input)];
}
@implementation AudioIO
- (void)togglePin:(NSMenuItem *)sender {
    BOOL input = sender.tag == 1;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    budget[input] = (RestoreBudget){0};
    if (pin(input)) {
        [prefs removeObjectForKey:pinKey(input)];
    } else {
        AudioDeviceID device = 0;
        NSString *uid = currentDevice(input, &device) ? nil : deviceUID(device);
        if (!uid.length || ![uid isEqual:[sender representedObject]]) {
            NSAlert *alert = [NSAlert new];
            alert.messageText = L(@"機器が変わったか、識別できません。メニューを開き直してください。", @"Device changed or cannot be identified. Reopen the menu.");
            [alert runModal];
            return;
        }
        [prefs setObject:@{@"uid":uid, @"name":deviceName(device)} forKey:pinKey(input)];
    }
    [self reconcile];
}
- (NSString *)restorePin:(BOOL)input {
    NSDictionary *saved = pin(input);
    NSString *status = nil;
    if (saved) {
        AudioDeviceID active = 0;
        NSArray *devices = availableDevices();
        if (!devices || currentDevice(input, &active)) {
            status = L(@"機器情報の取得に失敗", @"Could not read devices");
        } else if (![saved[@"uid"] isEqual:deviceUID(active)]) {
            status = L(@"再接続待ち", @"Waiting for reconnection");
            for (NSNumber *n in devices) {
                AudioDeviceID target = n.unsignedIntValue;
                if (![saved[@"uid"] isEqual:deviceUID(target)] || !supports(target, input)) continue;
                if (!allowRestore(&budget[input], NSProcessInfo.processInfo.systemUptime))
                    return L(@"切替の競合を検出。固定を解除して再設定してください", @"Repeated changes. Unpin and pin again to retry.");
                AudioObjectPropertyAddress p = defaultAddress(input);
                OSStatus err = AudioObjectSetPropertyData(kAudioObjectSystemObject, &p, 0, NULL, sizeof(target), &target);
                status = err ? [NSString stringWithFormat:L(@"復帰失敗（%d）", @"Restore failed (%d)"), (int)err] : nil;
                if (!err && (currentDevice(input, &active) || ![saved[@"uid"] isEqual:deviceUID(active)])) {
                    status = L(@"復帰を確認中", @"Checking pinned device…");
                    [self performSelector:@selector(reconcile) withObject:nil afterDelay:1];
                }
                break;
            }
        }
    }
    return status;
}
- (NSString *)syncEffects {
    if (!followsOutput()) return nil;
    AudioDeviceID target=0, actual=0;
    if (currentDevice(NO,&target) || !target)
        return L(@"出力装置が見つかりません",@"No output device available");
    if (readEffects(&actual))
        return L(@"サウンドエフェクトの再生装置を取得できません",@"Cannot read the sound effects device");
    if (target==actual) return nil;
    if (!acceptsEffects(target))
        return L(@"この出力装置ではサウンドエフェクトを再生できません",@"This output cannot play system sound effects");
    if (target!=effectsTarget) {
        effectsTarget=target;
        effectsBudget=(RestoreBudget){0};
    }
    if (!allowRestore(&effectsBudget,NSProcessInfo.processInfo.systemUptime))
        return L(@"再生装置の変更が競合しています。オフにしてから再度オンにしてください。",@"Conflicting sound effects settings. Turn sync off and on to retry.");
    AudioObjectPropertyAddress p=effectsAddress();
    OSStatus err=AudioObjectSetPropertyData(kAudioObjectSystemObject,&p,0,NULL,sizeof(target),&target);
    if (err) return [NSString stringWithFormat:L(@"効果音の切替に失敗しました（%d）",@"Sound effects switch failed (%d)"),(int)err];
    if (readEffects(&actual) || actual!=target) {
        [self performSelector:@selector(reconcile) withObject:nil afterDelay:1];
        return L(@"効果音の再生装置を確認中…",@"Checking sound effects device…");
    }
    return nil;
}
- (NSString *)effectsDetail {
    if (!followsOutput()) return L(@"オンにすると、出力を変更したときに通知音や警告音も同じ装置で再生します。",@"When enabled, alerts and notifications follow your audio output.");
    return self.effectsStatus ?: [NSString stringWithFormat:L(@"効果音の再生装置　%@",@"Sound effects play through %@"),routeName(NO)];
}
- (void)refreshEffects {
    self.effectsStatus=[self syncEffects];
    if (self.effectsLabel) {
        self.effectsLabel.stringValue=[self effectsDetail];
        self.effectsLabel.textColor=self.effectsStatus ? NSColor.systemOrangeColor : NSColor.secondaryLabelColor;
    }
}
- (void)toggleEffects:(NSButton *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.state==NSControlStateValueOn forKey:followKey];
    effectsBudget=(RestoreBudget){0};
    [self refreshEffects];
}
- (void)reconcile {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reconcile) object:nil];
    self.outputStatus = [self restorePin:NO];
    self.inputStatus = [self restorePin:YES];
    [self refreshEffects];
    [self refreshTitle];
}
- (void)routeChanged {
    [self refreshTitle];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reconcile) object:nil];
    [self performSelector:@selector(reconcile) withObject:nil afterDelay:0.4];
}
- (BOOL)matchesPin:(BOOL)input {
    AudioDeviceID device = 0;
    return !currentDevice(input, &device) && [pin(input)[@"uid"] isEqual:deviceUID(device)];
}
- (void)refreshTitle {
    NSString *outName = routeName(NO), *inName = routeName(YES);
    NSStatusBarButton *button = self.statusItem.button;
    BOOL outOK = [self matchesPin:NO], inOK = [self matchesPin:YES];
    NSString *locked = L(@"固定中", @"pinned"), *waiting = L(@"固定先と異なります", @"pinned device not active");
    NSString *full = [NSString stringWithFormat:L(@"出力：%@ %@、入力：%@ %@", @"Output: %@ %@, Input: %@ %@"),
        outName, pin(NO) ? (outOK ? locked : waiting) : @"",
        inName, pin(YES) ? (inOK ? locked : waiting) : @""];
    NSString *o = pin(NO) ? (outOK ? @"🔒" : @"⚠️") : @"";
    NSString *i = pin(YES) ? (inOK ? @"🔒" : @"⚠️") : @"";
    NSString *title;
    if (compact()) title = [NSString stringWithFormat:@"🔊%@ 🎤%@", o, i];
    else if ([outName isEqualToString:inName])
        title = [NSString stringWithFormat:@"🔊%@ 🎤%@ %@", o, i, trimName(inName)];
    else title = [NSString stringWithFormat:@"🔊 %@%@  🎤 %@%@", trimName(outName),o,trimName(inName),i];
    if (self.choice.uid) {
        NSString *name=self.videoDevices[self.choice.uid];
        NSString *mark=name ? (self.choice.pinned ? @"🔒" : @"") : @"⚠️";
        NSString *state=self.sending ? @"🔴" : @"";
        NSString *label=name ?: self.choice.name;
        title=[title stringByAppendingFormat:@"  📷%@%@%@",state,compact()?@"":trimName(label),mark];
        full=[full stringByAppendingFormat:L(@"、カメラ %@ %@ %@",@", Camera %@ %@ %@"),label,
            name ? (self.choice.pinned ? locked : @"") : L(@"未接続",@"Disconnected"),
            self.sending ? L(@"送信中",@"Sending") : L(@"停止中",@"Off")];
    }
    if (![button.title isEqualToString:title]) button.title = title;
    button.toolTip = full;
    button.accessibilityLabel = full;
}
- (void)toggleCompact:(id)sender {
    [NSUserDefaults.standardUserDefaults setBool:!compact() forKey:@"Compact"];
    [self refreshTitle];
}
- (void)showGuide:(id)sender {
    NSAlert *alert = [NSAlert new];
    alert.messageText = L(@"AudioIOの使い方", @"Using AudioIO");
    alert.informativeText = L(@"画面上部のメニューバーから切り替えられます。\n🔊 出力と 🎤 入力をクリックして選びます。✓ は現在の機器です。\n\n🔒 固定中は既定の機器を元に戻します。変更するには固定を解除してください。\n⚠️ 固定先と異なります。切断中は他の機器から音が出る場合があります。\n\n📷 映像は拡張を有効にし、会議アプリでAudioIO Cameraを選択します。🔴 は送信中です。会議後は映像を停止してください。", @"Click 🔊 🎤 in the menu bar to choose your Mac’s default output and input. ✓ marks the current device.\n\n🔒 AudioIO restores pinned defaults. Unpin before changing them.\n⚠️ The pinned device isn’t active. Sound may play elsewhere while disconnected.\n\nFor video, enable the extension and select AudioIO Camera in your meeting app. 🔴 means sending. Stop video after your call.");
    [alert addButtonWithTitle:@"OK"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    if (launched && !visible && !NSApp.modalWindow) [self showGuide:nil];
    return NO;
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    AudioObjectPropertyAddress watched[] = {
        defaultAddress(NO), defaultAddress(YES), effectsAddress(),
        addr(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
    };
    for (size_t i = 0; i < sizeof(watched)/sizeof(watched[0]); i++) {
        OSStatus result = AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &watched[i],
            dispatch_get_main_queue(), ^(UInt32 count, const AudioObjectPropertyAddress *changes) {
                [self routeChanged];
            });
        if (result) listenerFailed = YES;
    }
    if (listenerFailed) {
        NSTimer *poll = [NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(NSTimer *timer) {
            [self reconcile];
        }];
        poll.tolerance = 1;
    }
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidWakeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        [self routeChanged];
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        [self refreshTitle];
    }];
    if (@available(macOS 13,*)) {
        self.choice=[[CameraChoice alloc] initWithStore:NSUserDefaults.standardUserDefaults];
        for (NSString *name in @[AVCaptureDeviceWasConnectedNotification,AVCaptureDeviceWasDisconnectedNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){ [self refreshCameras]; }];
        for (NSString *name in @[NSWorkspaceWillSleepNotification,NSWorkspaceSessionDidResignActiveNotification,NSWorkspaceScreensDidSleepNotification])
            [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){ [self stopCamera:nil]; }];
        [self refreshCameras];
    }
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"AudioIO"];
    menu.autoenablesItems = NO;
    menu.delegate = self;
    self.statusItem.menu = menu;
    [self reconcile];
    [self menuNeedsUpdate:menu];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![prefs boolForKey:@"DidShowWelcome"]) {
        [self showGuide:nil];
        [prefs setBool:YES forKey:@"DidShowWelcome"];
    }
    launched = YES;
}
- (void)addText:(NSString *)text to:(NSMenu *)menu {
    NSMenuItem *row = [[NSMenuItem alloc] initWithTitle:text action:NULL keyEquivalent:@""];
    row.enabled = NO;
    [menu addItem:row];
}
- (void)appendDevices:(NSArray<NSNumber *> *)ids input:(BOOL)input to:(NSMenu *)menu {
    [self addText:(input ? L(@"入力（マイク）", @"Input (microphone)") : L(@"出力（スピーカー）", @"Output (speakers)")) to:menu];
    if (!ids) { [self addText:L(@"Core Audioから機器一覧を取得できません。メニューを開き直してください", @"Core Audio could not list devices. Reopen the menu.") to:menu]; return; }
    AudioDeviceID selected = kAudioObjectUnknown;
    OSStatus readStatus = currentDevice(input, &selected);
    if (readStatus) [self addText:[NSString stringWithFormat:L(@"既定の機器を取得できません（Core Audio %d）", @"Cannot read default (Core Audio %d)"), (int)readStatus] to:menu];
    else if (!selected) [self addText:L(@"既定の機器が未設定です", @"No default device") to:menu];
    NSMutableArray<NSMenuItem *> *rows = [NSMutableArray array];
    NSCountedSet<NSString *> *names = [[NSCountedSet alloc] init];
    for (NSNumber *number in ids) {
        AudioDeviceID device = number.unsignedIntValue;
        if (!supports(device, input)) continue;
        NSString *name = deviceName(device);
        [names addObject:name];
        NSMenuItem *row = [[NSMenuItem alloc] initWithTitle:name action:@selector(selectDevice:) keyEquivalent:@""];
        row.target = self;
        row.representedObject = number;
        row.identifier = deviceUID(device);
        if (pin(input) || !row.identifier.length) row.enabled = NO;
        row.tag = input ? 1 : 0;
        row.state = device == selected ? NSControlStateValueOn : NSControlStateValueOff;
        [rows addObject:row];
    }
    if (!rows.count) { [self addText:L(@"既定に設定できる機器がありません。接続を確認してください", @"No eligible devices. Check your connections.") to:menu]; return; }
    [rows sortUsingComparator:^NSComparisonResult(NSMenuItem *a, NSMenuItem *b) {
        if (a.state != b.state) return a.state == NSControlStateValueOn ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult result = [a.title localizedStandardCompare:b.title];
        return result != NSOrderedSame ? result : [(NSNumber *)a.representedObject compare:b.representedObject];
    }];
    for (NSMenuItem *row in rows) {
        if ([names countForObject:row.title] > 1) {
            row.title = [NSString stringWithFormat:@"%@（%@）", row.title, row.representedObject];
        }
        [menu addItem:row];
    }
}
- (void)addPinControl:(BOOL)input to:(NSMenu *)menu {
    NSDictionary *saved = pin(input);
    AudioDeviceID device = 0;
    NSString *uid = currentDevice(input, &device) ? nil : deviceUID(device);
    NSString *label = saved ? [NSString stringWithFormat:L(@"%@「%@」の固定を解除", @"Unpin %@ · %@"), input ? L(@"マイク", @"microphone") : L(@"出力", @"output"), saved[@"name"]] : (input ? L(@"現在のマイクを固定", @"Pin current microphone") : L(@"現在の出力を固定", @"Pin current output"));
    NSMenuItem *toggle = [[NSMenuItem alloc] initWithTitle:label action:@selector(togglePin:) keyEquivalent:@""];
    toggle.target = self;
    toggle.tag = input;
    toggle.representedObject = uid;
    toggle.enabled = saved || uid.length;
    [menu addItem:toggle];
    NSString *status = input ? self.inputStatus : self.outputStatus;
    if (saved && ![self matchesPin:input])
        [self addText:status ?: L(@"固定先を確認中", @"Checking pin…") to:menu];
    if (!saved && !uid.length) [self addText:L(@"固定できる機器を識別できません", @"Cannot identify a device to pin") to:menu];
}
#include "Settings.inc"
#include "CameraMenu.inc"
- (void)menuNeedsUpdate:(NSMenu *)menu {
#ifndef AUDIOIO_TEST
    if (@available(macOS 13,*)) [self refreshCameras];
#endif
    [self refreshTitle];
    [menu removeAllItems];
    NSArray<NSNumber *> *devices = availableDevices();
    [self appendDevices:devices input:NO to:menu];
    [self addPinControl:NO to:menu];
    if (self.effectsStatus) [self addText:self.effectsStatus to:menu];
    [menu addItem:NSMenuItem.separatorItem];
    [self appendDevices:devices input:YES to:menu];
    [self addPinControl:YES to:menu];
    [menu addItem:NSMenuItem.separatorItem];
#ifndef AUDIOIO_TEST
    [self appendCameras:menu];
    [menu addItem:NSMenuItem.separatorItem];
#endif
    if (listenerFailed) [self addText:L(@"変更通知を取得できないため定期確認中", @"Notifications unavailable. Checking periodically.") to:menu];
    NSMenuItem *mini = [menu addItemWithTitle:L(@"アイコンのみ表示", @"Show icons only") action:@selector(toggleCompact:) keyEquivalent:@""];
    mini.target = self;
    mini.state = compact() ? NSControlStateValueOn : NSControlStateValueOff;
    NSString *v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    [menu addItemWithTitle:L(@"AudioIO の設定…",@"AudioIO Settings…") action:@selector(showSettings:) keyEquivalent:@""].target=self;
    NSMenuItem *help = [menu addItemWithTitle:[NSString stringWithFormat:L(@"使い方 · AudioIO %@", @"Help · AudioIO %@"),v] action:@selector(showGuide:) keyEquivalent:@""];
    help.target = self;
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:L(@"終了", @"Quit AudioIO") action:@selector(terminate:) keyEquivalent:@""];
    quit.target = NSApp;
    [menu addItem:quit];
}
- (void)selectDevice:(NSMenuItem *)sender {
    BOOL input = sender.tag == 1;
    AudioDeviceID selected = kAudioObjectUnknown;
    AudioDeviceID target = [(NSNumber *)sender.representedObject unsignedIntValue];
    if (pin(input) || (currentDevice(input, &selected) == noErr && selected == target)) return;
    AudioObjectPropertyAddress property = defaultAddress(input);
    if (!sender.identifier.length || ![sender.identifier isEqual:deviceUID(target)] || !supports(target, input)) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = L(@"機器が変わりました。メニューを開き直してください。", @"Device changed. Please reopen the menu.");
        [alert runModal];
        return;
    }
    unsigned generation = ++selectionGeneration[input];
    OSStatus status = AudioObjectSetPropertyData(kAudioObjectSystemObject, &property, 0, NULL, sizeof(target), &target);
    if (status == noErr) {
        NSString *name = sender.title;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC),dispatch_get_main_queue(), ^{
            AudioDeviceID actual = 0;
            if (self->selectionGeneration[input] != generation) return;
            if (!pin(input) && (currentDevice(input,&actual) || actual != target)) {
                NSAlert *warning = [NSAlert new];
                warning.messageText = [NSString stringWithFormat:L(@"「%@」への切替を確認できませんでした", @"Could not confirm the switch to %@"), name];
                warning.informativeText = L(@"接続と他のアプリの設定を確認してください。", @"Check the connection and other apps’ device settings.");
                [warning runModal];
            }
            [self refreshTitle];
        });
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = input ? L(@"入力を切り替えられませんでした", @"Could not switch input") : L(@"出力を切り替えられませんでした", @"Could not switch output");
    alert.informativeText = [NSString stringWithFormat:L(@"「%@」の接続を確認して、もう一度選んでください。（エラー %d）", @"Check the connection to %@ and try again (error %d)."), sender.title, (int)status];
    [alert addButtonWithTitle:@"OK"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}
@end
#ifndef AUDIOIO_TEST
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) AudioIO *delegate = [[AudioIO alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
#endif
