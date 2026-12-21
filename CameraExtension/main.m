#import <Foundation/Foundation.h>
#import <CoreMediaIO/CMIOExtension.h>
#import <CoreVideo/CoreVideo.h>
#import "Shared.h"

static uint64_t hostTime(void) {
    return CMTimeConvertScale(CMClockGetTime(CMClockGetHostTimeClock()),1000000000,kCMTimeRoundingMethod_Default).value;
}
@interface Channel : NSObject <CMIOExtensionStreamSource>
@property(nonatomic,strong) CMIOExtensionStream *stream;
@property(nonatomic,strong) CMIOExtensionStreamFormat *format;
@property(nonatomic,strong) CMIOExtensionClient *writer;
@property(nonatomic,weak) Channel *output;
@property(nonatomic) NSUInteger readers;
@property(nonatomic) NSUInteger generation;
@property(nonatomic) BOOL consuming;
@property(nonatomic) uint64_t lastFrame;
@property(nonatomic,strong) dispatch_source_t timer;
@property(nonatomic) CVPixelBufferRef blank;
@end
@implementation Channel
- (instancetype)initWithDevice:(CMIOExtensionDevice *)device sink:(BOOL)sink {
    if (!(self=[super init])) return nil;
    CMVideoFormatDescriptionRef fmt=NULL;
    if (CMVideoFormatDescriptionCreate(NULL,kCVPixelFormatType_32BGRA,CameraWidth,CameraHeight,NULL,&fmt)) return nil;
    CMTime interval=CMTimeMake(1,CameraFPS);
    _format=[CMIOExtensionStreamFormat streamFormatWithFormatDescription:fmt maxFrameDuration:interval minFrameDuration:interval validFrameDurations:nil];
    CFRelease(fmt);
    NSUUID *uid=[[NSUUID alloc] initWithUUIDString:sink ? CameraSinkID : CameraSourceID];
    _stream=[[CMIOExtensionStream alloc] initWithLocalizedName:sink ? @"AudioIO Feed" : @"AudioIO Camera"
        streamID:uid direction:sink ? CMIOExtensionStreamDirectionSink : CMIOExtensionStreamDirectionSource
        clockType:CMIOExtensionStreamClockTypeHostTime source:self];
    if (![device addStream:_stream error:nil]) return nil;
    if (!sink) {
        NSDictionary *a=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
        if (CVPixelBufferCreate(NULL,CameraWidth,CameraHeight,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)a,&_blank)) return nil;
        CVPixelBufferLockBaseAddress(_blank,0);
        memset(CVPixelBufferGetBaseAddress(_blank),0,CVPixelBufferGetDataSize(_blank));
        CVPixelBufferUnlockBaseAddress(_blank,0);
    }
    return self;
}
- (void)dealloc { if (_blank) CVPixelBufferRelease(_blank); }
- (NSArray *)formats { return @[_format]; }
- (NSSet *)availableProperties {
    NSMutableSet *s=[NSMutableSet setWithObjects:CMIOExtensionPropertyStreamActiveFormatIndex,CMIOExtensionPropertyStreamFrameDuration,nil];
    if (self.stream.direction==CMIOExtensionStreamDirectionSink) {
        [s addObject:CMIOExtensionPropertyStreamSinkBufferQueueSize];
        [s addObject:CMIOExtensionPropertyStreamSinkBuffersRequiredForStartup];
    }
    return s;
}
- (CMIOExtensionStreamProperties *)streamPropertiesForProperties:(NSSet *)keys error:(NSError **)error {
    CMIOExtensionStreamProperties *p=[CMIOExtensionStreamProperties streamPropertiesWithDictionary:@{}];
    if ([keys containsObject:CMIOExtensionPropertyStreamActiveFormatIndex]) p.activeFormatIndex=@0;
    if ([keys containsObject:CMIOExtensionPropertyStreamFrameDuration])
        p.frameDuration=CFBridgingRelease(CMTimeCopyAsDictionary(CMTimeMake(1,CameraFPS),NULL));
    if ([keys containsObject:CMIOExtensionPropertyStreamSinkBufferQueueSize]) p.sinkBufferQueueSize=@3;
    if ([keys containsObject:CMIOExtensionPropertyStreamSinkBuffersRequiredForStartup]) p.sinkBuffersRequiredForStartup=@1;
    return p;
}
- (BOOL)setStreamProperties:(CMIOExtensionStreamProperties *)p error:(NSError **)err { return p.activeFormatIndex.integerValue==0; }
- (BOOL)authorizedToStartStreamForClient:(CMIOExtensionClient *)client {
    if (_stream.direction==CMIOExtensionStreamDirectionSource) return YES;
    if (@available(macOS 13.0,*)) {
        if (![client.signingID isEqual:@"app.anytools.local.audio-io"]) return NO;
        if (_writer && ![_writer.clientID isEqual:client.clientID]) return NO;
        _writer=client;
        return YES;
    }
    return NO;
}
- (void)send:(CVPixelBufferRef)image {
    if (!_readers || !image || CVPixelBufferGetPixelFormatType(image)!=kCVPixelFormatType_32BGRA ||
        CVPixelBufferGetWidth(image)!=CameraWidth || CVPixelBufferGetHeight(image)!=CameraHeight) return;
    uint64_t now=hostTime();
    CMSampleTimingInfo timing={CMTimeMake(1,CameraFPS),CMTimeMake(now,1000000000),kCMTimeInvalid};
    CMSampleBufferRef sample=NULL;
    if (!CMSampleBufferCreateReadyWithImageBuffer(NULL,image,_format.formatDescription,&timing,&sample)) {
        [_stream sendSampleBuffer:sample discontinuity:0 hostTimeInNanoseconds:now];
        CFRelease(sample);
        if (image!=_blank) _lastFrame=now;
    }
}
- (void)tick {
    if (_stream.direction==CMIOExtensionStreamDirectionSource) {
        if (hostTime()-_lastFrame>200000000) [self send:_blank];
        return;
    }
    if (!_writer || _consuming) return;
    NSUInteger generation=_generation;
    _consuming=YES;
    [_stream consumeSampleBufferFromClient:_writer completionHandler:^(CMSampleBufferRef buffer,uint64_t seq,CMIOExtensionStreamDiscontinuityFlags flags,BOOL more,NSError *error) {
        if (buffer) CFRetain(buffer);
        dispatch_async(dispatch_get_main_queue(),^{
            if (generation==self.generation) {
                self.consuming=NO;
                if (buffer && !error) {
                    [self.output send:CMSampleBufferGetImageBuffer(buffer)];
                    [self.stream notifyScheduledOutputChanged:[CMIOExtensionScheduledOutput scheduledOutputWithSequenceNumber:seq hostTimeInNanoseconds:hostTime()]];
                }
            }
            if (buffer) CFRelease(buffer);
        });
    }];
}
- (BOOL)startStreamAndReturnError:(NSError **)error {
    if (_readers++) return YES;
    _timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
    dispatch_source_set_timer(_timer,DISPATCH_TIME_NOW,NSEC_PER_SEC/CameraFPS,NSEC_PER_MSEC);
    __weak Channel *weak=self;
    dispatch_source_set_event_handler(_timer,^{[weak tick];});
    dispatch_resume(_timer);
    return YES;
}
- (BOOL)stopStreamAndReturnError:(NSError **)error {
    if (!_readers || --_readers) return YES;
    dispatch_source_cancel(_timer);
    _timer=nil;
    _generation++;
    _consuming=NO;
    _writer=nil;
    _lastFrame=0;
    if (_output) [_output send:_output.blank];
    return YES;
}
@end

@interface Camera : NSObject <CMIOExtensionDeviceSource>
@property(nonatomic,strong) CMIOExtensionDevice *device;
@property(nonatomic,strong) Channel *source;
@property(nonatomic,strong) Channel *sink;
@end
@implementation Camera
- (instancetype)init {
    if (!(self=[super init])) return nil;
    _device=[[CMIOExtensionDevice alloc] initWithLocalizedName:@"AudioIO Camera" deviceID:[[NSUUID alloc] initWithUUIDString:CameraDeviceID] legacyDeviceID:nil source:self];
    _source=[[Channel alloc] initWithDevice:_device sink:NO];
    _sink=[[Channel alloc] initWithDevice:_device sink:YES];
    _sink.output=_source;
    return _source && _sink ? self : nil;
}
- (NSSet *)availableProperties {
    return [NSSet setWithObjects:CMIOExtensionPropertyDeviceModel,CMIOExtensionPropertyDeviceTransportType,nil];
}
- (CMIOExtensionDeviceProperties *)devicePropertiesForProperties:(NSSet *)keys error:(NSError **)error {
    CMIOExtensionDeviceProperties *p=[CMIOExtensionDeviceProperties devicePropertiesWithDictionary:@{}];
    if ([keys containsObject:CMIOExtensionPropertyDeviceModel]) p.model=@"AudioIO Camera";
    if ([keys containsObject:CMIOExtensionPropertyDeviceTransportType]) p.transportType=@((UInt32)'virt');
    return p;
}
- (BOOL)setDeviceProperties:(CMIOExtensionDeviceProperties *)p error:(NSError **)error {return YES;}
@end
@interface Provider : NSObject <CMIOExtensionProviderSource>
@property(nonatomic,strong) Camera *camera;
@property(nonatomic,strong) CMIOExtensionProvider *provider;
@end
@implementation Provider
- (BOOL)connectClient:(CMIOExtensionClient *)client error:(NSError **)error {return YES;}
- (void)disconnectClient:(CMIOExtensionClient *)client {
    if ([client.clientID isEqual:self.camera.sink.writer.clientID]) [self.camera.sink stopStreamAndReturnError:nil];
}
- (NSSet *)availableProperties {return [NSSet setWithObject:CMIOExtensionPropertyProviderManufacturer];}
- (CMIOExtensionProviderProperties *)providerPropertiesForProperties:(NSSet *)keys error:(NSError **)error {
    CMIOExtensionProviderProperties *p=[CMIOExtensionProviderProperties providerPropertiesWithDictionary:@{}];
    p.manufacturer=@"ANYTOOLS, K.K.";
    return p;
}
- (BOOL)setProviderProperties:(CMIOExtensionProviderProperties *)p error:(NSError **)error {return YES;}
@end
int main(void) {
    @autoreleasepool {
        static Provider *app;
        app=[Provider new];
        app.provider=[[CMIOExtensionProvider alloc] initWithSource:app clientQueue:dispatch_get_main_queue()];
        app.camera=[Camera new];
        if (!app.camera || ![app.provider addDevice:app.camera.device error:nil]) return 1;
        [CMIOExtensionProvider startServiceWithProvider:app.provider];
    }
    dispatch_main();
}
