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

#import "YCodeSearchController.h"
#import "YCodeWindowControllerPrivate.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeProject.h"
#import "YCodeProjectNavigatorController.h"
#import "YCodeProjectNavigatorItem.h"

@implementation YCodeSearchController

- (id) initWithOwner: (YCodeWindowController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (void) dealloc
{
  [_searchResultsTable setDataSource: nil];
  [_searchResultsTable setDelegate: nil];
  RELEASE (_searchResults);
  [super dealloc];
}

- (void) installTable: (NSTableView *)table
              status: (NSTextField *)status
               field: (NSSearchField *)field
{
  _projectSearchField = field;
  _searchResults = [NSMutableArray new];
  _searchResultsTable = table;
  _searchStatus = status;
  [table setDataSource: (id)self];
  [table setDelegate: (id)self];
}

- (void) reset
{
  [_searchResults removeAllObjects];
  [_searchResultsTable reloadData];
  [_projectSearchField setStringValue: @""];
  [_searchStatus setStringValue: @"Enter text and press Return."];
}

- (void) tableViewSelectionDidChange: (NSNotification *)notification
{
  if ([notification object] == _searchResultsTable)
    [self openSearchResult: nil];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tableView
{
  return [_searchResults count];
}

- (id) tableView: (NSTableView *)tableView
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row
{
  NSArray *results = _searchResults;
  if (row < 0 || row >= (NSInteger)[results count])
    return nil;
  return [[results objectAtIndex: row] objectForKey: @"display"];
}

- (NSString *) tableView: (NSTableView *)tableView
         toolTipForCell: (NSCell *)cell
                   rect: (NSRectPointer)rect
            tableColumn: (NSTableColumn *)column
                    row: (NSInteger)row
          mouseLocation: (NSPoint)point
{
  return [self tableView: tableView objectValueForTableColumn: column row: row];
}

- (BOOL) isInstalled
{
  return _searchResults != nil;
}

- (NSArray *) projectSearchPaths
{
  [[_owner navigatorController] reloadProjectTree];
  NSMutableArray *pending =
      [NSMutableArray arrayWithArray: [[_owner navigatorController] rootItems]];
  NSMutableSet *paths = [NSMutableSet set];
  while ([pending count])
    {
      YCodeProjectNavigatorItem *item =
          [[[pending lastObject] retain] autorelease];
      [pending removeLastObject];
      [pending addObjectsFromArray: [item children]];
      NSString *path =
          [[_owner navigatorController] resolvedFilePathForNavigatorItem: item];
      if (path)
        {
          BOOL directory = NO;
          if ([[NSFileManager defaultManager] fileExistsAtPath: path
                                                   isDirectory: &directory]
              && directory)
            {
              NSDirectoryEnumerator *files =
                  [[NSFileManager defaultManager] enumeratorAtPath: path];
              NSString *relative;
              while ((relative = [files nextObject]) != nil)
                {
                  NSString *child =
                      [path stringByAppendingPathComponent: relative];
                  BOOL childDirectory = NO;
                  if ([[NSFileManager defaultManager]
                          fileExistsAtPath: child
                               isDirectory: &childDirectory]
                      && !childDirectory)
                    [paths addObject: child];
                }
            }
          else
            [paths addObject: path];
        }
    }
  return [[paths allObjects] sortedArrayUsingSelector: @selector (compare:)];
}

- (IBAction) searchProject: (id)sender
{
  [_searchResultsTable deselectAll: nil];
  [_searchResults removeAllObjects];
  NSString *query = [_projectSearchField stringValue];
  if ([query length] && [_owner project])
    {
      NSEnumerator *enumerator = [[self projectSearchPaths] objectEnumerator];
      NSString *path;
      while ((path = [enumerator nextObject]) != nil)
        {
          NSString *text = nil;
          NSEnumerator *documents =
              [[[_owner editorController] openDocuments] objectEnumerator];
          YCodeEditorDocument *document;
          while ((document = [documents nextObject]) != nil)
            if ([[document filePath] isEqual: path]
                && ![document isImageDocument])
              text = [document content];
          NSStringEncoding encoding;
          if (!text)
            text = [NSString stringWithContentsOfFile: path
                                         usedEncoding: &encoding
                                                error: NULL];
          if (!text ||
              [text
                  rangeOfString: [NSString stringWithFormat: @"%C", (unichar)0]]
                      .location
                  != NSNotFound)
            continue;
          NSString *displayPath = path;
          NSString *prefix = [[[_owner project] projectDirectoryPath]
              stringByAppendingString: @"/"];
          if ([path hasPrefix: prefix])
            displayPath = [path substringFromIndex: [prefix length]];
          NSUInteger offset = 0, line = 1;
          while (offset < [text length])
            {
              NSUInteger end, contentsEnd;
              [text getLineStart: NULL
                             end: &end
                     contentsEnd: &contentsEnd
                        forRange: NSMakeRange (offset, 0)];
              NSRange remaining = NSMakeRange (offset, contentsEnd - offset);
              while (remaining.length)
                {
                  NSRange match = [text rangeOfString: query
                                              options: NSCaseInsensitiveSearch
                                                range: remaining];
                  if (match.location == NSNotFound)
                    break;
                  [_searchResults
                      addObject: [NSDictionary
                                    dictionaryWithObjectsAndKeys:
                                        path, @"path",
                                        [NSValue valueWithRange: match],
                                        @"range",
                                        [NSString
                                            stringWithFormat:
                                                @"%@:%lu\n%@", displayPath,
                                                (unsigned long)line,
                                                [text substringWithRange:
                                                          NSMakeRange (
                                                              offset,
                                                              contentsEnd
                                                                  - offset)]],
                                        @"display", nil]];
                  remaining = NSMakeRange (NSMaxRange (match),
                                           contentsEnd - NSMaxRange (match));
                }
              offset = end;
              line++;
            }
        }
    }
  [_searchResultsTable reloadData];
  [_searchStatus
      setStringValue: [NSString stringWithFormat: @"%lu matches",
                                                (unsigned long)
                                                    [_searchResults count]]];
}

- (void) openSearchResult: (id)sender
{
  NSInteger row = [_searchResultsTable selectedRow];
  if (row < 0 || row >= (NSInteger)[_searchResults count])
    return;
  NSDictionary *result = [_searchResults objectAtIndex: row];
  if (![[_owner editorController] openFile: [result objectForKey: @"path"]])
    return;
  YCodeEditorDocument *document = [[_owner editorController] currentDocument];
  NSRange range = [[result objectForKey: @"range"] rangeValue];
  if (NSMaxRange (range) <= [[document content] length])
    [document setSelectedRange: range];
  [[_owner window] makeFirstResponder: [document textView]];
}

@end
