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

#ifndef _YCodeBuildIssueController_h_
#define _YCodeBuildIssueController_h_

#import "YCodeWindowController.h"

@interface YCodeBuildIssueController : NSObject
{
  YCodeWindowController *_owner; /* Non-retained back reference. */
  NSOutlineView *_issuesOutlineView;
  NSMutableArray *_issueGroups;
  NSMutableDictionary *_issueGroupsByPath;
  BOOL _updatingIssueOutline;
  NSMutableArray *_buildIssues;
  NSMutableString *_diagnosticOutput;
  NSMutableString *_diagnosticErrors;
  NSMutableArray *_buildDirectories;
  NSRegularExpression *_diagnosticPattern;
  NSRegularExpression *_toolDiagnosticPattern;
  NSRegularExpression *_directoryPattern;
  BOOL _collectingBuildIssues;
}

- (id) initWithOwner: (YCodeWindowController *)owner;
- (void) setup;
- (void) refreshFont;
- (void) reset;
- (void) beginBuild;
- (BOOL) hasIssues;
- (void) receive: (NSString *)text error: (BOOL)error;
- (void) applyColorToIssue: (NSDictionary *)issue;
- (void) issueColorsChanged: (NSNotification *)notification;
- (void) sizeIssuesColumn: (NSNotification *)notification;
- (void) consumeDiagnostics: (NSString *)output buffer: (NSMutableString *)buffer;
- (void) finishDiagnostics;
- (void) parseDiagnosticLine: (NSString *)line;
- (void) reloadIssueOutline;
- (NSInteger) outlineView: (NSOutlineView *)outlineView
    numberOfChildrenOfItem: (id)item;
- (id) outlineView: (NSOutlineView *)outlineView
            child: (NSInteger)index
           ofItem: (id)item;
- (BOOL) outlineView: (NSOutlineView *)outlineView isItemExpandable: (id)item;
- (id) outlineView: (NSOutlineView *)outlineView
    objectValueForTableColumn: (NSTableColumn *)column
                       byItem: (id)item;
- (CGFloat) outlineView: (NSOutlineView *)outlineView heightOfRowByItem: (id)item;
- (void) outlineViewItemDidExpand: (NSNotification *)notification;
- (void) outlineViewItemDidCollapse: (NSNotification *)notification;
- (void) outlineViewSelectionDidChange: (NSNotification *)notification;
- (NSString *) outlineView: (NSOutlineView *)outlineView
           toolTipForCell: (NSCell *)cell
                     rect: (NSRectPointer)rect
              tableColumn: (NSTableColumn *)column
                     item: (id)item
            mouseLocation: (NSPoint)point;
- (NSString *) tableView: (NSTableView *)tableView
         toolTipForCell: (NSCell *)cell
                   rect: (NSRectPointer)rect
            tableColumn: (NSTableColumn *)column
                    row: (NSInteger)row
          mouseLocation: (NSPoint)point;
- (void) openBuildIssue: (id)sender;
@end
#endif
