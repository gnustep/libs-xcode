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

#ifndef _YCodeSearchController_h_
#define _YCodeSearchController_h_

#import "YCodeWindowController.h"

@interface YCodeSearchController : NSObject
{
  YCodeWindowController *_owner; /* Non-retained back reference. */
  NSSearchField *_projectSearchField;
  NSTableView *_searchResultsTable;
  NSTextField *_searchStatus;
  NSMutableArray *_searchResults;
}

- (id) initWithOwner: (YCodeWindowController *)owner;
- (void) installTable: (NSTableView *)table
              status: (NSTextField *)status
               field: (NSSearchField *)field;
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
- (BOOL) isInstalled;
- (NSArray *) projectSearchPaths;
- (IBAction) searchProject: (id)sender;
- (void) openSearchResult: (id)sender;
@end
#endif
