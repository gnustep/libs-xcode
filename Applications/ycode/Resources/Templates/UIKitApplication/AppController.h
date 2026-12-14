#import <UIKit/UIKit.h>

/**
 * Application delegate for the generated UIKit application. Creates the
 * initial window and root view controller.
 */
@interface AppController : NSObject <UIApplicationDelegate>
{
  UIWindow *window;
}

/**
 * Creates the template application's window and initial interface, returning
 * YES after launch setup.
 */
- (BOOL) application: (UIApplication *)application
    didFinishLaunchingWithOptions: (NSDictionary *)options;

@end
