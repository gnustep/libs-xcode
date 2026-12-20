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

#import "YCodeBuildIssueController.h"
#import "YCodeWindowControllerPrivate.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeProject.h"
#import "YCodePreferences.h"

/* Outline items have stable identity even when diagnostics have identical text
   or a group's child count changes as build output arrives. */
@interface YCodeBuildIssueItem : NSObject
{
  NSString *_path;
  NSString *_severity;
  NSUInteger _issueCount;
  BOOL _expanded;
  NSDictionary *_issue;
  NSMutableArray *_children;
}

- (id) initWithPath: (NSString *)path;
- (id) initWithIssue: (NSDictionary *)issue;
- (BOOL) isGroup;
- (NSString *) path;
- (NSDictionary *) issue;
- (NSMutableArray *) children;
- (NSString *) severity;
- (NSUInteger) issueCount;
- (BOOL) isExpanded;
- (void) setExpanded: (BOOL)expanded;
- (void) addIssue: (NSDictionary *)issue;
@end

@implementation YCodeBuildIssueItem
- (id) initWithPath: (NSString *)path
{
  if ((self = [super init]))
    {
      _path = [path copy];
      _children = [NSMutableArray new];
      _expanded = YES;
    }
  return self;
}

- (id) initWithIssue: (NSDictionary *)issue
{
  if ((self = [super init]))
    _issue = [issue retain];
  return self;
}

- (void) dealloc
{
  RELEASE (_path);
  RELEASE (_severity);
  RELEASE (_issue);
  RELEASE (_children);
  [super dealloc];
}

- (BOOL) isGroup
{
  return _children != nil;
}

- (NSString *) path
{
  return _path;
}

- (NSDictionary *) issue
{
  return _issue;
}

- (NSMutableArray *) children
{
  return _children;
}

- (NSString *) severity
{
  return _severity;
}

- (NSUInteger) issueCount
{
  return _issueCount;
}

- (BOOL) isExpanded
{
  return _expanded;
}

- (void) setExpanded: (BOOL)expanded
{
  _expanded = expanded;
}

- (void) addIssue: (NSDictionary *)issue
{
  NSString *severity = [[issue objectForKey: @"severity"] lowercaseString];
  severity = [severity hasSuffix: @"error"]   ? @"error"
             : [severity isEqual: @"warning"] ? @"warning"
                                             : @"note";
  NSArray *order =
      [NSArray arrayWithObjects: @"error", @"warning", @"note", nil];
  NSUInteger rank = [order indexOfObject: severity];
  NSUInteger index;
  YCodeBuildIssueItem *group = nil;
  for (index = 0; index < [_children count]; index++)
    {
      YCodeBuildIssueItem *child = [_children objectAtIndex: index];
      NSUInteger childRank = [order indexOfObject: [child severity]];
      if (childRank == rank)
        {
          group = child;
          break;
        }
      if (childRank > rank)
        break;
    }
  if (!group)
    {
      group = AUTORELEASE ([[YCodeBuildIssueItem alloc] initWithPath: _path]);
      group->_severity = [severity copy];
      [_children insertObject: group atIndex: index];
    }
  [[group children] addObject: AUTORELEASE ([[YCodeBuildIssueItem alloc]
                                  initWithIssue: issue])];
  group->_issueCount++;
  _issueCount++;
}

@end

@implementation YCodeBuildIssueController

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
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [_issuesOutlineView setTarget: nil];
  [_issuesOutlineView setDelegate: nil];
  [_issuesOutlineView setDataSource: nil];
  RELEASE (_buildIssues);
  RELEASE (_issueGroups);
  RELEASE (_issueGroupsByPath);
  RELEASE (_diagnosticOutput);
  RELEASE (_diagnosticErrors);
  RELEASE (_buildDirectories);
  RELEASE (_diagnosticPattern);
  RELEASE (_toolDiagnosticPattern);
  RELEASE (_directoryPattern);
  [super dealloc];
}

- (void) setup
{
  if (_issuesOutlineView == nil)
    {
      _buildIssues = [[NSMutableArray alloc] init];
      _issueGroups = [NSMutableArray new];
      _issueGroupsByPath = [NSMutableDictionary new];
      _diagnosticOutput = [[NSMutableString alloc] init];
      _diagnosticErrors = [[NSMutableString alloc] init];
      _buildDirectories = [[NSMutableArray alloc] init];
      _diagnosticPattern = [[NSRegularExpression alloc]
          initWithPattern:
              @"^(.+?):([0-9]+):(?:([0-9]+):)?\\s*(fatal error|error|warning|note|remark):\\s*(.*)$"
                  options: 0
                    error: NULL];
      _toolDiagnosticPattern = [[NSRegularExpression alloc]
          initWithPattern:
              @"^(?:([^:]+):\\s*)?(fatal error|error|warning|note):\\s*(.*)$"
                  options: 0
                    error: NULL];
      _directoryPattern = [[NSRegularExpression alloc]
          initWithPattern:
              @"(?:g?make)(?:\\[[0-9]+\\])?: (Entering|Leaving) directory [\\x60'‘](.*)['’]$"
                  options: 0
                    error: NULL];
      _issuesOutlineView =
          [[NSOutlineView alloc] initWithFrame: [[_owner bottomView] bounds]];
      [_issuesOutlineView setBackgroundColor: [NSColor blackColor]];
      [_issuesOutlineView setGridStyleMask: NSTableViewGridNone];
      [_issuesOutlineView setAllowsMultipleSelection: NO];
      [_issuesOutlineView setAllowsEmptySelection: YES];
      [_issuesOutlineView setDataSource: (id)self];
      [_issuesOutlineView setDelegate: (id)self];
      [_issuesOutlineView setTarget: self];
      [_issuesOutlineView setAction: @selector (openBuildIssue:)];
      [_issuesOutlineView setAutoresizingMask: NSViewNotSizable];
      [_issuesOutlineView setColumnAutoresizingStyle:
                              NSTableViewLastColumnOnlyAutoresizingStyle];
      [_issuesOutlineView setRowHeight: 58];
      NSTableColumn *column =
          [[NSTableColumn alloc] initWithIdentifier: @"issue"];
      [[column headerCell] setStringValue: @"Build Issues"];
      [column setEditable: NO];
      [column setMinWidth: 80];
      [column setWidth: 250];
      [[column dataCell] setWraps: YES];
      [[column dataCell] setLineBreakMode: NSLineBreakByWordWrapping];
      [_issuesOutlineView addTableColumn: column];
      [_issuesOutlineView setOutlineTableColumn: column];
      RELEASE (column);
    }

  NSTabViewItem *issuesTab =
      [[NSTabViewItem alloc] initWithIdentifier: @"issues"];
  [issuesTab setLabel: @"Issues"];
  NSScrollView *issuesScroll
      = YCodeScrollViewWithDocumentView (_issuesOutlineView);
  [issuesScroll setHasHorizontalScroller: NO];
  [[issuesScroll contentView] setPostsFrameChangedNotifications: YES];
  [[NSNotificationCenter defaultCenter]
      addObserver: self
         selector: @selector (sizeIssuesColumn:)
             name: NSViewFrameDidChangeNotification
           object: [issuesScroll contentView]];
  [issuesTab setView: issuesScroll];
  RELEASE (_issuesOutlineView);
  [[_owner bottomTabView] addTabViewItem: issuesTab];
  RELEASE (issuesTab);
}

- (void) refreshFont
{
  NSFont *font = [YCodePreferences fontForPane: @"Issues"];
  NSEnumerator *enumerator = [_buildIssues objectEnumerator];
  NSDictionary *issue;
  while ((issue = [enumerator nextObject]) != nil)
    [YCodePreferences applyFont: font toText: [issue objectForKey: @"display"]];
  if ([[_issuesOutlineView tableColumns] count])
    [[[[_issuesOutlineView tableColumns] objectAtIndex: 0] dataCell]
        setFont: font];
  [_issuesOutlineView
      setRowHeight: MAX (58, ceil (([font ascender] - [font descender] +
                                   [font leading])
                                      * 2
                                  + 12))];
  [self reloadIssueOutline];
}

- (void) reset
{
  _collectingBuildIssues = NO;
  [_issuesOutlineView deselectAll: nil];
  [_buildIssues removeAllObjects];
  [_issueGroups removeAllObjects];
  [_issueGroupsByPath removeAllObjects];
  [self reloadIssueOutline];
}

- (void) beginBuild
{
  [self reset];
  [_diagnosticOutput setString: @""];
  [_diagnosticErrors setString: @""];
  [_buildDirectories removeAllObjects];
  _collectingBuildIssues = YES;
  [[[_owner bottomTabView] tabViewItemAtIndex: 1] setLabel: @"Issues"];
}

- (BOOL) hasIssues
{
  return [_buildIssues count] > 0;
}

- (void) receive: (NSString *)text error: (BOOL)error
{
  if (_collectingBuildIssues)
    [self consumeDiagnostics: text
                      buffer: error ? _diagnosticErrors : _diagnosticOutput];
}

- (void) applyColorToIssue: (NSDictionary *)issue
{
  NSMutableAttributedString *display = [issue objectForKey: @"display"];
  NSRange range = NSMakeRange (0, [display length]);
  [display removeAttribute: NSBackgroundColorAttributeName range: range];
  [display
      addAttribute: NSForegroundColorAttributeName
             value: [YCodePreferences
                       issueColorForSeverity: [issue objectForKey: @"severity"]]
             range: range];
}

- (void) issueColorsChanged: (NSNotification *)notification
{
  NSEnumerator *enumerator = [_buildIssues objectEnumerator];
  NSDictionary *issue;
  while ((issue = [enumerator nextObject]) != nil)
    [self applyColorToIssue: issue];
  [self reloadIssueOutline];
}

- (void) sizeIssuesColumn: (NSNotification *)notification
{
  CGFloat width = [[_issuesOutlineView enclosingScrollView] contentSize].width;
  if (width <= 0)
    return;
  NSTableColumn *column = [[_issuesOutlineView tableColumns] objectAtIndex: 0];
  if (fabs ([column width] - MAX (80, width - 3)) > 0.5)
    [column setWidth: MAX (80, width - 3)];
}

- (void) consumeDiagnostics: (NSString *)output buffer: (NSMutableString *)buffer
{
  NSUInteger previousCount = [_buildIssues count];
  [buffer appendString: output];
  NSRange newline;
  while ((newline = [buffer rangeOfString: @"\n"]).location != NSNotFound)
    {
      NSString *line = [buffer substringToIndex: newline.location];
      NSAttributedString *styled =
          [_owner decodeOutput: line
                        stream: buffer == _diagnosticOutput ? @"issueOutput"
                                                           : @"issueErrors"];
      NSString *plain = [styled string];
      NSCharacterSet *space =
          [NSCharacterSet whitespaceAndNewlineCharacterSet];
      NSUInteger first = 0, last = [plain length];
      while (first < last &&
             [space characterIsMember: [plain characterAtIndex: first]])
        first++;
      while (last > first &&
             [space characterIsMember: [plain characterAtIndex: last - 1]])
        last--;
      styled = [styled
          attributedSubstringFromRange: NSMakeRange (first, last - first)];
      plain = [styled string];
      NSUInteger count = [_buildIssues count];
      [self parseDiagnosticLine: plain];
      if ([_buildIssues count] > count)
        {
          NSMutableDictionary *issue =
              [[[_buildIssues lastObject] mutableCopy] autorelease];
          NSTextCheckingResult *match = [_diagnosticPattern
              firstMatchInString: plain
                         options: 0
                           range: NSMakeRange (0, [plain length])];
          NSUInteger severity = 4, message = 5;
          if (!match)
            {
              match = [_toolDiagnosticPattern
                  firstMatchInString: plain
                             options: 0
                               range: NSMakeRange (0, [plain length])];
              severity = 2;
              message = 3;
            }
          NSMutableAttributedString *display
              = AUTORELEASE ([[NSMutableAttributedString alloc]
                  initWithAttributedString:
                      [styled attributedSubstringFromRange:
                                  [match rangeAtIndex: severity]]]);
          [display
              appendAttributedString:
                  AUTORELEASE ([[NSAttributedString alloc]
                      initWithString:
                          [@": " stringByAppendingString:
                                     [[issue objectForKey: @"location"]
                                         stringByAppendingString: @"\n"]]])];
          [display
              appendAttributedString: [styled
                                         attributedSubstringFromRange:
                                             [match rangeAtIndex: message]]];
          [YCodePreferences applyFont: [YCodePreferences fontForPane: @"Issues"]
                               toText: display];
          [issue setObject: display forKey: @"display"];
          [self applyColorToIssue: issue];
          [_buildIssues replaceObjectAtIndex: count withObject: issue];
          NSString *path = [issue objectForKey: @"path"];
          NSString *key = path ?: @"";
          YCodeBuildIssueItem *group = [_issueGroupsByPath objectForKey: key];
          if (!group)
            {
              group = AUTORELEASE (
                  [[YCodeBuildIssueItem alloc] initWithPath: path]);
              [_issueGroupsByPath setObject: group forKey: key];
              [_issueGroups addObject: group];
            }
          [group addIssue: issue];
        }
      [buffer deleteCharactersInRange: NSMakeRange (0, NSMaxRange (newline))];
    }
  if (previousCount == [_buildIssues count])
    return;
  [self reloadIssueOutline];
  [[[_owner bottomTabView] tabViewItemAtIndex: 1]
      setLabel: [NSString
                   stringWithFormat: @"Issues (%lu)",
                                    (unsigned long)[_buildIssues count]]];
}

- (void) finishDiagnostics
{
  if (!_collectingBuildIssues)
    return;
  // stdout and stderr can each end with an unterminated diagnostic.
  [self consumeDiagnostics: @"\n" buffer: _diagnosticOutput];
  [self consumeDiagnostics: @"\n" buffer: _diagnosticErrors];
  _collectingBuildIssues = NO;
}

- (void) parseDiagnosticLine: (NSString *)line
{
  line = [line
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  NSTextCheckingResult *directory =
      [_directoryPattern firstMatchInString: line
                                    options: 0
                                      range: NSMakeRange (0, [line length])];
  if (directory)
    {
      NSString *path = [line substringWithRange: [directory rangeAtIndex: 2]];
      if ([[line substringWithRange: [directory rangeAtIndex: 1]]
              isEqualToString: @"Entering"])
        {
          if (![path isAbsolutePath])
            {
              NSString *base = [_buildDirectories lastObject]
                                   ?: [[_owner project] projectDirectoryPath];
              path = [base stringByAppendingPathComponent: path];
            }
          [_buildDirectories addObject: [path stringByStandardizingPath]];
        }
      else if ([_buildDirectories count])
        {
          [_buildDirectories removeLastObject];
        }
      return;
    }
  NSTextCheckingResult *match =
      [_diagnosticPattern firstMatchInString: line
                                     options: 0
                                       range: NSMakeRange (0, [line length])];
  if (!match)
    {
      NSTextCheckingResult *tool = [_toolDiagnosticPattern
          firstMatchInString: line
                     options: 0
                       range: NSMakeRange (0, [line length])];
      if (tool)
        {
          NSRange name = [tool rangeAtIndex: 1];
          [_buildIssues
              addObject: [NSDictionary
                            dictionaryWithObjectsAndKeys:
                                [line
                                    substringWithRange: [tool rangeAtIndex: 2]],
                                @"severity",
                                [line
                                    substringWithRange: [tool rangeAtIndex: 3]],
                                @"message",
                                name.location == NSNotFound
                                    ? @"Build"
                                    : [line substringWithRange: name],
                                @"location", nil]];
        }
      return;
    }
  NSString *path = [line substringWithRange: [match rangeAtIndex: 1]];
  if (![path isAbsolutePath])
    {
      NSString *base = [_buildDirectories lastObject]
                           ?: [[_owner project] projectDirectoryPath];
      path = [base stringByAppendingPathComponent: path];
    }
  if (!path)
    return;
  path = [path stringByStandardizingPath];
  NSInteger lineNumber =
      [[line substringWithRange: [match rangeAtIndex: 2]] integerValue];
  NSRange columnRange = [match rangeAtIndex: 3];
  NSInteger column
      = columnRange.location == NSNotFound
            ? 0
            : [[line substringWithRange: columnRange] integerValue];
  NSString *location = [NSString
      stringWithFormat: @"%@:%ld", [path lastPathComponent], (long)lineNumber];
  if (column > 0)
    location = [location stringByAppendingFormat: @":%ld", (long)column];
  NSDictionary *issue = [NSDictionary
      dictionaryWithObjectsAndKeys: path, @"path",
                                   [NSNumber numberWithInteger: lineNumber],
                                   @"line",
                                   [NSNumber numberWithInteger: column],
                                   @"column", location, @"location",
                                   [line
                                       substringWithRange: [match
                                                              rangeAtIndex: 4]],
                                   @"severity",
                                   [line
                                       substringWithRange: [match
                                                              rangeAtIndex: 5]],
                                   @"message", nil];
  [_buildIssues addObject: issue];
}

- (void) reloadIssueOutline
{
  NSEnumerator *enumerator;
  YCodeBuildIssueItem *group;
  NSInteger row = [_issuesOutlineView selectedRow];
  id selected = row >= 0 ? [[_issuesOutlineView itemAtRow: row] retain] : nil;
  _updatingIssueOutline = YES;
  [_issuesOutlineView reloadData];
  enumerator = [_issueGroups objectEnumerator];
  while ((group = [enumerator nextObject]) != nil)
    if ([group isExpanded])
      {
        [_issuesOutlineView expandItem: group];
        NSEnumerator *children = [[group children] objectEnumerator];
        YCodeBuildIssueItem *severity;
        while ((severity = [children nextObject]) != nil)
          if ([severity isExpanded])
            [_issuesOutlineView expandItem: severity];
      }
  row = selected ? [_issuesOutlineView rowForItem: selected] : -1;
  if (row >= 0)
    [_issuesOutlineView selectRowIndexes: [NSIndexSet indexSetWithIndex: row]
                    byExtendingSelection: NO];
  else
    [_issuesOutlineView deselectAll: nil];
  _updatingIssueOutline = NO;
  RELEASE (selected);
}

- (NSInteger) outlineView: (NSOutlineView *)outlineView
    numberOfChildrenOfItem: (id)item
{
  return item ? [[item children] count] : [_issueGroups count];
}

- (id) outlineView: (NSOutlineView *)outlineView
            child: (NSInteger)index
           ofItem: (id)item
{
  return [(item ? [item children] : _issueGroups) objectAtIndex: index];
}

- (BOOL) outlineView: (NSOutlineView *)outlineView isItemExpandable: (id)item
{
  return [item isGroup];
}

- (id) outlineView: (NSOutlineView *)outlineView
    objectValueForTableColumn: (NSTableColumn *)column
                       byItem: (id)item
{
  if (![item isGroup])
    return [[item issue] objectForKey: @"display"];
  NSString *label = [item path];
  NSString *prefix =
      [[[_owner project] projectDirectoryPath] stringByAppendingString: @"/"];
  if ([prefix length] && [label hasPrefix: prefix])
    label = [label substringFromIndex: [prefix length]];
  NSString *severity = [item severity];
  if (severity)
    label = [severity isEqual: @"error"]     ? @"Errors"
            : [severity isEqual: @"warning"] ? @"Warnings"
                                            : @"Notes";
  NSUInteger count = [item issueCount];
  NSString *title =
      [NSString stringWithFormat: @"%@ (%lu %@)", label ?: @"Build tools",
                                 (unsigned long)count,
                                 count == 1 ? @"issue" : @"issues"];
  NSDictionary *attributes = [NSDictionary
      dictionaryWithObjectsAndKeys: severity
                                       ? [YCodePreferences
                                             issueColorForSeverity: severity]
                                       : [NSColor whiteColor],
                                   NSForegroundColorAttributeName,
                                   [YCodePreferences fontForPane: @"Issues"],
                                   NSFontAttributeName, nil];
  return AUTORELEASE ([[NSAttributedString alloc] initWithString: title
                                                      attributes: attributes]);
}

- (CGFloat) outlineView: (NSOutlineView *)outlineView heightOfRowByItem: (id)item
{
  if (![item isGroup])
    return [outlineView rowHeight];
  NSFont *font = [YCodePreferences fontForPane: @"Issues"];
  return MAX (24,
              ceil ([font ascender] - [font descender] + [font leading] + 8));
}

- (void) outlineViewItemDidExpand: (NSNotification *)notification
{
  if (_updatingIssueOutline || [notification object] != _issuesOutlineView)
    return;
  YCodeBuildIssueItem *item =
      [[notification userInfo] objectForKey: @"NSObject"];
  [item setExpanded: YES];
  if (![item severity])
    {
      NSEnumerator *children = [[item children] objectEnumerator];
      YCodeBuildIssueItem *child;
      while ((child = [children nextObject]) != nil)
        if ([child isExpanded])
          [_issuesOutlineView expandItem: child];
    }
}

- (void) outlineViewItemDidCollapse: (NSNotification *)notification
{
  if (!_updatingIssueOutline && [notification object] == _issuesOutlineView)
    [[[notification userInfo] objectForKey: @"NSObject"] setExpanded: NO];
}

- (void) outlineViewSelectionDidChange: (NSNotification *)notification
{
  if ([notification object] == _issuesOutlineView && !_updatingIssueOutline)
    [self openBuildIssue: nil];
}

- (NSString *) outlineView: (NSOutlineView *)outlineView
           toolTipForCell: (NSCell *)cell
                     rect: (NSRectPointer)rect
              tableColumn: (NSTableColumn *)column
                     item: (id)item
            mouseLocation: (NSPoint)point
{
  return [self tableView: outlineView
          toolTipForCell: cell
                    rect: rect
             tableColumn: column
                     row: [outlineView rowForItem: item]
           mouseLocation: point];
}

- (NSString *) tableView: (NSTableView *)tableView
         toolTipForCell: (NSCell *)cell
                   rect: (NSRectPointer)rect
            tableColumn: (NSTableColumn *)column
                    row: (NSInteger)row
          mouseLocation: (NSPoint)point
{
  if (tableView != _issuesOutlineView || row < 0
      || row >= [_issuesOutlineView numberOfRows])
    return nil;
  YCodeBuildIssueItem *item = [_issuesOutlineView itemAtRow: row];
  if ([item isGroup])
    return [item path] ?: @"Build-tool diagnostics without a source location";
  NSDictionary *issue = [item issue];
  if (![issue objectForKey: @"path"])
    return [issue objectForKey: @"message"];
  return
      [NSString stringWithFormat: @"%@:%@:%@\n%@", [issue objectForKey: @"path"],
                                 [issue objectForKey: @"line"],
                                 [issue objectForKey: @"column"],
                                 [issue objectForKey: @"message"]];
}

- (void) openBuildIssue: (id)sender
{
  NSInteger row = [_issuesOutlineView selectedRow];
  if (_updatingIssueOutline || row < 0
      || row >= [_issuesOutlineView numberOfRows])
    return;
  NSDictionary *issue = [[_issuesOutlineView itemAtRow: row] issue];
  NSString *path = [issue objectForKey: @"path"];
  if (!path)
    return;
  if (![[_owner editorController] openFile: path])
    {
      [_owner
          appendConsoleOutput:
              [NSString stringWithFormat: @"Unable to open issue source: %@\n",
                                         path]];
      return;
    }
  YCodeEditorDocument *document = [[_owner editorController] currentDocument];
  NSString *text = [document content];
  NSUInteger index = 0, lineNumber = 1, end = 0, contentsEnd = 0;
  NSUInteger requestedLine
      = MAX (1, [[issue objectForKey: @"line"] integerValue]);
  while (index < [text length] && lineNumber < requestedLine)
    {
      [text getLineStart: NULL
                     end: &end
             contentsEnd: NULL
                forRange: NSMakeRange (index, 0)];
      if (end <= index)
        break;
      index = end;
      lineNumber++;
    }
  [text getLineStart: NULL
                 end: &end
         contentsEnd: &contentsEnd
            forRange: NSMakeRange (index, 0)];
  NSUInteger column = [[issue objectForKey: @"column"] unsignedIntegerValue];
  NSRange selection = NSMakeRange (index, contentsEnd - index);
  if (column > 0)
    {
      selection.location += MIN (column - 1, contentsEnd - index);
      selection.length = selection.location < contentsEnd ? 1 : 0;
    }
  [document setSelectedRange: selection];
  [[_owner window] makeFirstResponder: [document textView]];
}

@end
