#import <AppKit/AppKit.h>
#import "AppController.h"
int
main (int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  AppController *controller = [AppController new];
  [NSApplication sharedApplication];
  [NSApp setDelegate: controller];
  [NSApp run];
  [NSApp setDelegate: nil];
  [controller release];
  [pool drain];
  return 0;
}
