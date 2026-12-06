#import <AppKit/AppKit.h>
@class RPSimulation, RPBoardView;
@interface AppController : NSObject
{
  NSWindow *window;
  RPSimulation *simulation;
  RPBoardView *board;
  NSTextField *statusLabel;
  NSButton *pauseButton;
  NSTimer *timer;
  unsigned int noticeTicks;
}

- (void) applicationDidFinishLaunching: (NSNotification *)notification;
- (BOOL) applicationShouldTerminateAfterLastWindowClosed:
    (NSApplication *)application;
- (void) toggleTurnout: (id)sender;
- (void) togglePause: (id)sender;
- (void) reset: (id)sender;
- (void) tick: (NSTimer *)sender;
@end
