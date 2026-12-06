#import "RPBoardView.h"
#import "RPSimulation.h"
#import "AppController.h"

static void
RPLine (NSPoint a, NSPoint b, NSColor *color, float width)
{
  NSBezierPath *path = [NSBezierPath bezierPath];
  [color set];
  [path setLineWidth: width];
  [path moveToPoint: a];
  [path lineToPoint: b];
  [path stroke];
}
static void
RPText (NSString *text, float x, float y, float size, NSColor *color)
{
  NSDictionary *attributes = [NSDictionary
      dictionaryWithObjectsAndKeys: [NSFont boldSystemFontOfSize: size],
                                   NSFontAttributeName, color,
                                   NSForegroundColorAttributeName, nil];
  [text drawAtPoint: NSMakePoint (x, y) withAttributes: attributes];
}
static NSPoint
RPPosition (RPSegment segment, double p, unsigned int train)
{
  double x = 100, y = 190;
  if (train == 1)
    p = 1 - p;
  switch (segment)
    {
    case RPWestApproach:
      x = 100 + 160 * p;
      break;
    case RPWestTurnout:
      x = 260 + 70 * p;
      if (train == 0)
        y += 80 * p;
      break;
    case RPMain:
      x = 330 + 240 * p;
      break;
    case RPSiding:
      x = 330 + 240 * p;
      y = 270;
      break;
    case RPEastTurnout:
      x = 570 + 70 * p;
      if (train == 0)
        y += 80 * (1 - p);
      break;
    case RPEastApproach:
      x = 640 + 160 * p;
      break;
    case RPWestStation:
      x = 100;
      break;
    case RPEastStation:
      x = 800;
      break;
    }
  return NSMakePoint (x, y);
}
@implementation RPBoardView
- (id) initWithFrame: (NSRect)frame
         simulation: (RPSimulation *)model
         controller: (id)target
{
  self = [super initWithFrame: frame];
  if (self)
    {
      simulation = [model retain];
      controller = target;
    }
  return self;
}

- (void) dealloc
{
  [simulation release];
  [super dealloc];
}

- (void) drawRect: (NSRect)dirty
{
  NSColor *white = [NSColor whiteColor];
  NSColor *muted = [NSColor colorWithCalibratedWhite: 0.65 alpha: 1];
  NSColor *rail = [NSColor colorWithCalibratedWhite: 0.35 alpha: 1];
  NSColor *route = [NSColor colorWithCalibratedRed: 1
                                             green: 0.72
                                              blue: 0.25
                                             alpha: 1];
  unsigned int i;
  [[NSColor colorWithCalibratedRed: 0.07 green: 0.11 blue: 0.15 alpha: 1] set];
  NSRectFill ([self bounds]);
  RPText (@"RAILPANEL", 24, 340, 25, white);
  RPText (@"01 / SINGLE-TRACK MEET     •     LOCAL SIMULATION", 24, 316, 12,
          muted);
  RPLine (NSMakePoint (100, 190), NSMakePoint (800, 190), rail, 7);
  RPLine (NSMakePoint (260, 190), NSMakePoint (330, 270), rail, 7);
  RPLine (NSMakePoint (330, 270), NSMakePoint (570, 270), rail, 7);
  RPLine (NSMakePoint (570, 270), NSMakePoint (640, 190), rail, 7);
  if ([simulation sidingSelected])
    {
      RPLine (NSMakePoint (260, 190), NSMakePoint (330, 270), route, 3);
      RPLine (NSMakePoint (330, 270), NSMakePoint (570, 270), route, 3);
      RPLine (NSMakePoint (570, 270), NSMakePoint (640, 190), route, 3);
    }
  else
    RPLine (NSMakePoint (260, 190), NSMakePoint (640, 190), route, 3);
  RPText (@"PASSING SIDING", 390, 289, 12, muted);
  RPText (@"MAIN", 430, 164, 12, muted);
  RPText (@"WEST STATION", 48, 130, 13, white);
  RPText (@"EAST STATION", 742, 130, 13, white);
  [route set];
  [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect (247, 177, 26, 26)]
      stroke];
  RPText (@"CLICK TURNOUT", 200, 103, 12, route);
  RPText ([simulation sidingSelected] ? @"ROUTE: SIDING" : @"ROUTE: MAIN", 24,
          54, 15, route);
  RPText (
      @"Eastbound takes siding • Westbound uses main • Exit switches are automatic",
      24, 29, 13, muted);
  for (i = 0; i < 2; i++)
    {
      NSPoint p = RPPosition ([simulation segmentForTrain: i],
                              [simulation progressForTrain: i], i);
      NSColor *color = i == 0 ? [NSColor cyanColor]
                              : [NSColor colorWithCalibratedRed: 1
                                                          green: 0.4
                                                           blue: 0.4
                                                          alpha: 1];
      [color set];
      NSRectFill (NSMakeRect (p.x - 15, p.y - 9, 30, 18));
      RPText (i == 0 ? @"E →" : @"← W", p.x - 14, p.y + 15, 13, color);
    }
}

- (void) mouseDown: (NSEvent *)event
{
  NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
  if (NSPointInRect (point, NSMakeRect (232, 162, 56, 56)))
    [controller toggleTurnout: self];
}

@end
