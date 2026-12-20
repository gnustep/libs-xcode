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

#ifndef _YCodeTestController_h_
#define _YCodeTestController_h_

#import "YCodeWindowController.h"

@interface YCodeTestController : NSObject
{
  YCodeWindowController *_owner; /* Non-retained back reference. */
  NSTableView *_testResultsTable;
  NSTextField *_testStatus;
  NSMutableArray *_testResults;
  NSMutableString *_testOutput;
  NSMutableString *_testErrors;
  BOOL _collectingTests;
}

- (id) initWithOwner: (YCodeWindowController *)owner;
- (void) installTable: (NSTableView *)table status: (NSTextField *)status;
- (void) reset;
- (void) tableViewSelectionDidChange: (NSNotification *)notification;
- (NSInteger) numberOfRowsInTableView: (NSTableView *)tableView;
- (id) tableView: (NSTableView *)tableView
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row;
- (NSString *) tableView: (NSTableView *)tableView
         toolTipForCell: (NSCell *)cell
                   rect: (NSRectPointer)rect
            tableColumn: (NSTableColumn *)column
                    row: (NSInteger)row
          mouseLocation: (NSPoint)point;
- (void) cancel;
- (void) receive: (NSString *)text error: (BOOL)error;
- (void) tableView: (NSTableView *)tableView
    willDisplayCell: (id)cell
     forTableColumn: (NSTableColumn *)column
                row: (NSInteger)row;
- (void) openTestResult: (id)sender;
- (IBAction) testProject: (id)sender;
- (void) buildSystemDidStartTests: (id)buildSystem;
- (void) consumeTestOutput: (NSString *)output buffer: (NSMutableString *)buffer;
- (void) buildSystemDidFinishTests: (id)buildSystem success: (BOOL)success;
@end
#endif
