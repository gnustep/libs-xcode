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

#import <AppKit/AppKit.h>

@interface AppController : NSObject
{
  IBOutlet NSWindow *window;
  IBOutlet NSTextField *statusLabel;
  int counter;
}

- (IBAction) incrementCounter: (id)sender;
- (void) applicationDidFinishLaunching: (NSNotification *)notification;
- (BOOL) applicationShouldTerminateAfterLastWindowClosed:
    (NSApplication *)application;
@end
