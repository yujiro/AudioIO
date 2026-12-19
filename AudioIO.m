#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
#include <stdlib.h>

static AudioObjectPropertyAddress addr(AudioObjectPropertySelector selector, AudioObjectPropertyScope scope) {
    return (AudioObjectPropertyAddress){ selector, scope, kAudioObjectPropertyElementMain };
}
static AudioObjectPropertyAddress defaultAddress(BOOL input) {
    return addr(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
                kAudioObjectPropertyScopeGlobal);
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
    return [NSString stringWithFormat:@"オーディオ機器 %u", (unsigned int)device];
}

@interface AudioIO : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property (copy) NSString *inputStatus;
@property (copy) NSString *outputStatus;
@property (strong) NSStatusItem *statusItem;
@end
static NSString *routeName(BOOL input) {
    AudioDeviceID device = 0;
    if (currentDevice(input, &device)) return @"取得不可";
    return device ? deviceName(device) : @"未設定";
}
static NSString *deviceUID(AudioDeviceID device) {
    if (!device) return nil;
    AudioObjectPropertyAddress p = addr(kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal);
    CFStringRef uid = NULL;
    UInt32 size = sizeof(uid);
    if (AudioObjectGetPropertyData(device, &p, 0, NULL, &size, &uid)) return nil;
    return CFBridgingRelease(uid);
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
    if (pin(input)) {
        [prefs removeObjectForKey:pinKey(input)];
    } else {
        AudioDeviceID device = 0;
        NSString *uid = currentDevice(input, &device) ? nil : deviceUID(device);
        if (!uid.length || ![uid isEqual:[sender representedObject]]) {
            NSAlert *alert = [NSAlert new];
            alert.messageText = @"機器が変わったか、識別できません。メニューを開き直してください。";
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
            status = @"機器情報の取得に失敗";
        } else if (![saved[@"uid"] isEqual:deviceUID(active)]) {
            status = @"再接続待ち";
            for (NSNumber *n in devices) {
                AudioDeviceID target = n.unsignedIntValue;
                if (![saved[@"uid"] isEqual:deviceUID(target)] || !supports(target, input)) continue;
                AudioObjectPropertyAddress p = defaultAddress(input);
                OSStatus err = AudioObjectSetPropertyData(kAudioObjectSystemObject, &p, 0, NULL, sizeof(target), &target);
                status = err ? [NSString stringWithFormat:@"復帰失敗（%d）", (int)err] : nil;
                break;
            }
        }
    }
    return status;
}
- (void)reconcile {
    self.outputStatus = [self restorePin:NO];
    self.inputStatus = [self restorePin:YES];
    [self refreshTitle];
}
- (void)routeChanged {
    [self refreshTitle];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reconcile) object:nil];
    [self performSelector:@selector(reconcile) withObject:nil afterDelay:0.4];
}
- (void)refreshTitle {
    NSString *outName = routeName(NO), *inName = routeName(YES);
    NSStatusBarButton *button = self.statusItem.button;
    NSString *full = [NSString stringWithFormat:@"出力：%@  入力：%@", outName, inName];
    NSString *outMark = pin(NO) ? (self.outputStatus ? @"⚠️" : @"🔒") : @"";
    NSString *inMark = pin(YES) ? (self.inputStatus ? @"⚠️" : @"🔒") : @"";
    NSString *title = [outName isEqualToString:inName]
        ? [NSString stringWithFormat:@"🔊%@ 🎤%@ %@", outMark, inMark, inName]
        : [NSString stringWithFormat:@"🔊 %@%@  🎤 %@%@", outName, outMark, inName, inMark];
    if (![button.title isEqualToString:title]) {
        button.title = title;
        button.toolTip = full;
        button.accessibilityLabel = full;
    }
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    AudioObjectPropertyAddress watched[] = {
        defaultAddress(NO), defaultAddress(YES),
        addr(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
    };
    for (int i = 0; i < 3; i++) {
        AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &watched[i],
            dispatch_get_main_queue(), ^(UInt32 count, const AudioObjectPropertyAddress *changes) {
                [self routeChanged];
            });
    }
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        [self refreshTitle];
    }];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"AudioIO"];
    menu.autoenablesItems = NO;
    menu.delegate = self;
    self.statusItem.menu = menu;
    [self reconcile];
    [self menuNeedsUpdate:menu];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![prefs boolForKey:@"DidShowWelcome"]) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"AudioIOを起動しました";
        alert.informativeText = @"画面上部のメニューバーから切り替えられます。\n入出力の機器名をクリックし、出力または入力の機器を選んでください。✓ が現在の機器です。";
        [alert addButtonWithTitle:@"OK"];
        [NSApp activateIgnoringOtherApps:YES];
        [alert runModal];
        [prefs setBool:YES forKey:@"DidShowWelcome"];
    }
}
- (void)addText:(NSString *)text to:(NSMenu *)menu {
    NSMenuItem *row = [[NSMenuItem alloc] initWithTitle:text action:NULL keyEquivalent:@""];
    row.enabled = NO;
    [menu addItem:row];
}
- (void)appendDevices:(NSArray<NSNumber *> *)ids input:(BOOL)input to:(NSMenu *)menu {
    [self addText:(input ? @"入力（マイク）" : @"出力（スピーカー）") to:menu];
    if (!ids) { [self addText:@"Core Audioから機器一覧を取得できません。メニューを開き直してください" to:menu]; return; }
    AudioDeviceID selected = kAudioObjectUnknown;
    OSStatus readStatus = currentDevice(input, &selected);
    if (readStatus) [self addText:[NSString stringWithFormat:@"既定の機器を取得できません（Core Audio %d）", (int)readStatus] to:menu];
    else if (!selected) [self addText:@"既定の機器が未設定です" to:menu];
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
        if (pin(input)) row.enabled = NO;
        row.tag = input ? 1 : 0;
        row.state = device == selected ? NSControlStateValueOn : NSControlStateValueOff;
        [rows addObject:row];
    }
    if (!rows.count) { [self addText:@"既定に設定できる機器がありません。接続を確認してください" to:menu]; return; }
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
    NSString *label = saved ? [NSString stringWithFormat:@"%@「%@」の固定を解除", input ? @"マイク" : @"出力", saved[@"name"]] : (input ? @"現在のマイクを固定" : @"現在の出力を固定");
    NSMenuItem *toggle = [[NSMenuItem alloc] initWithTitle:label action:@selector(togglePin:) keyEquivalent:@""];
    toggle.target = self;
    toggle.tag = input;
    toggle.representedObject = uid;
    toggle.enabled = saved || uid.length;
    [menu addItem:toggle];
    NSString *status = input ? self.inputStatus : self.outputStatus;
    if (saved && status) [self addText:status to:menu];
    if (!saved && !uid.length) [self addText:@"固定できる機器を識別できません" to:menu];
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self refreshTitle];
    [menu removeAllItems];
    NSArray<NSNumber *> *devices = availableDevices();
    [self appendDevices:devices input:NO to:menu];
    [self addPinControl:NO to:menu];
    [menu addItem:NSMenuItem.separatorItem];
    [self appendDevices:devices input:YES to:menu];
    [self addPinControl:YES to:menu];
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"終了" action:@selector(terminate:) keyEquivalent:@""];
    quit.target = NSApp;
    [menu addItem:quit];
}
- (void)selectDevice:(NSMenuItem *)sender {
    BOOL input = sender.tag == 1;
    AudioDeviceID selected = kAudioObjectUnknown;
    AudioDeviceID target = [(NSNumber *)sender.representedObject unsignedIntValue];
    if (currentDevice(input, &selected) == noErr && selected == target) return;
    AudioObjectPropertyAddress property = defaultAddress(input);
    OSStatus status = AudioObjectSetPropertyData(kAudioObjectSystemObject, &property, 0, NULL, sizeof(target), &target);
    if (status == noErr) return;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = input ? @"入力を切り替えられませんでした" : @"出力を切り替えられませんでした";
    alert.informativeText = [NSString stringWithFormat:@"「%@」の接続を確認して、もう一度選んでください。（エラー %d）", sender.title, (int)status];
    [alert addButtonWithTitle:@"OK"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}
@end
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
