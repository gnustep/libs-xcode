#import <Foundation/Foundation.h>

int
main (void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSLog (@"Hello from __PRODUCT_NAME__");
  [pool drain];
  return 0;
}
