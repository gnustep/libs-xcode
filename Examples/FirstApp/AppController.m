/*
   FirstApp - Ycode quickstart example.

   Copyright (C) 2026 Free Software Foundation

   This application is free software; you can redistribute it and/or
   modify it under the terms of the GNU General Public License as published
   by the Free Software Foundation; either version 3 of the License, or
   (at your option) any later version.

   This application is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
   General Public License for more details.

   See ../../Applications/ycode/COPYING or <https://www.gnu.org/licenses/>.
*/

#import "AppController.h"

@implementation AppController

- (void) applicationDidFinishLaunching: (NSNotification *)notification
{
  [window center];
  [window makeKeyAndOrderFront: self];
}

- (IBAction) incrementCounter: (id)sender
{
  int count;

  counter++;
  count = counter;
  // BREAKPOINT: select the next line; inspect the local variable count.
  [statusLabel
      setStringValue: [NSString stringWithFormat: @"Button clicks: %d", count]];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed:
    (NSApplication *)application
{
  return YES;
}

@end
