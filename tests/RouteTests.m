#define AUDIOIO_TEST
#import "../AudioIO.m"
#include <assert.h>

static void savePin(BOOL input, AudioDeviceID d) {
    [NSUserDefaults.standardUserDefaults setObject:@{@"uid":deviceUID(d),@"name":deviceName(d)} forKey:pinKey(input)];
}
static void clearPins(void) {
    for (int i=0;i<2;i++) [NSUserDefaults.standardUserDefaults removeObjectForKey:pinKey(i)];
}
int main(void) {
    @autoreleasepool {
        clearPins();
        AudioIO *app = [AudioIO new];
        connected = @[@1,@2,@3,@4];
        for (unsigned mask=0;mask<4;mask++) {
            clearPins();
            activeIDs[0]=3; activeIDs[1]=4;
            if (mask&1) savePin(NO,1);
            if (mask&2) savePin(YES,2);
            [app reconcile];
            assert(activeIDs[0]==((mask&1)?1:3));
            assert(activeIDs[1]==((mask&2)?2:4));
        }
        connected = @[@3,@4]; activeIDs[0]=3; activeIDs[1]=4;
        int before = writes;
        [app reconcile];
        assert(app.inputStatus && app.outputStatus && before==writes);
        connected = @[@1,@2,@3,@4];
        [app reconcile];
        assert(!app.inputStatus && !app.outputStatus && activeIDs[0]==1 && activeIDs[1]==2);
        activeIDs[0]=3;
        [app reconcile];
        assert(app.outputStatus && activeIDs[0]==3);
        RestoreBudget b={0};
        assert(allowRestore(&b,1) && allowRestore(&b,2) && allowRestore(&b,3));
        assert(!allowRestore(&b,4) && allowRestore(&b,11));
        app=[AudioIO new]; fault=-123;
        [app reconcile]; assert([app.outputStatus containsString:@"-123"]);
        fault=0; ignoreWrite=YES; [app reconcile]; assert(app.outputStatus);
        assert([trimName(@"0123456789abcdefghi") hasSuffix:@"…"]);
        clearPins();
        ignoreWrite=NO;
        app=[AudioIO new];
        activeIDs[0]=1; activeIDs[1]=2;
        before=writes;
        [app reconcile]; assert(!followsOutput() && effectsID==3 && before==writes);
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:followKey];
        [app reconcile]; assert(effectsID==1 && writes==before+1);
        [app reconcile]; assert(writes==before+1);
        activeIDs[0]=3; [app reconcile]; assert(effectsID==3 && activeIDs[1]==2);
        effectsID=1; [app reconcile]; assert(effectsID==3);
        activeIDs[0]=5; [app reconcile]; assert(effectsID==3 && app.effectsStatus);
        activeIDs[0]=1; fault=-77; [app reconcile]; assert([app.effectsStatus containsString:@"-77"]);
        fault=0; [app reconcile]; assert(!app.effectsStatus && effectsID==1);
        [NSUserDefaults.standardUserDefaults removeObjectForKey:followKey];
        activeIDs[0]=3; [app reconcile]; assert(effectsID==1);
        puts("PASS: sound effects opt-in, sync, external changes, unsupported output, failure and opt-out");
        if (getenv("MENU_TEST")) {
            [NSApplication sharedApplication];
            NSMenu *menu=[NSMenu new]; menu.autoenablesItems=NO;
            connected=@[@1,@2,@3,@4,@5,@7];
            [app menuNeedsUpdate:menu];
            assert([menu itemWithTitle:@"USB Audio（5）"] && [menu itemWithTitle:@"USB Audio（7）"]);
            assert([menu itemWithTitle:L(@"現在のマイクを固定",@"Pin current microphone")]);
            connected=@[]; [app menuNeedsUpdate:menu];
            NSMenuItem *settings=[menu itemWithTitle:L(@"AudioIO の設定…",@"AudioIO Settings…")];
            assert(settings && settings.target==app && settings.action==@selector(showSettings:));
            [app showSettings:nil];
            assert(app.settings.visible && app.settings.frame.size.height>100);
            NSButton *follow=nil;
            for (NSView *v in [(NSStackView *)app.settings.contentView arrangedSubviews])
                if ([v isKindOfClass:NSButton.class] && [(NSButton *)v action]==@selector(toggleEffects:)) follow=(NSButton *)v;
            assert(follow && follow.state==NSControlStateValueOff);
            [follow performClick:nil];
            assert(followsOutput() && effectsID==3 && [app.effectsLabel.stringValue containsString:deviceName(3)]);
            [app updateSettings];
            assert(followsOutput());
            [app.settings close];
            [NSUserDefaults.standardUserDefaults removeObjectForKey:followKey];
            puts("PASS: sound effects checkbox and device label");
            assert([menu itemWithTitle:L(@"終了",@"Quit AudioIO")]);
        }
        puts("PASS: independent pins, removal, reconnect, rate limit, rejected and delayed changes, truncation");
    }
}
