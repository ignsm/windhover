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
                             NSArray<NSValue *> *pointSizes, BOOL hiDPI) {
    if (!wh_virtual_displays_available() || pointSizes.count == 0) return nil;
    unsigned int scale = hiDPI ? 2 : 1;
    NSSize largest = pointSizes.firstObject.sizeValue;
    NSMutableArray *modes = [NSMutableArray array];
    for (NSValue *value in pointSizes) {
        NSSize size = value.sizeValue;
        if (size.width > largest.width) largest = size;
        id mode = [[systemClass(@"DisplayMode") alloc] initWithWidth:(NSUInteger)size.width
                                                              height:(NSUInteger)size.height
                                                         refreshRate:60];
        if (mode == nil) return nil;
        [modes addObject:mode];
    }
    WHVirtualDisplayDescriptor *descriptor = [[systemClass(@"DisplayDescriptor") alloc] init];
    [descriptor setDispatchQueue:dispatch_get_main_queue()];
    descriptor.name = name;
    descriptor.maxPixelsWide = (unsigned int)largest.width * scale;
    descriptor.maxPixelsHigh = (unsigned int)largest.height * scale;
    descriptor.sizeInMillimeters = CGSizeMake(largest.width * 25.4 / 110.0, largest.height * 25.4 / 110.0);
    descriptor.vendorID = vendorID;
    descriptor.productID = 1;
    descriptor.serialNum = serial;

    WHVirtualDisplay *display = [[systemClass(@"Display") alloc] initWithDescriptor:descriptor];
    if (display == nil) return nil;
    WHVirtualDisplaySettings *settings = [[systemClass(@"DisplaySettings") alloc] init];
    settings.hiDPI = hiDPI ? 1 : 0;
    settings.modes = modes;
    return [display applySettings:settings] ? display : nil;
}

unsigned int wh_virtual_display_id(id display) {
    return [(WHVirtualDisplay *)display displayID];
}
