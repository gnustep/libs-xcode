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

#import "TestSupport.h"

void
testBuildIssuesPane (NSString *temporaryDirectory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: temporaryDirectory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedIssueColors = [[defaults objectForKey: @"YCodeIssueColors"] retain];
  id savedPanelHeight =
      [[defaults objectForKey: @"YCodeBottomPanelHeight"] retain];
  [defaults setDouble: 180 forKey: @"YCodeBottomPanelHeight"];
  [YCodePreferences resetIssueColors];
  testAssert (
      colorMatches ([YCodePreferences issueColorForSeverity: @"error"], 1, 0, 0)
          && colorMatches (
              [YCodePreferences issueColorForSeverity: @"fatal error"], 1, 0, 0)
          && colorMatches ([YCodePreferences issueColorForSeverity: @"warning"],
                           1, 1, 0)
          && colorMatches ([YCodePreferences issueColorForSeverity: @"note"], 1,
                           1, 1),
      @"Issues default to red errors, yellow warnings, and white notes");

  YCodeProject *project = [[YCodeProject alloc] init];
  [project
      setProjectPath: [temporaryDirectory
                         stringByAppendingPathComponent: @"Issues.xcodeproj"]];
  YCodeWindowController *controller = [[YCodeWindowController alloc] init];
  [controller setProject: project];
  [controller showWindow: nil];
  [controller setBottomPanelVisible: YES];
  NSSplitView *split = [controller valueForKey: @"_editorSplitView"];
  NSTabView *editor = [controller valueForKey: @"_editorTabView"];
  NSView *results = [controller valueForKey: @"_bottomView"];
  NSTabView *tabs = [controller valueForKey: @"_bottomTabView"];
  NSOutlineView *table =
      [controller valueForKeyPath: @"_issues._issuesOutlineView"];
  testAssert (![split isVertical] && [editor superview] == split &&
                  [results superview] == split,
              @"Source and build results share a horizontal split view");
  testAssert (!NSIntersectsRect ([editor frame], [results frame])
                  && NSHeight ([editor frame]) > 0
                  && NSHeight ([results frame]) > 0
                  && NSMaxY ([editor frame]) <= NSMinY ([results frame]),
              @"Build results resize the source instead of covering it");
  testAssert (fabs (NSHeight ([results frame]) - 180) < 1,
              @"Bottom pane restores its saved height");
  [split setPosition: NSHeight ([split bounds]) * 0.35 ofDividerAtIndex: 0];
  /* The interactive divider sends this after its geometry changes. */
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSSplitViewDidResizeSubviewsNotification
                    object: split];
  CGFloat resizedHeight = NSHeight ([results frame]);
  testAssert (
      fabs ([defaults doubleForKey: @"YCodeBottomPanelHeight"] - resizedHeight)
          < 1,
      @"Dragging the bottom divider immediately saves its height");
  [controller setBottomPanelVisible: NO];
  [controller setBottomPanelVisible: YES];
  testAssert (
      fabs (NSHeight ([results frame]) - resizedHeight) < 1,
      @"Showing the bottom pane preserves heights above half the window");
  YCodeWindowController *reopened = [[YCodeWindowController alloc] init];
  [reopened setBottomPanelVisible: YES];
  NSView *reopenedBottom = [reopened valueForKey: @"_bottomView"];
  testAssert (fabs (NSHeight ([reopenedBottom frame]) - resizedHeight) < 1,
              @"New windows restore the resized bottom pane height");
  [reopened close];
  [reopened release];
  [split setPosition: NSHeight ([split bounds]) * 0.6 ofDividerAtIndex: 0];
  [[controller window] setContentSize: NSMakeSize (1200, 780)];
  testAssert (!NSIntersectsRect ([editor frame], [results frame])
                  && NSContainsRect ([split bounds], [results frame]),
              @"Dragging and resizing keeps panes separate");
  [controller setBottomPanelVisible: NO];
  testAssert (
      [results superview] == nil
          && fabs (NSHeight ([editor frame]) - NSHeight ([split bounds])) < 1,
      @"Hiding build results restores the editor's full height");
  [controller setBottomPanelVisible: YES];
  testAssert ([[split subviews] count] == 2
                  && !NSIntersectsRect ([editor frame], [results frame]),
              @"Showing results restores the split without duplicate panes");

  NSView *consolePane = [[tabs tabViewItemAtIndex: 0] view];
  testAssert (
      [consolePane isKindOfClass: [NSScrollView class]],
      @"Console is a full-height transcript without a debugger command field");
  [tabs selectTabViewItemWithIdentifier: @"debugger"];
  NSView *debuggerPane = [[tabs selectedTabViewItem] view];
  NSTextField *commandField =
      [controller valueForKeyPath: @"_debuggerPane._debuggerCommandField"];
  NSView *debuggerScroll = [[debuggerPane subviews] objectAtIndex: 1];
  testAssert (
      sel_isEqual ([commandField action], @selector (debugConsoleCommand:))
          && !NSIntersectsRect ([commandField frame], [debuggerScroll frame])
          && NSContainsRect ([debuggerPane bounds], [commandField frame])
          && NSContainsRect ([debuggerPane bounds], [debuggerScroll frame]),
      @"Debugger command field and transcript remain separate and visible after resizing");
  NSString *source =
      [temporaryDirectory stringByAppendingPathComponent: @"Issue Source.m"];
  NSString *text = @"first line\n  invalidSymbol();\nlast line\n";
  [text writeToFile: source
         atomically: YES
           encoding: NSUTF8StringEncoding
              error: NULL];
  YCodeBuildSystem *build = [project buildSystem];
  [controller buildSystemDidStartBuild: build];
  NSTextView *consoleText = [controller valueForKey: @"_consoleTextView"];
  NSTextView *debuggerText =
      [controller valueForKeyPath: @"_debuggerPane._debuggerTextView"];
  [consoleText setString: @""];
  [controller buildSystem: build didReceiveOutput: @"\033[3"];
  [controller buildSystem: build didReceiveError: @"stderr"];
  [controller buildSystem: build
         didReceiveOutput: @"1mred\033[0m plain\033]0;title"];
  [controller buildSystem: build didReceiveOutput: @"\007 end\n"];
  testAssert (
      [[consoleText string] isEqual: @"stderrred plain end\n"],
      @"Console consumes split ANSI and OSC sequences independently for stdout and stderr");
  NSColor *red =
      [[consoleText textStorage] attribute: NSForegroundColorAttributeName
                                   atIndex: 6
                            effectiveRange: NULL];
  NSColor *normal =
      [[consoleText textStorage] attribute: NSForegroundColorAttributeName
                                   atIndex: 9
                            effectiveRange: NULL];
  testAssert (
      ![red isEqual: normal] && [normal isEqual: [NSColor textColor]],
      @"Console applies foreground color and resets it without leaking to other streams");
  [debuggerText setString: @""];
  [controller buildSystem: build didReceiveDebuggerOutput: @"\033[38;2;12;34;"];
  [controller buildSystem: build
      didReceiveDebuggerOutput: @"56mRGB\033[48;5;196mBG\033[0mplain\033[K"];
  NSColor *rgb = [[[debuggerText textStorage]
           attribute: NSForegroundColorAttributeName
             atIndex: 0
      effectiveRange: NULL] colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  testAssert (
      [[debuggerText string] isEqual: @"RGBBGplain"]
          && fabs ([rgb redComponent] - 12.0 / 255) < 0.001
          && fabs ([rgb greenComponent] - 34.0 / 255) < 0.001
          && fabs ([rgb blueComponent] - 56.0 / 255) < 0.001 &&
          [[debuggerText textStorage] attribute: NSBackgroundColorAttributeName
                                        atIndex: 3
                                 effectiveRange: NULL]
              != nil
          &&
          [[debuggerText textStorage] attribute: NSBackgroundColorAttributeName
                                        atIndex: 5
                                 effectiveRange: NULL]
              == nil,
      @"Debugger decodes split truecolor, indexed background colors, reset and cursor controls");
  [controller buildSystemDidStartBuild: build];
  [controller buildSystem: build didReceiveOutput: @"ordinary build progress\n"];
  [controller buildSystem: build didReceiveError: @"\033[1mIssue Source.m:2:"];
  testAssert ([table numberOfRows] == 0,
              @"Incomplete diagnostic waits for its remaining output");
  [controller
          buildSystem: build
      didReceiveError: @"3: \033[32m\033[44merror: unknown symbol\033[0m\n"];
  [controller buildSystem: build
         didReceiveOutput:
             [NSString stringWithFormat: @"%@:3: warning: unused expression\n",
                                        source]];
  [controller buildSystem: build
          didReceiveError: @"Issue Source.m:1: note: declared here"];
  [controller buildSystemDidFinishBuild: build success: NO];
  testAssert (
      [table numberOfRows] == 7,
      @"Collect chunked, colored, stdout and unterminated diagnostics");
  id sourceGroup = [table itemAtRow: 0];
  testAssert (
      [table isKindOfClass: [NSOutlineView class]] &&
          [[table dataSource] outlineView: table numberOfChildrenOfItem: nil]
              == 1
          && [[table dataSource] outlineView: table
                      numberOfChildrenOfItem: sourceGroup]
                 == 3
          && [table isItemExpanded: sourceGroup],
      @"Issue severity groups appear beneath an automatically expanded source file");
  NSArray *severityTitles =
      [NSArray arrayWithObjects: @"Errors (1 issue)", @"Warnings (1 issue)",
                                @"Notes (1 issue)", nil];
  NSUInteger severityIndex;
  for (severityIndex = 0; severityIndex < 3; severityIndex++)
    {
      id category = [[table dataSource] outlineView: table
                                              child: severityIndex
                                             ofItem: sourceGroup];
      NSAttributedString *title =
          [[table dataSource] outlineView: table
                objectValueForTableColumn: [table outlineTableColumn]
                                   byItem: category];
      testAssert (
          [[title string] isEqual: [severityTitles objectAtIndex: severityIndex]]
              && [[table dataSource] outlineView: table
                          numberOfChildrenOfItem: category]
                     == 1
              && [table isItemExpanded: category],
          @"Each severity has a counted, expanded category beneath the file");
    }
  NSAttributedString *groupDisplay =
      [[table dataSource] outlineView: table
            objectValueForTableColumn: [table outlineTableColumn]
                               byItem: sourceGroup];
  testAssert ([[groupDisplay string] isEqual: @"Issue Source.m (3 issues)"],
              @"File headers show an identifiable path and diagnostic count");

  testAssert ([[[tabs selectedTabViewItem] identifier] isEqual: @"issues"],
              @"Build completion selects issues when diagnostics exist");
  testAssert (fabs ([[[table tableColumns] objectAtIndex: 0] width] -
                    [[table enclosingScrollView] contentSize].width)
                  < 4,
              @"Issues column fills the results pane");
  NSArray *issues = [controller valueForKeyPath: @"_issues._buildIssues"];
  testAssert (
      [[[issues objectAtIndex: 0] objectForKey: @"message"]
          isEqual: @"unknown symbol"]
          && [[[issues objectAtIndex: 0] objectForKey: @"path"] isEqual: source],
      @"Remove ANSI colors and resolve relative diagnostic paths");
  NSAttributedString *issueDisplay =
      [[issues objectAtIndex: 0] objectForKey: @"display"];
  testAssert (
      [[issueDisplay string]
          isEqual: @"error: Issue Source.m:2:3\nunknown symbol"]
          && colorMatches ([issueDisplay
                                    attribute: NSForegroundColorAttributeName
                                      atIndex: 0
                               effectiveRange: NULL],
                           1, 0, 0)
          && colorMatches ([issueDisplay
                                    attribute: NSForegroundColorAttributeName
                                      atIndex: [issueDisplay length] - 1
                               effectiveRange: NULL],
                           1, 0, 0),
      @"Issue severity preferences override compiler ANSI colors without changing navigation metadata");
  testAssert (
      [issueDisplay attribute: NSBackgroundColorAttributeName
                      atIndex: [issueDisplay length] - 1
               effectiveRange: NULL]
          == nil,
      @"Compiler background colors do not obscure configured issue colors");
  NSAttributedString *warning =
      [[issues objectAtIndex: 1] objectForKey: @"display"];
  NSAttributedString *note =
      [[issues objectAtIndex: 2] objectForKey: @"display"];
  testAssert (
      colorMatches ([warning attribute: NSForegroundColorAttributeName
                               atIndex: 0
                        effectiveRange: NULL],
                    1, 1, 0)
          && colorMatches ([note attribute: NSForegroundColorAttributeName
                                      atIndex: 0
                               effectiveRange: NULL],
                           1, 1, 1)
          && colorMatches ([table backgroundColor], 0, 0, 0),
      @"Uncolored compiler warnings and notes use readable severity defaults");
  AppController *preferences = [AppController new];
  [preferences showPrefPanel: nil];
  NSPopUpButton *groups = [preferences
      valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [groups selectItemWithTitle: @"Issues"];
  [groups sendAction: [groups action] to: [groups target]];
  NSArray *wells =
      [preferences valueForKeyPath: @"_preferencesController._issueColorWells"];
  testAssert (
      [wells count] == 3
          && ![[preferences
              valueForKeyPath: @"_preferencesController._issuePreferencesView"]
              isHidden],
      @"Preferences exposes three issue severity color controls");
  NSArray *colors =
      [NSArray arrayWithObjects: [NSColor greenColor], [NSColor cyanColor],
                                [NSColor magentaColor], nil];
  NSUInteger index;
  for (index = 0; index < 3; index++)
    {
      NSColorWell *well = [wells objectAtIndex: index];
      [well setColor: [colors objectAtIndex: index]];
      [well sendAction: [well action] to: [well target]];
      NSAttributedString *display =
          [[issues objectAtIndex: index] objectForKey: @"display"];
      testAssert (
          colorMatches ([display attribute: NSForegroundColorAttributeName
                                   atIndex: 0
                            effectiveRange: NULL],
                        index == 2 ? 1 : 0, index == 2 ? 0 : 1,
                        index == 0 ? 0 : 1),
          @"Changing an issue color immediately recolors existing rows");
    }
  testAssert ([[defaults dictionaryForKey: @"YCodeIssueColors"] count] == 3,
              @"All issue colors are saved independently");
  [controller buildSystem: build
          didReceiveError: @"clang: error: outside build\n"];
  [[preferences valueForKey: @"_preferencesController"]
      performSelector: @selector (resetIssueColors:)
           withObject: nil];
  testAssert (
      colorMatches ([issueDisplay attribute: NSForegroundColorAttributeName
                                    atIndex: 0
                             effectiveRange: NULL],
                    1, 0, 0)
          && colorMatches ([[wells objectAtIndex: 1] color], 1, 1, 0)
          && colorMatches ([[wells objectAtIndex: 2] color], 1, 1, 1),
      @"Restore Defaults updates existing issues and preference controls");
  [[preferences valueForKeyPath: @"_preferencesController._preferencesPanel"]
      close];
  [preferences release];
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 0]
      byExtendingSelection: NO];
  testAssert (
      [[[controller editorController] openDocuments] count] == 0,
      @"Selecting a file header does not navigate as if it were a diagnostic");
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 2]
      byExtendingSelection: NO];
  YCodeEditorDocument *document =
      [[controller editorController] currentDocument];
  testAssert (
      [[document filePath] isEqual: source] &&
          [document selectedRange].location == 13,
      @"Selecting an issue opens the source at its reported line and column");
  [document setSelectedRange: NSMakeRange (0, 0)];
  [table sendAction: [table action] to: [table target]];
  testAssert (
      NSEqualRanges ([document selectedRange], NSMakeRange (13, 1)) &&
          [[document selectedText] isEqual: @"i"],
      @"Clicking the selected issue again selects its source character");
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 4]
      byExtendingSelection: NO];
  testAssert ([[document selectedText] isEqual: @"last line"],
              @"Diagnostics without columns select their source line");
  testAssert ([[[controller editorController] openDocuments] count] == 1,
              @"Navigating another issue reuses the open source tab");

  [YCodePreferences setIssueColor: [NSColor greenColor] forSeverity: @"error"];
  [controller buildSystemDidStartBuild: build];
  testAssert ([table numberOfRows] == 0, @"A new build clears stale issues");
  [controller buildSystem: build
         didReceiveOutput:
             [NSString stringWithFormat: @"make[1]: Entering directory '%@'\n",
                                        temporaryDirectory]];
  [controller
          buildSystem: build
      didReceiveError: @"Issue Source.m:999:999: warning: stale location\n"];
  [controller buildSystem: build
          didReceiveError: @"clang: error: linker command failed\n"];
  [controller buildSystemDidFinishBuild: build success: YES];
  testAssert ([table numberOfRows] == 6,
              @"Include tool errors without a source location");
  id toolGroup = [table itemAtRow: 3];
  testAssert (
      [[table dataSource] outlineView: table numberOfChildrenOfItem: nil] == 2 &&
          [[[[table dataSource] outlineView: table
                  objectValueForTableColumn: [table outlineTableColumn]
                                     byItem: toolGroup] string]
              isEqual: @"Build tools (1 issue)"],
      @"Tool messages without a source file have their own group");

  NSAttributedString *toolDisplay =
      [[[controller valueForKeyPath: @"_issues._buildIssues"] objectAtIndex: 1]
          objectForKey: @"display"];
  testAssert (
      colorMatches ([toolDisplay attribute: NSForegroundColorAttributeName
                                   atIndex: 0
                            effectiveRange: NULL],
                    0, 1, 0),
      @"New tool errors use the configured severity color");

  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 2]
      byExtendingSelection: NO];
  testAssert (NSMaxRange ([document selectedRange]) <=
                  [[document content] length],
              @"Outdated diagnostic positions are clamped to the source");
  [controller buildSystem: build
         didReceiveOutput: @"Issue Source.m:2:3: error: runtime text\n"];
  testAssert ([table numberOfRows] == 6,
              @"Runtime output does not become a build issue");
  [controller buildSystem: build stoppedAtFile: source line: 2];
  testAssert (
      [[document selectedText] isEqual: @"  invalidSymbol();"],
      @"Debugger stop selects the source line in the existing editor tab");
  [controller buildSystemDidStartBuild: build];
  [controller
          buildSystem: build
      didReceiveError:
          @"Issue Source.m:2:3: error: repeated\nIssue Source.m:2:3: error: repeated\n"];
  sourceGroup = [table itemAtRow: 0];
  testAssert ([table numberOfRows] == 4 &&
                  [table itemAtRow: 2] != [table itemAtRow: 3],
              @"Identical diagnostics remain distinct outline items");
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 3]
      byExtendingSelection: NO];
  id selectedIssue = [table itemAtRow: 3];
  [document setSelectedRange: NSMakeRange (0, 0)];
  [controller buildSystem: build
          didReceiveError: @"Other/Issue Source.m:1: warning: another file\n"];
  testAssert (
      [[table dataSource] outlineView: table numberOfChildrenOfItem: nil] == 2 &&
          [table itemAtRow: [table selectedRow]] == selectedIssue &&
          [document selectedRange].location == 0,
      @"Streaming output separates equal basenames and preserves selection without renavigating");
  [table collapseItem: sourceGroup];
  [controller buildSystem: build
          didReceiveError: @"Issue Source.m:1: note: later note\n"];
  testAssert (![table isItemExpanded: sourceGroup] &&
                  [[table dataSource] outlineView: table
                           numberOfChildrenOfItem: sourceGroup]
                      == 2,
              @"New diagnostics preserve the user's collapsed file groups");
  [YCodePreferences setIssueColor: [NSColor cyanColor] forSeverity: @"note"];
  testAssert (![table isItemExpanded: sourceGroup],
              @"Changing issue colors preserves collapsed groups");
  [table expandItem: sourceGroup];
  testAssert (
      [table numberOfRows] == 9,
      @"Expanding a group reveals diagnostics received while collapsed");
  [controller buildSystemDidFinishBuild: build success: NO];
  [controller buildSystemDidStartBuild: build];
  [controller
          buildSystem: build
      didReceiveError:
          @"Issue Source.m:1: remark: detail\nIssue Source.m:1: warning: caution\nIssue Source.m:1: fatal error: fatal\n"];
  sourceGroup = [table itemAtRow: 0];
  id errorsGroup = [[table dataSource] outlineView: table
                                             child: 0
                                            ofItem: sourceGroup];
  id notesGroup = [[table dataSource] outlineView: table
                                            child: 2
                                           ofItem: sourceGroup];
  testAssert (
      [[[[table dataSource] outlineView: table
              objectValueForTableColumn: [table outlineTableColumn]
                                 byItem: errorsGroup] string]
          isEqual: @"Errors (1 issue)"]
          && [[[[table dataSource] outlineView: table
                     objectValueForTableColumn: [table outlineTableColumn]
                                        byItem: notesGroup] string]
              isEqual: @"Notes (1 issue)"],
      @"Severity order is independent of arrival order; fatal errors and remarks use their matching categories");
  [table collapseItem: errorsGroup];
  [controller buildSystem: build
          didReceiveError: @"Issue Source.m:1: error: another error\n"];
  testAssert (
      ![table isItemExpanded: errorsGroup] && [table isItemExpanded: sourceGroup]
          && [[table dataSource] outlineView: table
                      numberOfChildrenOfItem: errorsGroup]
                 == 2,
      @"Collapsed severity groups stay collapsed as matching diagnostics arrive");
  [table collapseItem: sourceGroup];
  [YCodePreferences setIssueColor: [NSColor magentaColor] forSeverity: @"error"];
  [table expandItem: sourceGroup];
  NSAttributedString *errorTitle =
      [[table dataSource] outlineView: table
            objectValueForTableColumn: [table outlineTableColumn]
                               byItem: errorsGroup];
  testAssert (
      ![table isItemExpanded: errorsGroup] && [table isItemExpanded: notesGroup]
          && colorMatches ([errorTitle attribute: NSForegroundColorAttributeName
                                         atIndex: 0
                                  effectiveRange: NULL],
                           1, 0, 1),
      @"Severity collapse state survives parent collapse and preference changes, and headings use configured colors");
  [controller buildSystemDidFinishBuild: build success: NO];
  [controller setProject: nil];
  testAssert ([table numberOfRows] == 0,
              @"Switching projects clears all outline groups");
  [controller close];
  [controller release];
  [project close];
  [project release];
  if (savedIssueColors)
    [defaults setObject: savedIssueColors forKey: @"YCodeIssueColors"];
  else
    [defaults removeObjectForKey: @"YCodeIssueColors"];
  [savedIssueColors release];
  if (savedPanelHeight)
    [defaults setObject: savedPanelHeight forKey: @"YCodeBottomPanelHeight"];
  else
    [defaults removeObjectForKey: @"YCodeBottomPanelHeight"];
  [savedPanelHeight release];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeIssueColorsDidChangeNotification
                    object: nil];
}
