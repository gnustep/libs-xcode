#import <WebObjects/WebObjects.h>

/** Direct-action entry point for the generated GSWeb (WebObjects compatibility) application. */
@interface DirectAction : WODirectAction
/** Returns the initial page for the default direct action. */
- (id<WOActionResults>) defaultAction;
@end
