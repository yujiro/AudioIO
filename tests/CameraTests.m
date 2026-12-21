#import "../CameraChoice.h"
#include <assert.h>
int main(void) {
 @autoreleasepool {
    NSString *domain = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:domain];
    CameraChoice *c=[[CameraChoice alloc] initWithStore:defaults];
    NSDictionary *both=@{@"A":@"Camera", @"B":@"Camera"};
    assert(![c activeIn:both]);
    assert(![c choose:@"C" available:both]);
    assert([c choose:@"A" available:both]);
    assert([c choose:@"B" available:both]);
    assert(![c togglePin:@"A" available:both]);
    assert([c togglePin:@"B" available:both]);
    c=[[CameraChoice alloc] initWithStore:defaults];
    assert(c.pinned && ![c choose:@"A" available:both]);
    NSDictionary *onlyA=@{@"A":@"Camera"};
    assert(![c activeIn:onlyA]);
    assert([[c activeIn:both] isEqual:@"B"]);
    assert([c togglePin:@"B" available:onlyA]);
    assert([c choose:@"A" available:onlyA]);
    [defaults removePersistentDomainForName:domain];
    puts("Camera choice tests passed");
 }
}
