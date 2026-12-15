#import <GSWeb/GSWeb.h>

/** Direct-action entry point for the generated GSWeb application. */
@interface DirectAction : GSWDirectAction
/** Returns the initial page for the default direct action. */
- (id<GSWActionResults>) defaultAction;
@end
