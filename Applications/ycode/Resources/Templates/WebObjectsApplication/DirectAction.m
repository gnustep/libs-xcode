#import "DirectAction.h"

@implementation DirectAction
- (id<WOActionResults>) defaultAction
{
  return [self pageWithName: @"Main"];
}

@end
