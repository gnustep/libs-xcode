#import <AppKit/AppKit.h>
@class RPSimulation;
@interface RPBoardView : NSView
{
  RPSimulation *simulation;
  id controller;
}

- (id) initWithFrame: (NSRect)frame
         simulation: (RPSimulation *)model
         controller: (id)target;
@end
