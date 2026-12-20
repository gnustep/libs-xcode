/*
   Project: Ycode

   Copyright (C) 2025 Free Software Foundation

   Author: Gregory Casamento

   Created: 2025-01-15

   This application is free software; you can redistribute it and/or
   modify it under the terms of the GNU General Public
   License as published by the Free Software Foundation; either
   version 3 of the License, or (at your option) any later version.

   This application is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   General Public License for more details.

   You should have received a copy of the GNU General Public
   License along with this application; if not, see
   <https://www.gnu.org/licenses/>.
*/

#ifndef _YCodeDebugController_h_
#define _YCodeDebugController_h_

#import "YCodeWindowController.h"

@interface YCodeDebugController : NSObject
{
  YCodeWindowController *_owner; /* Non-retained back reference. */
  NSTextView *_debuggerTextView;
  NSTextField *_debuggerCommandField;
  NSString *_lastDebuggerActivity;
  NSView *_debuggerControls;
  YCodeVariablesView *_debuggerVariablesView;
}

- (id) initWithOwner: (YCodeWindowController *)owner;
- (void) setup;
- (NSTextView *) textView;
- (void) updateDebuggerViews;
- (void) debuggerDidChange: (NSNotification *)notification;
- (void) buildSystem: (id)buildSystem
    didReceiveDebuggerOutput: (NSString *)output;
- (BOOL) validateDebuggerAction: (SEL)action tag: (NSInteger)tag;
- (IBAction) debugProject: (id)sender;
- (IBAction) debugAction: (id)sender;
- (IBAction) debugConsoleCommand: (id)sender;
- (IBAction) toggleBreakpoint: (id)sender;
- (void) buildSystem: (id)buildSystem
      stoppedAtFile: (NSString *)file
               line: (NSUInteger)line;
@end
#endif
