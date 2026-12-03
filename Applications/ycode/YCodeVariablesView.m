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

#import "YCodeVariablesView.h"
#import "YCodeDebugger.h"
#import "YCodeDebuggerVariables.h"
#import "YCodeControlIcons.h"
#include <math.h>

@implementation YCodeVariablesView
- (id) initWithFrame: (NSRect)frame transcript: (NSScrollView *)transcript
{
  if ((self = [super initWithFrame: frame]))
    {
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      _fraction = [defaults doubleForKey: @"YCodeDebuggerVariablesFraction"];
      if (!isfinite (_fraction) || _fraction < 0.1 || _fraction > 0.9)
        _fraction = 0.45;
      _variablesVisible
          = ![defaults boolForKey: @"YCodeDebuggerVariablesHidden"];
      [self setVertical: YES];
      [self setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      _variablesScroll = [[NSScrollView alloc] initWithFrame: [self bounds]];
      [_variablesScroll setHasVerticalScroller: YES];
      [_variablesScroll setHasHorizontalScroller: YES];
      [_variablesScroll setAutohidesScrollers: YES];
      _outline = [[NSOutlineView alloc] initWithFrame: [self bounds]];
      NSArray *names =
          [NSArray arrayWithObjects: @"Name", @"Value", @"Type", nil];
      NSArray *keys =
          [NSArray arrayWithObjects: @"name", @"value", @"type", nil];
      NSUInteger i;
      for (i = 0; i < [keys count]; i++)
        {
          NSTableColumn *column = [[NSTableColumn alloc]
              initWithIdentifier: [keys objectAtIndex: i]];
          [[column headerCell] setStringValue: [names objectAtIndex: i]];
          [column setWidth: i == 1 ? 260 : 180];
          [column setEditable: NO];
          [_outline addTableColumn: column];
          if (i == 0)
            [_outline setOutlineTableColumn: column];
          RELEASE (column);
        }
      [_outline setGridStyleMask: NSTableViewGridNone];
      [_outline setAutoresizesAllColumnsToFit: YES];
      [_outline setDataSource: self];
      [_outline setDelegate: self];
      [_outline
          setToolTip:
              @"Variables in the paused frame. Expand a value to inspect its children. Globals are scoped to the current source file."];
      [_variablesScroll setDocumentView: _outline];
      _transcriptScroll = RETAIN (transcript);
      _inspectionPane = [[NSView alloc] initWithFrame: [self bounds]];
      [_inspectionPane addSubview: _variablesScroll];
      _inspectionMode = [[NSPopUpButton alloc] initWithFrame: NSZeroRect
                                                   pullsDown: NO];
      [_inspectionMode
          addItemsWithTitles: [NSArray arrayWithObjects: @"Variables",
                                                       @"Stack Frames",
                                                       @"Threads",
                                                       @"Breakpoints", nil]];
      [_inspectionMode setTarget: self];
      [_inspectionMode setAction: @selector (inspectionModeChanged:)];
      [_inspectionPane addSubview: _inspectionMode];
      _inspectionInput = [[NSTextField alloc] initWithFrame: NSZeroRect];
      [[_inspectionInput cell] setPlaceholderString: @"Watch expression"];
      [_inspectionPane addSubview: _inspectionInput];
      _inspectionApply = [[NSButton alloc] initWithFrame: NSZeroRect];
      [_inspectionApply setTitle: @"Add Watch"];
      [_inspectionApply setTarget: self];
      [_inspectionApply setAction: @selector (applyInspectionInput:)];
      [_inspectionPane addSubview: _inspectionApply];
      _inspectionRemove = [[NSButton alloc] initWithFrame: NSZeroRect];
      [_inspectionRemove setTitle: @"Remove"];
      [_inspectionRemove setTarget: self];
      [_inspectionRemove setAction: @selector (removeWatch:)];
      [_inspectionPane addSubview: _inspectionRemove];
      [_outline setTarget: self];
      [_outline setDoubleAction: @selector (activateInspectionRow:)];
      [self addSubview: _inspectionPane];
      [self addSubview: _transcriptScroll];
      [self setDelegate: self];
      [self layoutPanes];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (variablesChanged:)
                 name: YCodeDebuggerDidChangeNotification
               object: nil];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [_outline setDataSource: nil];
  [_outline setDelegate: nil];
  [self setDelegate: nil];
  RELEASE (_inspectionRows);
  RELEASE (_inspectionPane);
  RELEASE (_inspectionMode);
  RELEASE (_inspectionInput);
  RELEASE (_inspectionApply);
  RELEASE (_inspectionRemove);
  RELEASE (_debugger);
  RELEASE (_outline);
  RELEASE (_variablesScroll);
  RELEASE (_transcriptScroll);
  [super dealloc];
}

- (void) setDebugger: (YCodeDebugger *)debugger
{
  if (_debugger == debugger)
    return;
  [[_debugger variables] setEnabled: NO];
  ASSIGN (_debugger, debugger);
  [[_debugger variables] setEnabled: _variablesVisible];
  [self variablesChanged: nil];
}

- (BOOL) variablesVisible
{
  return _variablesVisible;
}

- (void) drawDividerInRect: (NSRect)rect
{
  if (_variablesVisible)
    [super drawDividerInRect: rect];
}

- (void) mouseDown: (NSEvent *)event
{
  if (_variablesVisible)
    [super mouseDown: event];
}

- (void) resetCursorRects
{
  if (_variablesVisible)
    [super resetCursorRects];
}

- (void) layoutPanes
{
  _layingOut = YES;
  CGFloat width = NSWidth ([self bounds]);
  CGFloat height = NSHeight ([self bounds]);
  CGFloat divider = _variablesVisible ? [self dividerThickness] : 0;
  CGFloat left = _variablesVisible ? MAX (0, width - divider) * _fraction : 0;
  [_inspectionPane setHidden: !_variablesVisible];
  [_inspectionPane setFrame: NSMakeRect (0, 0, left, height)];
  [_variablesScroll setHidden: !_variablesVisible];
  [_variablesScroll setFrame: NSMakeRect (0, 30, left, MAX (0, height - 60))];
  [_inspectionMode setFrame: NSMakeRect (0, MAX (0, height - 28), left, 26)];
  [_inspectionInput setFrame: NSMakeRect (0, 2, MAX (0, left - 172), 24)];
  [_inspectionApply setFrame: NSMakeRect (MAX (0, left - 170), 1, 100, 26)];
  [_inspectionRemove setFrame: NSMakeRect (MAX (0, left - 68), 1, 68, 26)];
  if (_variablesVisible)
    [_outline sizeToFit];
  [_transcriptScroll
      setFrame: NSMakeRect (left + divider, 0, MAX (0, width - left - divider),
                           height)];
  _layingOut = NO;
}

- (void) splitView: (NSSplitView *)split resizeSubviewsWithOldSize: (NSSize)size
{
  [self layoutPanes];
}

- (void) splitViewDidResizeSubviews: (NSNotification *)notification
{
  if (_layingOut || !_variablesVisible)
    return;
  CGFloat available = NSWidth ([self bounds]) - [self dividerThickness];
  if (available <= 0)
    return;
  CGFloat fraction = NSWidth ([_inspectionPane frame]) / available;
  if (fraction < 0.1 || fraction > 0.9)
    return;
  _fraction = fraction;
  [[NSUserDefaults standardUserDefaults]
      setDouble: _fraction
         forKey: @"YCodeDebuggerVariablesFraction"];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void) setPosition: (CGFloat)position ofDividerAtIndex: (NSInteger)index
{
  [super setPosition: position ofDividerAtIndex: index];
  // GNUstep's programmatic setter does not post the resize notification.
  [self splitViewDidResizeSubviews: nil];
}

- (CGFloat) splitView: (NSSplitView *)split
    constrainMinCoordinate: (CGFloat)proposed
               ofSubviewAt: (NSInteger)index
{
  return NSWidth ([self bounds]) * 0.1;
}

- (CGFloat) splitView: (NSSplitView *)split
    constrainMaxCoordinate: (CGFloat)proposed
               ofSubviewAt: (NSInteger)index
{
  return NSWidth ([self bounds]) * 0.9;
}

- (BOOL) splitView: (NSSplitView *)split
    shouldHideDividerAtIndex: (NSInteger)index
{
  return !_variablesVisible;
}

- (IBAction) toggleVariables: (id)sender
{
  _variablesVisible = !_variablesVisible;
  [[NSUserDefaults standardUserDefaults]
      setBool: !_variablesVisible
       forKey: @"YCodeDebuggerVariablesHidden"];
  [[NSUserDefaults standardUserDefaults] synchronize];
  [self layoutPanes];
  [[_debugger variables] setEnabled: _variablesVisible];
  [sender setImage: YCodeControlIcon (_variablesVisible ? @"variablesHide"
                                                       : @"variablesShow",
                                     20)];
  [sender
      setToolTip: _variablesVisible ? @"Hide variables" : @"Show variables"];
  [self setNeedsDisplay: YES];
  [[self window] invalidateCursorRectsForView: self];
}

- (NSArray *) buildInspectionRows
{
  NSInteger mode = [_inspectionMode indexOfSelectedItem];
  if (mode == 0)
    return [[_debugger variables] groups];
  NSArray *source = mode == 1   ? [_debugger stackFrames]
                    : mode == 2 ? [_debugger threads]
                                : [_debugger breakpointDetails];
  NSMutableArray *rows = [NSMutableArray array];
  NSEnumerator *e = [source objectEnumerator];
  NSDictionary *entry;
  while ((entry = [e nextObject]))
    {
      NSMutableDictionary *row =
          [NSMutableDictionary dictionaryWithDictionary: entry];
      if (mode == 1)
        {
          [row setObject: [entry objectForKey: @"addr"] ?: @"" forKey: @"type"];
          [row setObject: [NSString
                             stringWithFormat: @"#%@ %@",
                                              [entry objectForKey: @"level"]
                                                  ?: @"",
                                              [entry objectForKey: @"func"]
                                                  ?: @"??"]
                  forKey: @"name"];
          [row setObject: [NSString stringWithFormat: @"%@:%@", [entry objectForKey: @"fullname"] ?: [entry objectForKey: @"file"] ?: @"", [entry objectForKey: @"line"] ?: @""] forKey: @"value"];
        }
      else if (mode == 2)
        {
          [row
              setObject: [NSString
                            stringWithFormat: @"Thread %@ %@",
                                             [entry objectForKey: @"id"] ?: @"",
                                             [entry objectForKey: @"name"]
                                                 ?: @""]
                 forKey: @"name"];
          [row setObject: [entry objectForKey: @"state"] ?: @"" forKey: @"value"];
          [row setObject: [[entry objectForKey: @"frame"] objectForKey: @"func"]
                             ?: @""
                  forKey: @"type"];
        }
      else
        {
          [row setObject: [entry objectForKey: @"location"] forKey: @"name"];
          [row setObject: [entry objectForKey: @"condition"] forKey: @"value"];
          [row setObject: [entry objectForKey: @"status"] forKey: @"type"];
        }
      [rows addObject: row];
    }
  return rows;
}

- (NSArray *) inspectionRows
{
  return _inspectionRows;
}

- (void) inspectionModeChanged: (id)sender
{
  NSInteger mode = [_inspectionMode indexOfSelectedItem];
  NSArray *titles
      = mode == 1
            ? [NSArray arrayWithObjects: @"Frame", @"Source", @"Address", nil]
        : mode == 2
            ? [NSArray arrayWithObjects: @"Thread", @"State", @"Function", nil]
        : mode == 3
            ? [NSArray
                  arrayWithObjects: @"Location", @"Condition", @"Status", nil]
            : [NSArray arrayWithObjects: @"Name", @"Value", @"Type", nil];
  NSUInteger i;
  for (i = 0; i < 3; i++)
    [[[_outline tableColumns] objectAtIndex: i]
        setHeaderCell: [[[NSTableHeaderCell alloc]
                          initTextCell: [titles objectAtIndex: i]] autorelease]];
  [_outline
      setToolTip:
          mode == 1 || mode == 2
              ? @"Double-click a row to select its frame or thread."
          : mode == 3
              ? @"Select a breakpoint to set its condition; double-click to copy its current condition."
              : @"Expand variables and watches to inspect their children in the selected stopped frame."];
  [_inspectionInput setHidden: mode == 1 || mode == 2];
  [_inspectionApply setHidden: mode == 1 || mode == 2];
  [_inspectionRemove setHidden: mode != 0];
  [_inspectionApply setTitle: mode == 3 ? @"Set Condition" : @"Add Watch"];
  [[_inspectionInput cell]
      setPlaceholderString: mode == 3 ? @"Breakpoint condition (empty clears)"
                                     : @"Watch expression"];
  [_inspectionInput setStringValue: @""];
  [self variablesChanged: nil];
}

- (void) activateInspectionRow: (id)sender
{
  NSDictionary *row = [_outline selectedRow] >= 0
                          ? [_outline itemAtRow: [_outline selectedRow]]
                          : nil;
  NSInteger mode = [_inspectionMode indexOfSelectedItem];
  if (mode == 1 && row)
    [_debugger
        selectFrame: MAX (0, [[row objectForKey: @"level"] integerValue])];
  if (mode == 2 && row)
    [_debugger selectThread: [row objectForKey: @"id"]];
  if (mode == 3 && row)
    [_inspectionInput setStringValue: [row objectForKey: @"condition"] ?: @""];
}

- (void) applyInspectionInput: (id)sender
{
  if ([_debugger isRunning])
    return;
  NSString *expression = [[_inspectionInput stringValue]
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  if ([_inspectionMode indexOfSelectedItem] == 3)
    {
      NSDictionary *row = [_outline selectedRow] >= 0
                              ? [_outline itemAtRow: [_outline selectedRow]]
                              : nil;
      if (row)
        [_debugger setCondition: expression
                  forBreakpoint: [row objectForKey: @"location"]];
    }
  else if ([expression length])
    {
      NSMutableArray *watches =
          [NSMutableArray arrayWithArray: [_debugger watchExpressions]];
      if (![watches containsObject: expression])
        [watches addObject: expression];
      [_debugger setWatchExpressions: watches];
      [_inspectionInput setStringValue: @""];
    }
}

- (void) removeWatch: (id)sender
{
  if ([_debugger isRunning])
    return;
  NSDictionary *row = [_outline selectedRow] >= 0
                          ? [_outline itemAtRow: [_outline selectedRow]]
                          : nil;
  NSString *expression = [row objectForKey: @"name"];
  NSMutableArray *watches =
      [NSMutableArray arrayWithArray: [_debugger watchExpressions]];
  if (expression && [watches containsObject: expression])
    {
      [watches removeObject: expression];
      [_debugger setWatchExpressions: watches];
    }
}

- (void) variablesChanged: (NSNotification *)notification
{
  if (notification && [notification object] != _debugger)
    return;
  ASSIGN (_inspectionRows, [self buildInspectionRows]);
  [_inspectionApply
      setEnabled: [_debugger supportsInspection] && ![_debugger isRunning]];
  [_inspectionRemove
      setEnabled: [_debugger supportsInspection] && ![_debugger isRunning]];
  [_outline reloadData];
  NSEnumerator *groups = [[self inspectionRows] objectEnumerator];
  id group;
  while ((group = [groups nextObject]) != nil)
    [_outline expandItem: group];
}

- (NSInteger) outlineView: (NSOutlineView *)outline
    numberOfChildrenOfItem: (id)item
{
  return item ? [[item objectForKey: @"children"] count]
              : [[self inspectionRows] count];
}

- (id) outlineView: (NSOutlineView *)outline
            child: (NSInteger)index
           ofItem: (id)item
{
  return [(item ? [item objectForKey: @"children"]
                : [self inspectionRows]) objectAtIndex: index];
}

- (BOOL) outlineView: (NSOutlineView *)outline isItemExpandable: (id)item
{
  return [[item objectForKey: @"children"] count] > 0 ||
         [[item objectForKey: @"numchild"] integerValue] > 0;
}

- (id) outlineView: (NSOutlineView *)outline
    objectValueForTableColumn: (NSTableColumn *)column
                       byItem: (id)item
{
  return [item objectForKey: [column identifier]] ?: @"";
}

- (BOOL) outlineView: (NSOutlineView *)outline shouldExpandItem: (id)item
{
  [[_debugger variables] loadChildren: item];
  return YES;
}

@end
