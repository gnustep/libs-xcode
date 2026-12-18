#import "DirectAction.h"

@implementation DirectAction
- (id<GSWActionResults>) defaultAction
{
  return [self pageWithName: @"Main"];
}

@end
