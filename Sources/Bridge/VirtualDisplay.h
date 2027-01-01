#ifndef VIRTUAL_DISPLAY_H
#define VIRTUAL_DISPLAY_H

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

BOOL wh_virtual_displays_available(void);

id _Nullable wh_virtual_display_create(NSString *name, unsigned int vendorID, unsigned int serial,
                                       NSArray<NSValue *> *pointSizes, BOOL hiDPI);

unsigned int wh_virtual_display_id(id display);

NS_ASSUME_NONNULL_END

#endif
