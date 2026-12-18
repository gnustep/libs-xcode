#import <GSWeb/GSWeb.h>

/** Initial page served by the generated GSWeb application. */
@interface Main : GSWComponent
/** Returns the greeting displayed by the page's dynamic string element. */
- (NSString *) greeting;
@end
