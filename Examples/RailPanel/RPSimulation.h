/* RailPanel — a self-contained dispatch simulation. */
#import <Foundation/Foundation.h>

typedef enum
{
  RPWestApproach,
  RPWestTurnout,
  RPMain,
  RPSiding,
  RPEastTurnout,
  RPEastApproach,
  RPWestStation,
  RPEastStation
} RPSegment;

@interface RPSimulation : NSObject
{
  RPSegment segments[2];
  unsigned int ticks[2];
  BOOL sidingSelected;
  BOOL paused;
}

- (void) reset;
/* One step is 0.1 simulated seconds; each block takes 20 steps. */
- (void) step;
- (BOOL) toggleTurnout;
- (BOOL) sidingSelected;
- (BOOL) turnoutOccupied;
- (BOOL) paused;
- (void) setPaused: (BOOL)value;
- (RPSegment) segmentForTrain: (unsigned int)train;
- (double) progressForTrain: (unsigned int)train;
- (BOOL) complete;
- (NSString *) status;
@end
