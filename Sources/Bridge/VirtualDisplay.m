#import "VirtualDisplay.h"
#import <CoreGraphics/CoreGraphics.h>

@interface WHVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(CGFloat)refreshRate;
@end

@interface WHVirtualDisplaySettings : NSObject
@property(nonatomic) unsigned int hiDPI;
@property(retain, nonatomic) NSArray *modes;
@end

@interface WHVirtualDisplayDescriptor : NSObject
@property(retain, nonatomic) NSString *name;
@property(nonatomic) unsigned int maxPixelsWide;
@property(nonatomic) unsigned int maxPixelsHigh;
@property(nonatomic) CGSize sizeInMillimeters;
@property(nonatomic) unsigned int vendorID;
@property(nonatomic) unsigned int productID;
@property(nonatomic) unsigned int serialNum;
- (void)setDispatchQueue:(dispatch_queue_t)queue;
@end

@interface WHVirtualDisplay : NSObject
@property(readonly, nonatomic) unsigned int displayID;
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@end

static Class systemClass(NSString *name) {
    return NSClassFromString([@"CGVirtual" stringByAppendingString:name]);
}

BOOL wh_virtual_displays_available(void) {
    Class display = systemClass(@"Display");
    Class descriptor = systemClass(@"DisplayDescriptor");
    Class settings = systemClass(@"DisplaySettings");
    Class mode = systemClass(@"DisplayMode");
    return [display instancesRespondToSelector:@selector(initWithDescriptor:)]
        && [display instancesRespondToSelector:@selector(applySettings:)]
        && [display instancesRespondToSelector:@selector(displayID)]
        && [descriptor instancesRespondToSelector:@selector(setDispatchQueue:)]
        && [descriptor instancesRespondToSelector:@selector(setMaxPixelsWide:)]
        && [descriptor instancesRespondToSelector:@selector(setSizeInMillimeters:)]
        && [settings instancesRespondToSelector:@selector(setModes:)]
        && [settings instancesRespondToSelector:@selector(setHiDPI:)]
        && [mode instancesRespondToSelector:@selector(initWithWidth:height:refreshRate:)];
}

id wh_virtual_display_create(NSString *name, unsigned int vendorID, unsigned int serial,
                             unsigned int pointsWide, unsigned int pointsHigh, BOOL hiDPI) {
    if (!wh_virtual_displays_available()) return nil;
    unsigned int scale = hiDPI ? 2 : 1;
    WHVirtualDisplayDescriptor *descriptor = [[systemClass(@"DisplayDescriptor") alloc] init];
    [descriptor setDispatchQueue:dispatch_get_main_queue()];
    descriptor.name = name;
    descriptor.maxPixelsWide = pointsWide * scale;
    descriptor.maxPixelsHigh = pointsHigh * scale;
    descriptor.sizeInMillimeters = CGSizeMake(pointsWide * 25.4 / 110.0, pointsHigh * 25.4 / 110.0);
    descriptor.vendorID = vendorID;
    descriptor.productID = 1;
    descriptor.serialNum = serial;

    WHVirtualDisplay *display = [[systemClass(@"Display") alloc] initWithDescriptor:descriptor];
    if (display == nil) return nil;
    WHVirtualDisplaySettings *settings = [[systemClass(@"DisplaySettings") alloc] init];
    settings.hiDPI = hiDPI ? 1 : 0;
    WHVirtualDisplayMode *mode = [[systemClass(@"DisplayMode") alloc] initWithWidth:pointsWide
                                                                             height:pointsHigh
                                                                        refreshRate:60];
    if (mode == nil) return nil;
    settings.modes = @[mode];
    return [display applySettings:settings] ? display : nil;
}

unsigned int wh_virtual_display_id(id display) {
    return [(WHVirtualDisplay *)display displayID];
}
