#import <WebObjects/WebObjects.h>

int
main (int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSDictionary *defaults =
      [[[NSBundle mainBundle] infoDictionary] objectForKey: @"defaults"];
  if (defaults)
    [[NSUserDefaults standardUserDefaults] registerDefaults: defaults];
  int result = WOApplicationMain (@"Application", argc, argv);
  [pool drain];
  return result;
}
