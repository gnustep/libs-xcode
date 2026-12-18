#import <WebObjects/WebObjects.h>

/** Initial page served by the generated GSWeb (WebObjects compatibility) application. */
@interface Main : WOComponent
/** Returns the greeting displayed by the page's dynamic string element. */
- (NSString *) greeting;
@end
