#import <AVFoundation/AVFoundation.h>
#import <CoreMediaIO/CMIOHardware.h>
#import <CoreImage/CoreImage.h>
#import <SystemExtensions/SystemExtensions.h>
#import "CameraExtension/Shared.h"
#import "CameraChoice.h"

static NSArray *cmioIDs(CMIOObjectID obj, UInt32 key, UInt32 scope) {
    CMIOObjectPropertyAddress address={key,scope,0};
    UInt32 size=0,used=0;
    if (CMIOObjectGetPropertyDataSize(obj,&address,0,NULL,&size) || !size) return @[];
    NSMutableData *data=[NSMutableData dataWithLength:size];
    if (CMIOObjectGetPropertyData(obj,&address,0,NULL,size,&used,data.mutableBytes)) return @[];
    NSMutableArray *result=[NSMutableArray array];
    const UInt32 *values=data.bytes;
    for (NSUInteger i=0;i<used/4;i++) [result addObject:@(values[i])];
    return result;
}
static CMIODeviceID bridgeDevice(void) {
    for (NSNumber *n in cmioIDs(kCMIOObjectSystemObject,kCMIOHardwarePropertyDevices,kCMIOObjectPropertyScopeGlobal)) {
        CMIOObjectPropertyAddress property={kCMIODevicePropertyDeviceUID,kCMIOObjectPropertyScopeGlobal,0};
        CFStringRef raw=NULL; UInt32 used=0;
        if (CMIOObjectGetPropertyData(n.unsignedIntValue,&property,0,NULL,sizeof(raw),&used,&raw)) continue;
        NSString *uid=CFBridgingRelease(raw);
        if ([uid caseInsensitiveCompare:CameraDeviceID]==NSOrderedSame && uid.length) return n.unsignedIntValue;
    }
    return 0;
}
static NSDictionary *videoDevices(void) {
    NSMutableArray *types=[NSMutableArray arrayWithObject:AVCaptureDeviceTypeBuiltInWideAngleCamera];
    if (@available(macOS 14,*)) [types addObjectsFromArray:@[AVCaptureDeviceTypeExternal,AVCaptureDeviceTypeContinuityCamera]];
    else [types addObject:AVCaptureDeviceTypeExternalUnknown];
    AVCaptureDeviceDiscoverySession *discovery=[AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:types mediaType:AVMediaTypeVideo position:AVCaptureDevicePositionUnspecified];
    NSMutableDictionary *devices=[NSMutableDictionary dictionary];
    for (AVCaptureDevice *camera in discovery.devices) {
        if ([camera.uniqueID caseInsensitiveCompare:CameraDeviceID]==NSOrderedSame ||
            [camera.localizedName isEqual:@"AudioIO Camera"] || !camera.connected) continue;
        devices[camera.uniqueID]=camera.localizedName;
    }
    return devices;
}
static void queueChanged(CMIOStreamID streamID, void *token, void *context) {}
static CVPixelBufferRef scaledFrame(CIContext *context, CVPixelBufferRef frame) {
    CVPixelBufferRef dest=NULL;
    NSDictionary *attributes=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
    if (CVPixelBufferCreate(NULL,CameraWidth,CameraHeight,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)attributes,&dest)) return NULL;
    CIImage *image=[CIImage imageWithCVPixelBuffer:frame];
    CGFloat scale=MIN(CameraWidth/image.extent.size.width,CameraHeight/image.extent.size.height);
    image=[image imageByApplyingTransform:CGAffineTransformMakeScale(scale,scale)];
    image=[image imageByApplyingTransform:CGAffineTransformMakeTranslation((CameraWidth-image.extent.size.width)/2,(CameraHeight-image.extent.size.height)/2)];
    CIImage *background=[[CIImage imageWithColor:CIColor.blackColor] imageByCroppingToRect:CGRectMake(0,0,CameraWidth,CameraHeight)];
    [context render:[image imageByCompositingOverImage:background] toCVPixelBuffer:dest];
    return dest;
}
@interface CameraFeed : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate> {
    CMSimpleQueueRef frames;
    CMIODeviceID device;
    CMIOStreamID sink;
    CMVideoFormatDescriptionRef format;
    CIContext *context;
    AVCaptureSession *session;
    AVCaptureVideoDataOutput *output;
    uint64_t last;
}
@property(nonatomic,strong) dispatch_queue_t worker;
@property(atomic) BOOL cancelled;
@property(nonatomic,copy) void (^failure)(NSString *);
@end
@implementation CameraFeed
- (instancetype)init {
    static dispatch_queue_t serial; static dispatch_once_t once;
    dispatch_once(&once,^{serial=dispatch_queue_create("AudioIO.video",DISPATCH_QUEUE_SERIAL);});
    if ((self=[super init])) _worker=serial;
    return self;
}
- (void)tearDown {
    [output setSampleBufferDelegate:nil queue:NULL];
    [session stopRunning];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    session=nil; output=nil;
    if (sink) CMIODeviceStopStream(device,sink);
    sink=0;
    if (frames) { CFRelease(frames); frames=NULL; }
    if (format) { CFRelease(format); format=NULL; }
    context=nil;
}
- (void)stop {
    self.cancelled=YES;
    dispatch_async(_worker,^{[self tearDown];});
}
- (void)fail:(NSString *)reason {
    [self stop];
    dispatch_async(dispatch_get_main_queue(),^{ if (self.failure) self.failure(reason); });
}
- (void)runtimeError:(NSNotification *)notification {
    [self fail:L(@"カメラの接続を確認してください",@"Check your camera connection")];
}
- (void)start:(NSString *)uid {
    dispatch_async(_worker,^{
        if (self.cancelled) return;
        self->device=bridgeDevice();
        NSArray *sinks=cmioIDs(self->device,kCMIODevicePropertyStreams,kCMIODevicePropertyScopeOutput);
        CMIOStreamID stream=[sinks.firstObject unsignedIntValue];
        if (!self->device || !stream || CMIOStreamCopyBufferQueue(stream,queueChanged,NULL,&self->frames)
            || !self->frames || CMIODeviceStartStream(self->device,stream)) {
            [self fail:L(@"拡張を有効にして再試行してください",@"Enable the extension and try again")]; return;
        }
        self->sink=stream;
        AVCaptureDevice *camera=[AVCaptureDevice deviceWithUniqueID:uid];
        if (!camera || !videoDevices()[uid] || self.cancelled) { [self fail:L(@"カメラが未接続です",@"Camera disconnected")]; return; }
        AVCaptureSession *s=[AVCaptureSession new];
        NSError *error=nil;
        AVCaptureDeviceInput *input=[AVCaptureDeviceInput deviceInputWithDevice:camera error:&error];
        AVCaptureVideoDataOutput *out=[AVCaptureVideoDataOutput new];
        out.alwaysDiscardsLateVideoFrames=YES;
        out.videoSettings=@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA)};
        if (!input || ![s canAddInput:input]) { [self fail:error.localizedDescription ?: L(@"入力を開けません",@"Cannot open input")]; return; }
        [s addInput:input];
        if ([s canSetSessionPreset:AVCaptureSessionPreset1280x720]) s.sessionPreset=AVCaptureSessionPreset1280x720;
        if (![s canAddOutput:out] || CMVideoFormatDescriptionCreate(NULL,kCVPixelFormatType_32BGRA,CameraWidth,CameraHeight,NULL,&self->format)) {
            [self fail:L(@"映像形式に対応していません",@"Unsupported video format")]; return;
        }
        self->context=[CIContext contextWithOptions:nil];
        [s addOutput:out];
        self->output=out;
        self->session=s;
        [out setSampleBufferDelegate:self queue:self.worker];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(runtimeError:) name:AVCaptureSessionRuntimeErrorNotification object:s];
        if (!self.cancelled) [s startRunning];
        if (!s.running) [self fail:L(@"カメラを開始できません",@"Camera failed to start")];
    });
}
- (void)captureOutput:(AVCaptureOutput *)out didOutputSampleBuffer:(CMSampleBufferRef)sample fromConnection:(AVCaptureConnection *)connection {
    @autoreleasepool {
        if (self.cancelled || !frames || CMSimpleQueueGetCount(frames)>=CMSimpleQueueGetCapacity(frames)) return;
        uint64_t now=clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        if (now-last<30000000) return;
        last=now;
        CVPixelBufferRef image=CMSampleBufferGetImageBuffer(sample);
        if (!image) return;
        CVPixelBufferRef dest=scaledFrame(context,image);
        if (!dest) return;
        CMSampleTimingInfo timing={CMTimeMake(1,CameraFPS),CMClockGetTime(CMClockGetHostTimeClock()),kCMTimeInvalid};
        CMSampleBufferRef ready=NULL;
        if (!CMSampleBufferCreateReadyWithImageBuffer(NULL,dest,format,&timing,&ready)) {
            // The sink takes ownership of each successfully enqueued buffer.
            if (self.cancelled || CMSimpleQueueEnqueue(frames,ready)) CFRelease(ready);
        }
        CVPixelBufferRelease(dest);
    }
}
@end
