#import "RPSimulation.h"

@implementation RPSimulation
- (id) init
{
  self = [super init];
  if (self)
    [self reset];
  return self;
}

- (void) reset
{
  segments[0] = RPWestApproach;
  segments[1] = RPEastApproach;
  ticks[0] = ticks[1] = 0;
  sidingSelected = NO;
  paused = NO;
}

- (BOOL) sidingSelected
{
  return sidingSelected;
}

- (BOOL) paused
{
  return paused;
}

- (void) setPaused: (BOOL)value
{
  paused = value;
}

- (RPSegment) segmentForTrain: (unsigned int)train
{
  NSParameterAssert (train < 2);
  return segments[train];
}

- (double) progressForTrain: (unsigned int)train
{
  NSParameterAssert (train < 2);
  return ticks[train] / 20.0;
}

- (BOOL) turnoutOccupied
{
  return segments[0] == RPWestTurnout || segments[1] == RPWestTurnout
         || segments[0] == RPEastTurnout || segments[1] == RPEastTurnout;
}

- (BOOL) toggleTurnout
{
  if ([self turnoutOccupied])
    return NO;
  sidingSelected = !sidingSelected;
  return YES;
}

- (BOOL) complete
{
  return segments[0] == RPEastStation && segments[1] == RPWestStation;
}

- (void) step
{
  unsigned int i;
  if (paused)
    return;
  for (i = 0; i < 2; i++)
    {
      RPSegment next = segments[i];
      if (segments[i] == RPWestStation || segments[i] == RPEastStation)
        continue;
      if (ticks[i] < 20)
        {
          ticks[i]++;
          continue;
        }
      /* Dispatch interlock: the eastbound must clear the west approach
         into the siding before the westbound gets the single-track main.
         Each transition additionally acquires an unoccupied block. */
      if (i == 0)
        {
          switch (segments[i])
            {
            case RPWestApproach:
              if (sidingSelected)
                next = RPWestTurnout;
              break;
            case RPWestTurnout:
              next = RPSiding;
              break;
            case RPSiding:
              if (segments[1] == RPWestApproach
                  || segments[1] == RPWestStation)
                next = RPEastTurnout;
              break;
            case RPEastTurnout:
              next = RPEastApproach;
              break;
            case RPEastApproach:
              next = RPEastStation;
              break;
            default:
              break;
            }
        }
      else
        {
          switch (segments[i])
            {
            case RPEastApproach:
              if (segments[0] == RPSiding)
                next = RPEastTurnout;
              break;
            case RPEastTurnout:
              next = RPMain;
              break;
            case RPMain:
              next = RPWestTurnout;
              break;
            case RPWestTurnout:
              next = RPWestApproach;
              break;
            case RPWestApproach:
              next = RPWestStation;
              break;
            default:
              break;
            }
        }
      if (next != segments[i] && next != segments[1 - i])
        {
          segments[i] = next;
          ticks[i] = 0;
        }
    }
}

- (NSString *) status
{
  if (paused)
    return @"Paused — Resume continues from this position.";
  if ([self complete])
    return @"Meet complete — both trains have reached their destinations.";
  if (segments[0] == RPWestApproach && ticks[0] == 20 && !sidingSelected)
    return @"Eastbound waits: select the siding to clear a path for Westbound.";
  if (segments[0] == RPSiding && ticks[0] == 20
      && segments[1] != RPWestApproach && segments[1] != RPWestStation)
    return @"Eastbound waits in siding while Westbound clears the main.";
  if (segments[1] == RPEastApproach && ticks[1] == 20)
    return @"Westbound waits until Eastbound is safely inside the siding.";
  return @"Trains moving — occupied blocks are protected by the interlock.";
}

@end
