#import <AppKit/AppKit.h>

/**
 * Application delegate for the generated AppKit application. Shows the window
 * loaded from its interface resource and terminates after the last window
 * closes.
 */
@interface AppController : NSObject
{
  IBOutlet NSWindow *window;
}

/**
 * Centers and shows the template application's window after the interface has
 * loaded.
 */
- (void) applicationDidFinishLaunching: (NSNotification *)notification;

/**
 * Returns YES so closing the last application window terminates the generated
 * application.
 */
- (BOOL) applicationShouldTerminateAfterLastWindowClosed:
    (NSApplication *)application;
@end
