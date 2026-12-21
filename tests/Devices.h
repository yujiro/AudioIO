// This target never reads or writes a real audio route.
static AudioDeviceID activeIDs[2] = {1,2};
static NSArray *connected;
static int writes, fault;
static BOOL ignoreWrite;
static AudioDeviceID effectsID=3;
static OSStatus readEffects(AudioDeviceID *out) { *out=effectsID; return 0; }
static BOOL acceptsEffects(AudioDeviceID d) { return d!=5; }
static OSStatus currentDevice(BOOL input, AudioDeviceID *out) {
    *out = activeIDs[input];
    return 0;
}
static NSArray *availableDevices(void) { return connected; }
static BOOL supports(AudioDeviceID d, BOOL input) {
    return [connected containsObject:@(d)] && ((d % 2 == 0) == input);
}
static NSString *deviceUID(AudioDeviceID d) {
    return d ? [NSString stringWithFormat:@"demo-%u", (unsigned)d] : nil;
}
static NSString *deviceName(AudioDeviceID d) {
    return @[@"", @"AirPods Pro", L(@"MacBook Proのマイク",@"MacBook Pro Microphone"),
        L(@"MacBook Proのスピーカー",@"MacBook Pro Speakers"), @"AirPods Pro", @"USB Audio", @"USB Audio", @"USB Audio"][d];
}
static OSStatus writeDevice(const AudioObjectPropertyAddress *p, const void *data) {
    writes++;
    if (fault) return fault;
    if (p->mSelector==kAudioHardwarePropertyDefaultSystemOutputDevice) {
        if (!ignoreWrite) effectsID=*(const AudioDeviceID *)data;
        return 0;
    }
    if (!ignoreWrite) activeIDs[p->mSelector == kAudioHardwarePropertyDefaultInputDevice] = *(const AudioDeviceID *)data;
    return 0;
}
#define AudioObjectSetPropertyData(obj,p,qs,q,sz,data) writeDevice(p,data)
