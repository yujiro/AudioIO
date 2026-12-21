#import <Foundation/Foundation.h>

// Look up by identifier, never by localized name. A missing pin must not silently select a different camera.
@interface CameraChoice : NSObject
@property(nonatomic,readonly) NSUserDefaults *store;
- (instancetype)initWithStore:(NSUserDefaults *)store;
- (BOOL)choose:(NSString *)uid available:(NSDictionary<NSString *, NSString *> *)devices;
- (BOOL)togglePin:(NSString *)uid available:(NSDictionary<NSString *, NSString *> *)devices;
@property(nonatomic,readonly) NSString *uid;
@property(nonatomic,readonly) NSString *name;
@property(nonatomic,readonly) BOOL pinned;
- (NSString *)activeIn:(NSDictionary<NSString *, NSString *> *)devices;
@end
@implementation CameraChoice
- (instancetype)initWithStore:(NSUserDefaults *)store {
    if ((self=[super init])) _store=store;
    return self;
}
- (NSDictionary *)selection { return [_store dictionaryForKey:@"CameraChoice"]; }
- (NSString *)uid { return self.selection[@"id"]; }
- (NSString *)name { return self.selection[@"label"]; }
- (BOOL)pinned { return [self.selection[@"pinned"] boolValue]; }
- (NSString *)activeIn:(NSDictionary<NSString *, NSString *> *)devices {
    NSString *uid = self.uid;
    return uid.length && devices[uid] ? uid : nil;
}
- (BOOL)choose:(NSString *)uid available:(NSDictionary<NSString *, NSString *> *)devices {
    if (self.pinned || !uid.length || !devices[uid]) return NO;
    [_store setObject:@{@"id":uid,@"label":devices[uid],@"pinned":@NO} forKey:@"CameraChoice"];
    return YES;
}
- (BOOL)togglePin:(NSString *)uid available:(NSDictionary<NSString *, NSString *> *)devices {
    if (![self.uid isEqual:uid] || (!self.pinned && !devices[uid])) return NO;
    NSMutableDictionary *value=[self.selection mutableCopy];
    value[@"pinned"]=@(!self.pinned);
    [_store setObject:value forKey:@"CameraChoice"];
    return YES;
}
@end
