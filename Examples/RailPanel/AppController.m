#import "AppController.h"
#import "RPBoardView.h"
#import "RPSimulation.h"
@implementation AppController
- (void) applicationDidFinishLaunching: (NSNotification *)notification
{
  NSMenu *menu = [[NSMenu alloc] initWithTitle: @"RailPanel"];
  NSButton *resetButton;
  [menu addItemWithTitle: @"Quit RailPanel"
                  action: @selector (terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: menu];
  [menu release];
  simulation = [RPSimulation new];
  window = [[NSWindow alloc]
      initWithContentRect: NSMakeRect (0, 0, 900, 480)
                styleMask: NSTitledWindowMask | NSClosableWindowMask
                          | NSMiniaturizableWindowMask
                  backing: NSBackingStoreBuffered
                    defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setTitle: @"RailPanel — Dispatch simulation v0.1"];
  board = [[RPBoardView alloc] initWithFrame: NSMakeRect (0, 90, 900, 390)
                                  simulation: simulation
                                  controller: self];
  [[window contentView] addSubview: board];
  pauseButton = [[NSButton alloc] initWithFrame: NSMakeRect (24, 48, 110, 30)];
  [pauseButton setTitle: @"Pause"];
  [pauseButton setTarget: self];
  [pauseButton setAction: @selector (togglePause:)];
  [[window contentView] addSubview: pauseButton];
  resetButton = [[NSButton alloc] initWithFrame: NSMakeRect (144, 48, 110, 30)];
  [resetButton setTitle: @"Reset"];
  [resetButton setTarget: self];
  [resetButton setAction: @selector (reset:)];
  [[window contentView] addSubview: resetButton];
  [resetButton release];
  statusLabel =
      [[NSTextField alloc] initWithFrame: NSMakeRect (24, 12, 850, 26)];
  [statusLabel setEditable: NO];
  [statusLabel setSelectable: NO];
  [statusLabel setBezeled: NO];
  [statusLabel setDrawsBackground: NO];
  [statusLabel setStringValue: [simulation status]];
  [[window contentView] addSubview: statusLabel];
  timer = [[NSTimer scheduledTimerWithTimeInterval: 0.1
                                            target: self
                                          selector: @selector (tick:)
                                          userInfo: nil
                                           repeats: YES] retain];
  [window center];
  [window makeKeyAndOrderFront: self];
}

- (void) tick: (NSTimer *)sender
{
  [simulation step];
  if (noticeTicks > 0)
    noticeTicks--;
  else
    [statusLabel setStringValue: [simulation status]];
  [board setNeedsDisplay: YES];
}

- (void) toggleTurnout: (id)sender
{
  if (![simulation toggleTurnout])
    {
      [statusLabel setStringValue:
                       @"Route change rejected — a train occupies a turnout."];
      noticeTicks = 25;
    }
  else
    {
      noticeTicks = 0;
      [statusLabel setStringValue: [simulation status]];
    }
  [board setNeedsDisplay: YES];
}

- (void) togglePause: (id)sender
{
  [simulation setPaused: ![simulation paused]];
  [pauseButton setTitle: [simulation paused] ? @"Resume" : @"Pause"];
  noticeTicks = 0;
  [statusLabel setStringValue: [simulation status]];
}

- (void) reset: (id)sender
{
  [simulation reset];
  noticeTicks = 0;
  [pauseButton setTitle: @"Pause"];
  [statusLabel setStringValue: [simulation status]];
  [board setNeedsDisplay: YES];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed:
    (NSApplication *)application
{
  return YES;
}

- (void) applicationWillTerminate: (NSNotification *)notification
{
  [timer invalidate];
}

- (void) dealloc
{
  [timer invalidate];
  [timer release];
  [board release];
  [statusLabel release];
  [pauseButton release];
  [window release];
  [simulation release];
  [super dealloc];
}

@end
