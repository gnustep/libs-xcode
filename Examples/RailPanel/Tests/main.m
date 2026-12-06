#import "../RPSimulation.h"
#include <stdio.h>
#include <stdlib.h>
static void
check (BOOL value, const char *message)
{
  if (!value)
    {
      fprintf (stderr, "FAIL: %s\n", message);
      exit (1);
    }
}
static void
advance (RPSimulation *model, unsigned int count)
{
  unsigned int i;
  for (i = 0; i < count; i++)
    {
      [model step];
      check ([model segmentForTrain: 0] != [model segmentForTrain: 1],
             "exclusive block occupancy");
    }
}
int
main (void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  RPSimulation *model = [RPSimulation new];
  RPSimulation *fresh = [RPSimulation new];
  unsigned int i, j;
  advance (model, 500);
  check (![model complete], "default does not complete");
  check ([model segmentForTrain: 0] == RPWestApproach,
         "eastbound waits at entry");
  check ([model segmentForTrain: 1] == RPEastApproach, "westbound held clear");
  check ([[model status] rangeOfString: @"select the siding"].location
             != NSNotFound,
         "waiting explanation");
  check ([model toggleTurnout], "idle turnout accepts change");
  advance (model, 1);
  check ([model turnoutOccupied], "eastbound enters turnout");
  check (![model toggleTurnout] && [model sidingSelected],
         "occupied turnout rejects change");
  [model setPaused: YES];
  advance (model, 100);
  check ([model progressForTrain: 0] == 0, "pause holds progress");
  [model setPaused: NO];
  advance (model, 500);
  check ([model complete], "successful meet after waiting");
  [model reset];
  check (![model paused] && ![model sidingSelected], "reset controls");
  for (i = 0; i < 500; i++)
    {
      if (i == 30)
        {
          [model toggleTurnout];
          [fresh toggleTurnout];
        }
      for (j = 0; j < 2; j++)
        {
          check ([model segmentForTrain: j] == [fresh segmentForTrain: j],
                 "reset matches fresh segment");
          check ([model progressForTrain: j] == [fresh progressForTrain: j],
                 "reset matches fresh progress");
        }
      check ([[model status] isEqual: [fresh status]],
             "reset matches fresh status");
      advance (model, 1);
      advance (fresh, 1);
    }
  check ([model complete], "replayed meet completes");
  /* Repeated clicks must never redirect an occupied turnout or collide. */
  [model reset];
  for (i = 0; i < 1000; i++)
    {
      BOOL locked = [model turnoutOccupied];
      BOOL selected = [model sidingSelected];
      BOOL accepted = [model toggleTurnout];
      check (accepted == !locked, "all occupied turnouts lock");
      if (locked)
        check (selected == [model sidingSelected],
               "locked selection preserved");
      advance (model, 1);
    }
  check ([model complete], "repeated route clicks still complete");
  [model setPaused: YES];
  [model reset];
  check (![model paused] && ![model sidingSelected] &&
             [model progressForTrain: 0] == 0,
         "reset after pause");
  puts (
      "PASS: waiting, meet, turnout interlock, pause, deterministic reset, occupancy stress");
  [fresh release];
  [model release];
  [pool drain];
  return 0;
}
