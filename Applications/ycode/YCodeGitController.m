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

#import <objc/runtime.h>
#import "YCodeGitController.h"
#import "YCodeGitParser.h"
#import "YCodeGitRepository.h"
#import "YCodeWindowController.h"
#import "YCodeProject.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodePreferences.h"
#import "YCodeANSITranscript.h"
#import "YCodeTerminalView.h"
#import "YCodeGitTask.h"
#import "YCodeGitControllerPrivate.h"
#import "YCodeGitConflictController.h"
#import "YCodeGitHubController.h"

#ifndef _WIN32
#include <signal.h>
#include <unistd.h>
#endif

NSTextField *
YCGitLabel (NSView *parent, NSRect frame, NSString *text)
{
  NSTextField *label = AUTORELEASE ([[NSTextField alloc] initWithFrame: frame]);
  [label setEditable: NO];
  [label setSelectable: YES];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [label setStringValue: text];
  [parent addSubview: label];
  return label;
}

BOOL
YCGitUnmerged (NSString *status)
{
  return [status rangeOfString: @"U"].location != NSNotFound ||
         [status isEqual: @"AA"] || [status isEqual: @"DD"];
}

/* Each table row contains one commit. Paths meet at the row boundaries, so
   joins and splits remain connected while the table scrolls or resizes. */
@interface YCGitGraphCell : NSCell
{
  NSDictionary *_graph;
}

@end

@implementation YCGitGraphCell
- (void) setObjectValue: (id)value
{
  ASSIGN (_graph, value);
}

- (id) objectValue
{
  return _graph;
}

- (id) copyWithZone: (NSZone *)zone
{
  YCGitGraphCell *copy = [super copyWithZone: zone];
  copy->_graph = [_graph retain];
  return copy;
}

- (void) dealloc
{
  RELEASE (_graph);
  [super dealloc];
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)view
{
  if (![_graph isKindOfClass: [NSDictionary class]])
    return;
  CGFloat top = [view isFlipped] ? NSMinY (frame) : NSMaxY (frame);
  CGFloat bottom = [view isFlipped] ? NSMaxY (frame) : NSMinY (frame);
  CGFloat middle = NSMidY (frame);
  NSArray *colors =
      [NSArray arrayWithObjects: [NSColor colorWithCalibratedRed: 0.20
                                                          green: 0.65
                                                           blue: 0.95
                                                          alpha: 1],
                                [NSColor colorWithCalibratedRed: 0.95
                                                          green: 0.55
                                                           blue: 0.20
                                                          alpha: 1],
                                [NSColor colorWithCalibratedRed: 0.35
                                                          green: 0.75
                                                           blue: 0.45
                                                          alpha: 1],
                                [NSColor colorWithCalibratedRed: 0.75
                                                          green: 0.45
                                                           blue: 0.90
                                                          alpha: 1],
                                nil];
  NSEnumerator *edges = [[_graph objectForKey: @"edges"] objectEnumerator];
  NSDictionary *edge;
  [NSGraphicsContext saveGraphicsState];
  NSRectClip (frame);
  while ((edge = [edges nextObject]))
    {
      NSUInteger from = [[edge objectForKey: @"from"] unsignedIntegerValue];
      NSUInteger to = [[edge objectForKey: @"to"] unsignedIntegerValue];
      NSString *kind = [edge objectForKey: @"kind"];
      CGFloat x1 = NSMinX (frame) + 12 + from * 18;
      CGFloat x2 = NSMinX (frame) + 12 + to * 18;
      CGFloat y1 = [kind isEqual: @"parent"] ? middle : top;
      CGFloat y2 = [kind isEqual: @"incoming"] ? middle : bottom;
      NSColor *edgeColor = [colors
          objectAtIndex: [[edge objectForKey: @"color"] unsignedIntegerValue] %
                        [colors count]];
      [edgeColor set];
      NSBezierPath *path = [NSBezierPath bezierPath];
      [path setLineWidth: 2];
      [path moveToPoint: NSMakePoint (x1, y1)];
      [path curveToPoint: NSMakePoint (x2, y2)
           controlPoint1: NSMakePoint (x1, (y1 + y2) / 2)
           controlPoint2: NSMakePoint (x2, (y1 + y2) / 2)];
      [path stroke];
    }
  NSUInteger lane = [[_graph objectForKey: @"lane"] unsignedIntegerValue];
  NSRect node = NSMakeRect (NSMinX (frame) + 8 + lane * 18, middle - 4, 8, 8);
  NSColor *nodeColor = [colors
      objectAtIndex: [[_graph objectForKey: @"color"] unsignedIntegerValue] %
                    [colors count]];
  [nodeColor set];
  [[NSBezierPath bezierPathWithOvalInRect: node] fill];
  [[NSColor controlBackgroundColor] set];
  NSBezierPath *outline = [NSBezierPath bezierPathWithOvalInRect: node];
  [outline setLineWidth: 1];
  [outline stroke];
  [NSGraphicsContext restoreGraphicsState];
}

@end

@interface YCodeGitController (Internal)
- (void) setDetailsOutput: (NSString *)output;
- (BOOL) readHistoryCount;
- (void) preparePushForSharing: (BOOL)sharing;
- (BOOL) usesProgressTerminal;
- (void) showProgressTerminal;
- (NSArray *) repositoryDocuments;
- (BOOL) finishExtendedOperation: (NSString *)operation
                         output: (NSString *)output;
- (void) receivedConflictStage: (NSString *)output;
@end

@implementation YCodeGitController
- (BOOL) closed
{
  return _closed;
}

- (YCodeEditorController *) editorController
{
  return [_owner editorController];
}

- (NSString *) root
{
  return [_repository root];
}

- (NSString *) directory
{
  return [_repository directory];
}

- (NSArray *) remotes
{
  return [_repository remotes];
}

- (NSArray *) entries
{
  return [_repository entries];
}

- (NSTableView *) table
{
  return _table;
}

- (NSTextField *) status
{
  return _status;
}

- (id) initWithWindowController: (YCodeWindowController *)owner
{
  if ((self = [super init]))
    {
      _github = [[YCodeGitHubController alloc] initWithOwner: self];
      _conflicts = [[YCodeGitConflictController alloc] initWithOwner: self];
      _command = [[YCodeGitTask alloc] initWithOwner: self];
      _owner = owner;
      _repository = [[YCodeGitRepository alloc]
          initWithDirectory: [[owner project] projectDirectoryPath]];
      _buttons = [NSMutableArray new];
      _panel = [[NSPanel alloc]
          initWithContentRect: NSMakeRect (100, 80, 1000, 900)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                              | NSResizableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_panel setReleasedWhenClosed: NO];
      [_panel setTitle: @"Source Control"];
      [_panel setDelegate: (id)self];
      [_panel setMinSize: NSMakeSize (1000, 780)];
      NSView *content = [_panel contentView];
      NSArray *titles =
          [NSArray arrayWithObjects: @"Refresh", @"Open File", @"Diff",
                                    @"Staged Diff", @"Stage", @"Unstage",
                                    @"Revert…", @"History", @"Cancel", nil];
      NSArray *actions =
          [NSArray arrayWithObjects: @"refresh:", @"openFile:", @"diff:",
                                    @"stagedDiff:", @"stage:", @"unstage:",
                                    @"revert:", @"history:", @"cancel:", nil];
      NSUInteger i;
      for (i = 0; i < [titles count]; i++)
        {
          NSButton *button = AUTORELEASE ([[NSButton alloc]
              initWithFrame: NSMakeRect (12 + i * 108, 854, 104, 30)]);
          [button setTitle: [titles objectAtIndex: i]];
          [button setBezelStyle: NSRoundedBezelStyle];
          [button setTarget: self];
          [button setAction: NSSelectorFromString ([actions objectAtIndex: i])];
          [button setAutoresizingMask: NSViewMinYMargin];
          [content addSubview: button];
          [_buttons addObject: button];
        }
      NSArray *extraTitles = [NSArray
          arrayWithObjects: @"Fetch", @"Pull (FF only)", @"Save Remote",
                           @"Set Upstream", @"New Branch", @"Switch Branch",
                           @"Conflicts", @"Merge View", nil];
      NSArray *extraActions = [NSArray
          arrayWithObjects: @"fetch:", @"pull:", @"saveRemote:",
                           @"setUpstream:", @"createBranch:", @"switchBranch:",
                           @"conflicts:", @"reviewConflict:", nil];
      for (i = 0; i < [extraTitles count]; i++)
        {
          NSButton *button = AUTORELEASE ([[NSButton alloc]
              initWithFrame: NSMakeRect (12 + i * 122, 816, 118, 30)]);
          [button setTitle: [extraTitles objectAtIndex: i]];
          [button setBezelStyle: NSRoundedBezelStyle];
          [button setTarget: self];
          [button
              setAction: NSSelectorFromString ([extraActions objectAtIndex: i])];
          [button setAutoresizingMask: NSViewMinYMargin];
          [content addSubview: button];
          [_buttons addObject: button];
        }
      YCGitLabel (content, NSMakeRect (12, 794, 150, 18), @"Remote name");
      YCGitLabel (content, NSMakeRect (172, 794, 330, 18),
                  @"Remote URL (Save Remote to apply)");
      YCGitLabel (content, NSMakeRect (512, 794, 230, 18),
                  @"Local branch (select or enter new)");
      YCGitLabel (content, NSMakeRect (752, 794, 236, 18),
                  @"Remote branch (blank = current)");
      _remote =
          [[NSComboBox alloc] initWithFrame: NSMakeRect (12, 764, 150, 26)];
      [_remote setTarget: self];
      [_remote setAction: @selector (remoteChanged:)];
      [_remote setDelegate: (id)self];
      _remoteURL =
          [[NSTextField alloc] initWithFrame: NSMakeRect (172, 764, 330, 26)];
      _branch =
          [[NSComboBox alloc] initWithFrame: NSMakeRect (512, 764, 230, 26)];
      _upstream =
          [[NSTextField alloc] initWithFrame: NSMakeRect (752, 764, 236, 26)];
      [_upstream setDelegate: (id)self];
      [_upstream setTarget: self];
      [_upstream setAction: @selector (destinationChanged:)];
      [content addSubview: _remote];
      [content addSubview: _remoteURL];
      [content addSubview: _branch];
      [content addSubview: _upstream];
      _summary =
          [YCGitLabel (content, NSMakeRect (12, 722, 976, 38),
                       @"Refresh to read branch and remote state.") retain];
      _scope = [YCGitLabel (
          content, NSMakeRect (12, 696, 976, 22),
          @"Commit All saves and commits the ENTIRE repository, regardless of selection or partial staging.")
          retain];
      _historyView =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (12, 440, 150, 30)
                                     pullsDown: NO];
      [_historyView
          addItemsWithTitles: [NSArray arrayWithObjects: @"Changes", @"History",
                                                       nil]];
      [_historyView setTarget: self];
      [_historyView setAction: @selector (historyViewChanged:)];
      [content addSubview: _historyView];
      _historyScope =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (174, 440, 205, 30)
                                     pullsDown: NO];
      [_historyScope
          addItemsWithTitles: [NSArray arrayWithObjects: @"Current Branch",
                                                       @"All Branches", nil]];
      [_historyScope setTarget: self];
      [_historyScope setAction: @selector (historyScopeChanged:)];
      [content addSubview: _historyScope];
      _historyRows = [NSArray new];
      YCGitLabel (content, NSMakeRect (394, 443, 65, 24), @"Commits:");
      _historyCount =
          [[NSTextField alloc] initWithFrame: NSMakeRect (460, 443, 85, 24)];
      [_historyCount setTarget: self];
      [_historyCount setAction: @selector (historyCountChanged:)];
      [[_historyCount cell] setSendsActionOnEndEditing: NO];
      [_historyCount
          setToolTip:
              @"Number of commits to load (1–100000). Press Return or Apply."];
      [content addSubview: _historyCount];
      NSButton *applyCount = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (553, 440, 105, 30)]);
      [applyCount setTitle: @"Apply"];
      [applyCount setBezelStyle: NSRoundedBezelStyle];
      [applyCount setTarget: self];
      [applyCount setAction: @selector (historyCountChanged:)];
      [content addSubview: applyCount];
      [_buttons addObject: applyCount];
      for (i = 0; i < 2; i++)
        {
          NSButton *button = AUTORELEASE ([[NSButton alloc]
              initWithFrame: NSMakeRect (674 + i * 160, 440, 154, 30)]);
          [button setTitle: i ? @"More History" : @"Show Commit"];
          [button setTarget: self];
          [button setAction: i ? @selector (moreHistory:)
                              : @selector (showCommit:)];
          [button setBezelStyle: NSRoundedBezelStyle];
          [content addSubview: button];
          [_buttons addObject: button];
        }
      NSInteger savedCount = [[NSUserDefaults standardUserDefaults]
          integerForKey: @"YCodeGitHistoryCommitCount"];
      _historyLimit = savedCount > 0 && savedCount <= 100000 ? savedCount : 50;
      [_historyCount setIntegerValue: _historyLimit];
      NSScrollView *scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 480, 976, 210)]);
      [scroll setHasVerticalScroller: YES];
      [scroll setHasHorizontalScroller: YES];
      [scroll setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      _table = [[NSTableView alloc] initWithFrame: [scroll bounds]];
      NSTableColumn *column
          = AUTORELEASE ([[NSTableColumn alloc] initWithIdentifier: @"status"]);
      [[column headerCell] setStringValue: @"Index / Worktree"];
      [column setWidth: 120];
      [column setEditable: NO];
      [_table addTableColumn: column];
      column
          = AUTORELEASE ([[NSTableColumn alloc] initWithIdentifier: @"path"]);
      [[column headerCell]
          setStringValue:
              @"Repository-relative path (double-click to edit / resolve conflicts)"];
      [column setWidth: 730];
      [column setEditable: NO];
      [_table addTableColumn: column];
      [_table setAllowsMultipleSelection: YES];
      [_table setDataSource: self];
      [_table setDelegate: self];
      [_table setTarget: self];
      [_table setDoubleAction: @selector (openFile:)];
      [scroll setDocumentView: _table];
      [content addSubview: scroll];
      scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 480, 976, 210)]);
      [scroll setHasVerticalScroller: YES];
      [scroll setHasHorizontalScroller: YES];
      [scroll setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      _history = [[NSTableView alloc] initWithFrame: [scroll bounds]];
      NSArray *historyKeys =
          [NSArray arrayWithObjects: @"graph", @"subject", @"refs", @"author",
                                    @"date", @"hash", nil];
      NSArray *historyTitles =
          [NSArray arrayWithObjects: @"Graph", @"Commit", @"Branches / Tags",
                                    @"Author", @"Date", @"Commit ID", nil];
      CGFloat widths[] = { 110, 300, 210, 140, 100, 90 };
      for (i = 0; i < [historyKeys count]; i++)
        {
          column = AUTORELEASE ([[NSTableColumn alloc]
              initWithIdentifier: [historyKeys objectAtIndex: i]]);
          [[column headerCell] setStringValue: [historyTitles objectAtIndex: i]];
          [column setEditable: NO];
          [column setWidth: widths[i]];
          if (i == 0)
            [column setDataCell: AUTORELEASE ([YCGitGraphCell new])];
          [_history addTableColumn: column];
        }
      [_history setDataSource: self];
      [_history setDelegate: self];
      [_history setAllowsEmptySelection: YES];
      [_history setRowHeight: 24];
      [_history setIntercellSpacing: NSMakeSize (3, 0)];
      [_history setTarget: self];
      [_history setDoubleAction: @selector (showCommit:)];
      [scroll setDocumentView: _history];
      [content addSubview: scroll];
      [scroll setHidden: YES];
      scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 194, 976, 240)]);
      [scroll setHasVerticalScroller: YES];
      [scroll setHasHorizontalScroller: YES];
      [scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      _details = [[NSTextView alloc] initWithFrame: [scroll bounds]];
      [_details setEditable: NO];
      [_details setFont: [YCodePreferences terminalFont]];
      [_details setBackgroundColor: [YCodePreferences terminalBackgroundColor]];
      [_details setTextColor: [YCodePreferences terminalForegroundColor]];
      [_details setTextContainerInset: NSMakeSize (10, 8)];
      [scroll setBackgroundColor: [YCodePreferences terminalBackgroundColor]];
      [_details setAutoresizingMask: NSViewWidthSizable];
      [scroll setDocumentView: _details];
      [content addSubview: scroll];
      _progress = [[YCodeTerminalView alloc] initWithFrame: [scroll frame]];
      [_progress setHidden: YES];
      [content addSubview: _progress];
      _message =
          [[NSTextField alloc] initWithFrame: NSMakeRect (12, 158, 976, 26)];
      [[_message cell]
          setPlaceholderString: @"Commit subject — all repository changes"];
      [_message setTarget: self];
      [_message setAction: @selector (commit:)];
      [[_message cell] setSendsActionOnEndEditing: NO];
      [_message setAutoresizingMask: NSViewWidthSizable];
      [content addSubview: _message];
      NSScrollView *bodyScroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 64, 650, 64)]);
      [bodyScroll setHasVerticalScroller: YES];
      [bodyScroll setAutoresizingMask: NSViewWidthSizable];
      _body = [[NSTextView alloc] initWithFrame: [bodyScroll bounds]];
      YCGitLabel (content, NSMakeRect (12, 132, 650, 20),
                  @"Commit body (optional; multiple lines)");
      [_body setRichText: NO];
      [_body setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [_body
          setToolTip:
              @"Optional multiline commit body. The field above is the subject."];
      [bodyScroll setDocumentView: _body];
      [content addSubview: bodyScroll];
      NSButton *commit = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (678, 110, 310, 30)]);
      [commit setTitle: @"Commit All Changes"];
      [commit setBezelStyle: NSRoundedBezelStyle];
      [commit setTarget: self];
      [commit setAction: @selector (commit:)];
      [commit setAutoresizingMask: NSViewMinXMargin];
      [content addSubview: commit];
      [_buttons addObject: commit];
      NSButton *push = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (678, 70, 100, 30)]);
      [push setTitle: @"Push"];
      [push setBezelStyle: NSRoundedBezelStyle];
      [push setTarget: self];
      [push setAction: @selector (push:)];
      [push setAutoresizingMask: NSViewMinXMargin];
      [content addSubview: push];
      [_buttons addObject: push];
      NSButton *share = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (786, 70, 202, 30)]);
      [share setTitle: @"Share on GitHub…"];
      [share setBezelStyle: NSRoundedBezelStyle];
      [share setTarget: self];
      [share setAction: @selector (shareOnGitHub:)];
      [share setAutoresizingMask: NSViewMinXMargin];
      [content addSubview: share];
      [_buttons addObject: share];
      _status =
          [[NSTextField alloc] initWithFrame: NSMakeRect (12, 8, 976, 48)];
      [_status setEditable: NO];
      [_status setSelectable: NO];
      [_status setBezeled: NO];
      [_status setDrawsBackground: NO];
      [_status setAutoresizingMask: NSViewWidthSizable];
      [content addSubview: _status];
      NSEnumerator *views = [[content subviews] objectEnumerator];
      NSView *view;
      while ((view = [views nextObject]))
        if (NSMinY ([view frame]) >= 440)
          [view
              setAutoresizingMask: [view autoresizingMask] | NSViewMinYMargin];
      [_panel setInitialFirstResponder: _table];
      [self updateControls];
    }
  return self;
}

- (void) dealloc
{
  [self close];
  [_panel release];
  [_table release];
  [_details release];
  [_progress release];
  [_message release];
  [_status release];
  [_buttons release];
  [_repository release];
  [_operation release];
  [_pendingPaths release];
  [_commitMessage release];
  [_body release];
  [_summary release];
  [_scope release];
  [_remote release];
  [_remoteURL release];
  [_branch release];
  [_upstream release];
  [_history setDelegate: nil];
  [_history setDataSource: nil];
  [_history release];
  [_historyView release];
  [_historyScope release];
  [_historyCount release];
  [_historyRows release];
  [_nextArguments release];
  [_nextOperation release];
  [_reviewPaths release];
  [_reviewOutput release];
  RELEASE (_command);
  RELEASE (_conflicts);
  RELEASE (_github);
  [super dealloc];
}

- (void) show
{
  _closed = NO;
  [_table setDataSource: self];
  [_table setDelegate: self];
  [_table setTarget: self];
  [_panel makeKeyAndOrderFront: nil];
  [self refresh: nil];
}

- (void) stopGit
{
  _continueSharing = NO;
  _closed = YES;
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [_command stop];
  [_conflicts close];
  [_table setDataSource: nil];
  [_table setDelegate: nil];
  [_table setTarget: nil];
}

- (void) close
{
  [self stopGit];
  [_panel close];
}

- (BOOL) isBusy
{
  return [_command isBusy];
}

- (void) updateControls
{
  NSEnumerator *buttons = [_buttons objectEnumerator];
  NSButton *button;
  while ((button = [buttons nextObject]) != nil)
    {
      SEL action = [button action];
      BOOL enabled = ![_command isBusy]
                     && ([_repository root] != nil
                         || sel_isEqual (action, @selector (refresh:))
                         || sel_isEqual (action, @selector (shareOnGitHub:)));
      if (sel_isEqual (action, @selector (cancel:)))
        enabled = [_command isBusy] || _continueSharing;
      if (sel_isEqual (action, @selector (commit:)))
        [button setTitle: _continueSharing ? @"Commit All and Continue…"
                                          : @"Commit All Changes"];
      if (_continueSharing && sel_isEqual (action, @selector (shareOnGitHub:)))
        enabled = NO;
      if (sel_isEqual (action, @selector (stage:))
          || sel_isEqual (action, @selector (unstage:))
          || sel_isEqual (action, @selector (openFile:))
          || sel_isEqual (action, @selector (revert:)))
        enabled = enabled && [_table numberOfSelectedRows] > 0;
      if (sel_isEqual (action, @selector (showCommit:))
          || sel_isEqual (action, @selector (moreHistory:))
          || sel_isEqual (action, @selector (historyCountChanged:)))
        enabled = enabled && [_historyView indexOfSelectedItem] == 1
                  && (!sel_isEqual (action, @selector (showCommit:)) ||
                      [_history selectedRow] >= 0);
      [button setEnabled: enabled];
    }
  [_message setEnabled: ![_command isBusy]];
  [_body setEditable: ![_command isBusy]];
  [_remote setEnabled: ![_command isBusy]];
  [_remoteURL setEnabled: ![_command isBusy]];
  [_branch setEnabled: ![_command isBusy]];
  [_upstream setEnabled: ![_command isBusy]];
  [_historyView setEnabled: ![_command isBusy]];
  [_historyCount setEnabled: ![_command isBusy] &&
                            [_historyView indexOfSelectedItem] == 1];
  [_historyScope setEnabled: ![_command isBusy] &&
                            [_historyView indexOfSelectedItem] == 1];
}

/* Read HEAD directly so cursor updates never launch a process or wait for Git.
   A gitfile is used by linked worktrees and submodules. */
+ (NSString *) branchForDirectory: (NSString *)directory
{
  return [YCodeGitRepository branchForDirectory: directory];
}

+ (NSArray *) entriesFromStatusData: (NSData *)data
{
  return [YCodeGitParser entriesFromStatusData: data];
}

- (NSArray *) repositoryDocuments
{
  NSMutableSet *documents =
      [NSMutableSet setWithArray: [[_owner editorController] openDocuments]];
  NSEnumerator *windows = [[NSApp windows] objectEnumerator];
  NSWindow *window;
  while ((window = [windows nextObject]))
    {
      id controller = [window windowController];
      if ([controller isKindOfClass: [YCodeWindowController class]])
        [documents
            addObjectsFromArray: [[controller editorController] openDocuments]];
    }
  NSMutableArray *result = [NSMutableArray array];
  NSString *prefix = [[[_repository root] stringByResolvingSymlinksInPath]
      stringByAppendingString: @"/"];
  NSEnumerator *enumerator = [documents objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [enumerator nextObject]))
    if ([[[document filePath] stringByResolvingSymlinksInPath]
            hasPrefix: prefix])
      [result addObject: document];
  return result;
}

- (NSString *) selectedRemoteBranch
{
  NSString *branch = [_upstream stringValue];
  if (![branch length])
    branch = [[self class] branchForDirectory: [_repository root]];
  return branch;
}

- (void) updateSummary
{
  NSString *branch = [self selectedRemoteBranch];
  [_summary
      setStringValue:
          [NSString
              stringWithFormat:
                  @"%@\nPush destination: %@ → %@ (%@)",
                  [_repository branchSummary] ? [_repository branchSummary]
                                              : @"Branch state not loaded",
                  [_remote stringValue],
                  branch ? branch : @"detached HEAD — choose a branch",
                  [_repository pushURL]
                      ? [_repository pushURL]
                      : @"URL not loaded; select a configured remote and press Return"]];
}

- (void) windowWillClose: (NSNotification *)notification
{
  if ([notification object] == _panel && !_closed)
    [self stopGit];
}

- (void) controlTextDidChange: (NSNotification *)notification
{
  if ([notification object] == _remote)
    [_repository setPushURL: nil];
  [self updateSummary];
}

- (IBAction) destinationChanged: (id)sender
{
  [self updateSummary];
}

- (void) comboBoxSelectionDidChange: (NSNotification *)notification
{
  if ([notification object] == _remote && ![_command isBusy])
    [self performSelector: @selector (remoteChanged:)
               withObject: nil
               afterDelay: 0];
}

- (BOOL) hasRemoteSelection
{
  if (![[_remote stringValue] length] ||
      [[_remote stringValue] hasPrefix: @"-"])
    {
      [_status setStringValue: @"Enter or select a remote name first."];
      return NO;
    }
  return YES;
}

- (IBAction) remoteChanged: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed)
    return;
  [_repository setPushURL: nil];
  [self updateSummary];
  if (![[_repository remotes] containsObject: [_remote stringValue]])
    {
      [_remoteURL setStringValue: @""];
      [_status
          setStringValue:
              @"Ready. Enter a remote name and URL, then Save Remote to enable synchronization."];
      if ([_historyView indexOfSelectedItem] == 1)
        [self history: nil];
      return;
    }
  [self runArguments: [NSArray arrayWithObjects: @"remote", @"get-url", @"--",
                                               [_remote stringValue], nil]
           operation: @"remote URL"];
}

- (IBAction) saveRemote: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed
      || ![self hasRemoteSelection])
    return;
  NSString *url = [_remoteURL stringValue];
  if (![url length] || [url hasPrefix: @"-"])
    {
      [_status setStringValue: @"Enter a repository URL or path first."];
      return;
    }
  [self
      runArguments: [NSArray
                       arrayWithObjects: @"remote",
                                        [[_repository remotes]
                                            containsObject: [_remote
                                                               stringValue]]
                                            ? @"set-url"
                                            : @"add",
                                        @"--", [_remote stringValue], url, nil]
         operation: @"save remote"];
}

- (IBAction) fetch: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed
      || ![self hasRemoteSelection])
    return;
  [self runArguments: [NSArray arrayWithObjects: @"fetch", @"--progress", @"--",
                                               [_remote stringValue], nil]
           operation: @"fetch"];
}

- (BOOL) editorsAreSaved
{
  NSEnumerator *enumerator = [[self repositoryDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [enumerator nextObject]))
    if ([document isModified])
      {
        [_status
            setStringValue:
                @"Save repository files in all project windows before updating or switching branches."];
        return NO;
      }
  return YES;
}

- (void) checkCleanBefore: (NSArray *)arguments operation: (NSString *)operation
{
  if (![self editorsAreSaved])
    return;
  ASSIGN (_nextArguments, arguments);
  ASSIGN (_nextOperation, operation);
  [self runArguments: [NSArray arrayWithObjects: @"status", @"--porcelain=v1",
                                               @"-z", @"--untracked-files=all",
                                               nil]
           operation: @"check clean"];
}

- (IBAction) pull: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed
      || ![self hasRemoteSelection])
    return;
  NSString *branch = [self selectedRemoteBranch];
  if (![[self class] branchForDirectory: [_repository root]] || ![branch length]
      || [branch hasPrefix: @"-"])
    {
      [_status
          setStringValue:
              @"Switch to a local branch and choose a remote branch before pulling."];
      return;
    }
  [self
      checkCleanBefore: [NSArray
                           arrayWithObjects: @"pull", @"--ff-only",
                                            @"--no-rebase", @"--no-autostash",
                                            @"--progress", @"--",
                                            [_remote stringValue], branch, nil]
             operation: @"pull"];
}

- (IBAction) setUpstream: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed
      || ![self hasRemoteSelection])
    return;
  NSString *branch = [self selectedRemoteBranch];
  if (![branch length]
      || ![[self class] branchForDirectory: [_repository root]])
    {
      [_status setStringValue: @"Switch to a local branch first."];
      return;
    }
  [self
      runArguments: [NSArray
                       arrayWithObjects:
                           @"branch",
                           [@"--set-upstream-to="
                               stringByAppendingString:
                                   [NSString
                                       stringWithFormat: @"%@/%@",
                                                        [_remote stringValue],
                                                        branch]],
                           nil]
         operation: @"set upstream"];
}

- (void) changeBranchCreating: (BOOL)create
{
  if ([_command isBusy] || ![_repository root] || _closed)
    return;
  NSString *branch = [_branch stringValue];
  if (![branch length] || [branch hasPrefix: @"-"])
    {
      [_status setStringValue: @"Enter a local branch name first."];
      return;
    }
  NSArray *args
      = create ? [NSArray arrayWithObjects: @"switch", @"-c", branch, nil]
               : [NSArray arrayWithObjects: @"switch", @"--no-guess", @"--",
                                           branch, nil];
  [self checkCleanBefore: args operation: @"switch branch"];
}

- (IBAction) createBranch: (id)sender
{
  [self changeBranchCreating: YES];
}

- (IBAction) switchBranch: (id)sender
{
  [self changeBranchCreating: NO];
}

- (IBAction) conflicts: (id)sender
{
  if ([_command isBusy])
    return;
  NSMutableIndexSet *selection = [NSMutableIndexSet indexSet];
  NSUInteger i;
  for (i = 0; i < [[_repository entries] count]; i++)
    if (YCGitUnmerged (
            [[[_repository entries] objectAtIndex: i] objectForKey: @"status"]))
      [selection addIndex: i];
  [_table selectRowIndexes: selection byExtendingSelection: NO];
  if ([selection count])
    [_table scrollRowToVisible: [selection firstIndex]];
  [_status
      setStringValue:
          [NSString
              stringWithFormat:
                  @"%lu conflicted files selected. Select one and choose Merge View; save and Stage its resolution when ready.",
                  (unsigned long)[selection count]]];
}

- (IBAction) showCommit: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed)
    return;
  NSInteger row = [_history selectedRow];
  NSString *hash = row >= 0 && (NSUInteger)row < [_historyRows count]
                       ? [[_historyRows objectAtIndex: row]
                             objectForKey: @"hash"]
                       : nil;
  if (![hash length])
    return;
  [self
      runArguments: [NSArray
                       arrayWithObjects: @"show", @"--format=fuller", @"--stat",
                                        @"--patch", @"--no-ext-diff",
                                        @"--no-textconv", hash, @"--", nil]
         operation: @"commit review"];
}

- (IBAction) moreHistory: (id)sender
{
  if ([_command isBusy])
    return;
  if (![self readHistoryCount])
    return;
  [_historyCount setIntegerValue: MIN (_historyLimit * 2, 100000)];
  [self history: nil];
}

- (void) nextNewFileDiff
{
  if (![_reviewPaths count])
    {
      [self setDetailsOutput: _reviewOutput];
      [self colorDiff];
      [_status
          setStringValue:
              @"Review complete. New files are included; Commit All includes every repository change regardless of this selection."];
      return;
    }
  NSString *path = [[[_reviewPaths objectAtIndex: 0] retain] autorelease];
  [_reviewPaths removeObjectAtIndex: 0];
#ifdef _WIN32
  NSString *empty = @"NUL";
#else
  NSString *empty = @"/dev/null";
#endif
  [self runArguments: [NSArray arrayWithObjects: @"diff", @"--no-index",
                                               @"--no-ext-diff",
                                               @"--no-textconv", @"--", empty,
                                               path, nil]
           operation: @"new file diff"];
}

- (BOOL) usesProgressTerminal
{
  return [_operation isEqual: @"push"] || [_operation isEqual: @"fetch"] ||
         [_operation isEqual: @"pull"] || [_operation isEqual: @"github create"];
}

- (void) showProgressTerminal
{
  [[_details enclosingScrollView] setHidden: YES];
  [_progress setHidden: NO];
  [_progress resetOutput];
}

- (void) setDetailsOutput: (NSString *)output
{
  if ([self usesProgressTerminal])
    {
      [self showProgressTerminal];
      [_progress consumeData: [output dataUsingEncoding: NSUTF8StringEncoding]];
    }
  else
    {
      [_progress setHidden: YES];
      [[_details enclosingScrollView] setHidden: NO];
    }

  /* Each update contains the complete transcript, including any partial escape
     sequence at its end. Decode afresh so styles cannot leak between commands. */
  YCodeANSITranscript *decoder = [[YCodeANSITranscript alloc]
         initWithFont: [YCodePreferences terminalFont]
      foregroundColor: [YCodePreferences terminalForegroundColor]];
  [[_details textStorage] setAttributedString: [decoder decode: output]];
  [decoder release];
}

- (void) colorDiff
{
  NSString *text = [_details string];
  NSTextStorage *storage = [_details textStorage];
  [storage addAttribute: NSForegroundColorAttributeName
                  value: [YCodePreferences terminalForegroundColor]
                  range: NSMakeRange (0, [text length])];
  NSUInteger offset = 0;
  while (offset < [text length])
    {
      NSRange line = [text lineRangeForRange: NSMakeRange (offset, 0)];
      unichar first = [text characterAtIndex: offset];
      NSColor *color = first == '+'   ? [NSColor colorWithCalibratedRed: 0.1
                                                                green: 0.65
                                                                 blue: 0.25
                                                                alpha: 1]
                       : first == '-' ? [NSColor colorWithCalibratedRed: 0.85
                                                                  green: 0.25
                                                                   blue: 0.2
                                                                  alpha: 1]
                                      : nil;
      if (color)
        [storage addAttribute: NSForegroundColorAttributeName
                        value: color
                        range: line];
      offset = NSMaxRange (line);
    }
}

- (BOOL) finishExtendedOperation: (NSString *)operation output: (NSString *)output
{
  if ([operation isEqual: @"github HEAD"])
    {
      [self
          runArguments: [NSArray arrayWithObjects: @"status", @"--porcelain=v1",
                                                 @"-z",
                                                 @"--untracked-files=all", nil]
             operation: @"github clean"];
      return YES;
    }
  if ([operation isEqual: @"github clean"])
    {
      if ([[_command output] length] || [_command truncated]
          || ![self editorsAreSaved])
        {
          [_status
              setStringValue:
                  @"Save and commit all changes before sharing on GitHub. Ignored files are not uploaded."];
          return YES;
        }
      [self runArguments: [NSArray arrayWithObject: @"remote"]
               operation: @"github remotes"];
      return YES;
    }
  if ([operation isEqual: @"github remotes"])
    {
      if ([_command truncated] ||
          [[output componentsSeparatedByString: @"\n"]
              containsObject: [_github remote]])
        {
          [_status
              setStringValue:
                  @"That remote already exists. Choose another remote name, or use Push for an existing repository."];
          return YES;
        }
      [self runArguments: [NSArray arrayWithObjects: @"auth", @"status",
                                                   @"--hostname",
                                                   @"github.com", nil]
               operation: @"github auth"];
      return YES;
    }
  if ([operation isEqual: @"github auth"])
    {
      [self runArguments: [_github arguments] operation: @"github create"];
      return YES;
    }
  if ([operation isEqual: @"github create"])
    {
      [self setDetailsOutput:
                [@"GitHub repository created and committed history uploaded.\n"
                    stringByAppendingString: output]];
      [_remote setStringValue: [_github remote]];
      [self refresh: nil];
      return YES;
    }
  if ([operation isEqual: @"initialize for sharing"])
    {
      [self runArguments: [NSArray arrayWithObjects: @"rev-parse",
                                                   @"--show-toplevel", nil]
               operation: @"share repository"];
      return YES;
    }
  if ([operation isEqual: @"check clean"])
    {
      if ([[_command output] length] || [_command truncated]
          || ![self editorsAreSaved])
        {
          [_status
              setStringValue:
                  @"Commit or move aside all repository changes, including new files, and save open editors before updating or switching branches."];
          return YES;
        }
      [self runArguments: _nextArguments operation: _nextOperation];
      return YES;
    }
  if ([operation isEqual: @"push destination"] ||
      [operation isEqual: @"share destination"])
    {
      [_repository setPushURL: output];
      [self updateSummary];
      NSString *ref = [[_nextArguments lastObject] substringFromIndex: 5];
      if ([operation isEqual: @"share destination"])
        {
          NSString *url = [_repository pushURL];
          if ([_command truncated] || ![url length] ||
              [url
                  rangeOfCharacterFromSet: [NSCharacterSet newlineCharacterSet]]
                      .location
                  != NSNotFound)
            {
              [_status
                  setStringValue:
                      @"Select a remote with a single push URL before sharing."];
              return YES;
            }
          [_status setStringValue: @"Ready to share committed history."];
          if (![_github confirmPushTo: url
                               branch: [ref substringFromIndex: [@"refs/heads/"
                                                                  length]]])
            return YES;
        }
      [self
          runArguments: [NSArray arrayWithObjects: @"check-ref-format", ref, nil]
             operation: @"validate push branch"];
      return YES;
    }
  if ([operation isEqual: @"validate push branch"])
    {
      [self runArguments: _nextArguments operation: @"push"];
      return YES;
    }
  if ([operation isEqual: @"metadata"])
    {
      [_repository updateMetadata: output];
      [self updateSummary];
      [self
          runArguments: [NSArray arrayWithObjects: @"for-each-ref",
                                                 @"--format=%(refname:short)",
                                                 @"refs/heads/", nil]
             operation: @"branches"];
      return YES;
    }
  if ([operation isEqual: @"branches"])
    {
      [_branch removeAllItems];
      NSEnumerator *lines =
          [[output componentsSeparatedByString: @"\n"] objectEnumerator];
      NSString *line;
      while ((line = [lines nextObject]))
        if ([line length])
          [_branch addItemWithObjectValue: line];
      NSString *current = [[self class] branchForDirectory: [_repository root]];
      [_branch setStringValue: current ? current : @""];
      [self runArguments: [NSArray arrayWithObject: @"remote"]
               operation: @"remotes"];
      return YES;
    }
  if ([operation isEqual: @"remotes"])
    {
      NSString *selected = [[[_remote stringValue] copy] autorelease];
      [_repository updateRemotes: output];
      NSArray *names = [_repository remotes];
      [_remote removeAllItems];
      [_remote addItemsWithObjectValues: names];
      if (![names containsObject: selected])
        selected = [names containsObject: @"origin"]
                       ? @"origin"
                       : ([names count] ? [names objectAtIndex: 0] : @"");
      [_remote setStringValue: selected];
      [self remoteChanged: nil];
      return YES;
    }
  if ([operation isEqual: @"remote URL"])
    {
      [_remoteURL
          setStringValue: [output stringByTrimmingCharactersInSet:
                                     [NSCharacterSet newlineCharacterSet]]];
      [self runArguments: [NSArray arrayWithObjects: @"remote", @"get-url",
                                                   @"--push", @"--",
                                                   [_remote stringValue], nil]
               operation: @"push URL"];
      return YES;
    }
  if ([operation isEqual: @"push URL"])
    {
      [_repository setPushURL: output];
      [self updateSummary];
      [_status
          setStringValue:
              [NSString
                  stringWithFormat:
                      @"%lu changed paths. Ready. Fetch updates ahead/behind counts; Pull permits fast-forwards only.",
                      (unsigned long)[[_repository entries] count]]];
      if ([_historyView indexOfSelectedItem] == 1)
        [self history: nil];
      return YES;
    }
  if ([operation isEqual: @"history"])
    {
      NSInteger selected = [_history selectedRow];
      NSString *previous
          = selected >= 0 && (NSUInteger)selected < [_historyRows count]
                ? [[[_historyRows objectAtIndex: selected]
                      objectForKey: @"hash"] copy]
                : nil;
      _loadingHistory = YES;
      ASSIGN (_historyRows, [_command truncated]
                                ? [NSArray array]
                                : [[self class] historyRowsFromOutput: output]);
      [_history reloadData];
      NSUInteger index, first = NSNotFound, choice = NSNotFound, commits = 0,
                        graphWidth = 0;
      for (index = 0; index < [_historyRows count]; index++)
        {
          NSDictionary *row = [_historyRows objectAtIndex: index];
          graphWidth = MAX (
              graphWidth, [[[row objectForKey: @"graph"] objectForKey: @"width"]
                              unsignedIntegerValue]);
          if ([[row objectForKey: @"hash"] length])
            {
              commits++;
              if (first == NSNotFound)
                first = index;
              if ([[row objectForKey: @"hash"] isEqual: previous])
                choice = index;
            }
        }
      RELEASE (previous);
      [[_history tableColumnWithIdentifier: @"graph"]
          setWidth: MAX (80, graphWidth * 18 + 24)];
      if (choice == NSNotFound)
        choice = first;
      [self setDetailsOutput: @""];
      [_status
          setStringValue:
              [_command truncated]
                  ? @"History exceeded the output limit. No partial graph is shown."
                  : [NSString
                        stringWithFormat:
                            @"%lu commits. Select a commit for details and its patch. Change Commits to set the limit; More History doubles it.",
                            (unsigned long)commits]];
      if (choice != NSNotFound)
        {
          [_history selectRowIndexes: [NSIndexSet indexSetWithIndex: choice]
                byExtendingSelection: NO];
          [_history scrollRowToVisible: choice];
        }
      _loadingHistory = NO;
      if (choice != NSNotFound)
        [self showCommit: nil];
      [self updateControls];
      return YES;
    }
  if ([operation isEqual: @"review diff"] ||
      [operation isEqual: @"new file diff"])
    {
      [_reviewOutput appendString: output];
      if ([_command truncated] || [_reviewOutput length] > 8 * 1024 * 1024)
        {
          [_reviewOutput appendString: @"\n[Review truncated]\n"];
          [_reviewPaths removeAllObjects];
        }
      [self nextNewFileDiff];
      return YES;
    }
  if ([operation isEqual: @"save remote"] || [operation isEqual: @"set upstream"]
      || [operation isEqual: @"fetch"] || [operation isEqual: @"pull"] ||
      [operation isEqual: @"switch branch"] || [operation isEqual: @"push"])
    {
      [self
          setDetailsOutput: [NSString stringWithFormat: @"Git %@ complete.\n%@",
                                                      operation, output]];
      if ([operation isEqual: @"pull"] || [operation isEqual: @"switch branch"])
        {
          NSEnumerator *documents =
              [[self repositoryDocuments] objectEnumerator];
          YCodeEditorDocument *document;
          while ((document = [documents nextObject]))
            [document checkForExternalChanges];
        }
      [self refresh: nil];
      return YES;
    }
  return NO;
}

- (IBAction) reviewConflict: (id)sender
{
  [_conflicts reviewConflict: sender];
}

- (void) receivedConflictStage: (NSString *)output
{
  [_conflicts receivedConflictStage: output];
}

- (IBAction) applyResolution: (id)sender
{
  [_conflicts applyResolution: sender];
}

- (void) runArguments: (NSArray *)arguments operation: (NSString *)operation
{
  if ([_command isBusy] || _closed)
    return;
  ASSIGN (_operation, operation);
  _streamOutput
      = ![operation isEqual: @"repository"] && ![operation isEqual: @"status"]
        && ![operation hasPrefix: @"share "] && ![operation isEqual: @"history"]
        && ![operation isEqual: @"check commit status"]
        && ![operation isEqual: @"github clean"]
        && ![operation isEqual: @"github HEAD"]
        && ![operation isEqual: @"github remotes"]
        && ![operation isEqual: @"metadata"] && ![operation isEqual: @"branches"]
        && ![operation isEqual: @"remotes"]
        && ![operation isEqual: @"remote URL"]
        && ![operation isEqual: @"push URL"]
        && ![operation isEqual: @"push destination"]
        && ![operation isEqual: @"check clean"]
        && ![operation isEqual: @"conflict stage"];

  if ([self usesProgressTerminal])
    [self showProgressTerminal];

  [_command runArguments: arguments
             inDirectory: [_repository root] ?: [_repository directory]
                  github: [operation isEqual: @"github auth"] ||
                         [operation isEqual: @"github create"]];
}

- (void) commandStarted
{
  [_status setStringValue: [NSString stringWithFormat: @"Git: %@…", _operation]];
  [self updateControls];
}

- (void) receivedData: (NSData *)data
{
  if ([self usesProgressTerminal])
    [_progress consumeData: data];
  else if (_streamOutput)
    {
      NSString *progress
          = AUTORELEASE ([[NSString alloc] initWithData: [_command output]
                                               encoding: NSUTF8StringEncoding]);
      if (progress)
        [self setDetailsOutput: progress];
    }
}

- (void) commandFinished
{
  NSString *operation = [[_operation copy] autorelease];
  NSString *output
      = AUTORELEASE ([[NSString alloc] initWithData: [_command output]
                                           encoding: NSUTF8StringEncoding]);
  if (!output)
    output = @"Git output could not be decoded as UTF-8.";
  BOOL failed =
      [_command exitStatus] != 0
      && !([operation isEqual: @"new file diff"] && [_command exitStatus] == 1);
  if ([_command cancelled] || failed)
    _continueSharing = NO;
  [self updateControls];
  if (_closed)
    return;
  if ([operation isEqual: @"history"]
      && ([_command cancelled] || [_command exitStatus] != 0))
    {
      _loadingHistory = YES;
      ASSIGN (_historyRows, [NSArray array]);
      [_history reloadData];
      _loadingHistory = NO;
      [self updateControls];
    }
  if ([_command cancelled])
    {
      if ([_command timedOut])
        [self
            setDetailsOutput:
                [output
                    stringByAppendingString:
                        @"\nGit exceeded its deadline or a child process kept output open. Check authentication, hooks and connectivity before retrying."]];
      [_status
          setStringValue:
              @"Git command stopped. Saved/staged files remain changed; a GitHub repository may have been created or a push reached the remote. Refresh before retrying."];
      return;
    }
  if ([operation isEqual: @"check HEAD"] && [_command exitStatus] != 0)
    {
      NSMutableArray *args =
          [NSMutableArray arrayWithObjects: @"rm", @"--cached",
                                           @"--ignore-unmatch", @"--", nil];
      [args addObjectsFromArray: _pendingPaths];
      [self runArguments: args operation: @"unstage"];
      return;
    }
  if ([operation isEqual: @"conflict stage"])
    {
      [self receivedConflictStage: ([_command exitStatus] == 0
                                   && ![_command truncated])
                                      ? output
                                      : @"[Stage absent or unavailable]"];
      return;
    }
  if (failed)
    {
      [self setDetailsOutput: output];
      [_status
          setStringValue: [NSString
                             stringWithFormat:
                                 @"Git %@ failed (exit %d). See output above.",
                                 operation, [_command exitStatus]]];
      if ([operation hasPrefix: @"github "])
        {
          NSString *hint =
              [operation isEqual: @"github HEAD"]
                  ? @"Create a commit before sharing. Enter a message and use Commit All Changes."
              : [operation isEqual: @"github auth"]
                  ? @"Install GitHub CLI (gh) and run gh auth login --hostname github.com in Terminal, then retry. For HTTPS pushes, gh auth setup-git configures Git credentials."
                  : @"The repository may already exist on GitHub even if upload failed. Refresh and inspect the remote before retrying; use Push to finish uploading. No repository is deleted automatically.";
          [self
              setDetailsOutput: [output stringByAppendingFormat: @"\n%@", hint]];
        }
      if ([operation isEqual: @"push"] || [operation isEqual: @"fetch"] ||
          [operation isEqual: @"pull"])
        [self
            setDetailsOutput:
                [output
                    stringByAppendingString:
                        @"\nCheck the selected remote/branch and Git credentials. Use a credential helper or SSH agent; interactive authentication is available in Terminal. Rejected updates are never forced."]];
      return;
    }
  if ([self finishExtendedOperation: operation output: output])
    return;
  if ([operation isEqual: @"check commit status"])
    {
      NSArray *entries =
          [_command truncated]
              ? nil
              : [[self class] entriesFromStatusData: [_command output]];
      if (!entries)
        {
          [_status setStringValue:
                       @"Cannot check repository changes. Commit stopped."];
          return;
        }
      NSEnumerator *enumerator = [entries objectEnumerator];
      NSDictionary *entry;
      while ((entry = [enumerator nextObject]) != nil)
        {
          NSString *status = [entry objectForKey: @"status"];
          if (YCGitUnmerged (status))
            {
              [_status
                  setStringValue:
                      @"Resolve conflicts and stage their resolutions before committing. No changes were staged."];
              return;
            }
        }
      [self runArguments: [NSArray
                             arrayWithObjects: @"add", @"-A", @"--", @".", nil]
               operation: @"stage all for commit"];
      return;
    }
  if ([operation isEqual: @"stage all for commit"])
    {
      [self runArguments: [NSArray arrayWithObjects: @"commit", @"-m",
                                                   _commitMessage, nil]
               operation: @"commit"];
      return;
    }
  if ([operation isEqual: @"repository"] ||
      [operation isEqual: @"share repository"])
    {
      if ([_command truncated] || ![output hasSuffix: @"\n"])
        {
          [_status setStringValue: @"Invalid Git repository path."];
          return;
        }
      [_repository setRoot: [output substringToIndex: [output length] - 1]];
      [_panel setTitle: [@"Source Control — "
                           stringByAppendingString: [_repository root]]];
      [self
          runArguments: [NSArray arrayWithObjects: @"status", @"--porcelain=v1",
                                                 @"-z",
                                                 @"--untracked-files=all", nil]
             operation: [operation isEqual: @"share repository"]
                           ? @"share status"
                           : @"status"];
      return;
    }
  if ([operation isEqual: @"status"] || [operation isEqual: @"share status"])
    {
      NSArray *entries =
          [_command truncated]
              ? nil
              : [[self class] entriesFromStatusData: [_command output]];
      if (!entries)
        {
          [_status
              setStringValue:
                  @"Status is too large or contains unsupported filenames. Use Git in Terminal."];
          return;
        }
      [_repository setEntries: entries];
      [_scope
          setStringValue:
              [NSString
                  stringWithFormat:
                      @"Commit All: ENTIRE repository (%lu saved changed paths + unsaved buffers). Selection and partial staging do not exclude files.",
                      (unsigned long)[entries count]]];
      [_table deselectAll: nil];
      [_table reloadData];
      if ([operation isEqual: @"share status"])
        {
          if ([entries count] || ![self editorsAreSaved])
            {
              _continueSharing = YES;
              [_historyView selectItemAtIndex: 0];
              [self historyViewChanged: nil];
              [_status
                  setStringValue:
                      @"Review all changes and .gitignore, enter a commit message, then Commit All and Continue. You will confirm the upload separately. Cancel ends sharing."];
            }
          else if ([[_repository remotes]
                       containsObject: [_remote stringValue]])
            [self preparePushForSharing: YES];
          else
            {
              [_status setStringValue: @"Ready to share committed history."];
              [_github showCreateDialog];
            }
          return;
        }
      [_status
          setStringValue:
              [NSString
                  stringWithFormat:
                      @"%lu changed paths. Index / Worktree: M modified, A added, D deleted, R renamed, ? untracked, U unmerged. Git uses saved files.",
                      (unsigned long)[entries count]]];
      [self updateControls];
      [self
          runArguments: [NSArray arrayWithObjects: @"status", @"--porcelain=v2",
                                                 @"--branch",
                                                 @"--untracked-files=no", nil]
             operation: @"metadata"];
      return;
    }
  if ([operation isEqual: @"check HEAD"])
    {
      NSMutableArray *args = [NSMutableArray
          arrayWithObjects: @"reset", @"-q", @"HEAD", @"--", nil];
      [args addObjectsFromArray: _pendingPaths];
      [self runArguments: args operation: @"unstage"];
      return;
    }
  [self setDetailsOutput: [_command truncated]
                             ? [output stringByAppendingString:
                                           @"\n[Output truncated at 8 MiB]"]
                             : output];
  if ([operation isEqual: @"staged diff"] ||
      [operation isEqual: @"commit review"])
    [self colorDiff];
  if ([operation isEqual: @"revert"])
    {
      /* Refresh open editors even when automatic file watching is disabled.
         Edits made while Git ran remain protected by the document's conflict handling. */
      NSEnumerator *documents = [[self repositoryDocuments] objectEnumerator];
      YCodeEditorDocument *document;
      while ((document = [documents nextObject]) != nil)
        {
          NSEnumerator *paths = [_pendingPaths objectEnumerator];
          NSString *path;
          while ((path = [paths nextObject]) != nil)
            if ([[[document filePath] stringByResolvingSymlinksInPath]
                    isEqual: [[[_repository root]
                                stringByAppendingPathComponent: path]
                                stringByResolvingSymlinksInPath]])
              {
                [document checkForExternalChanges];
                break;
              }
        }
    }
  if ([operation isEqual: @"stage"] || [operation isEqual: @"unstage"] ||
      [operation isEqual: @"commit"] || [operation isEqual: @"revert"])
    {
      if ([operation isEqual: @"commit"])
        {
          [_message setStringValue: @""];
          [_body setString: @""];
          if (_continueSharing)
            {
              _continueSharing = NO;
              [self updateControls];
              [_github shareOnGitHub: nil];
              return;
            }
        }
      [self refresh: nil];
    }
  else
    [_status
        setStringValue: [NSString stringWithFormat: @"Git %@ complete.%@",
                                                  operation,
                                                  [_command truncated]
                                                      ? @" Output truncated."
                                                      : @""]];
}

- (IBAction) refresh: (id)sender
{
  if ([_command isBusy])
    return;
  [self runArguments: [NSArray arrayWithObjects: @"rev-parse",
                                               @"--show-toplevel", nil]
           operation: @"repository"];
}

- (NSArray *) selectedPaths
{
  NSMutableArray *paths = [NSMutableArray array];
  NSIndexSet *selection = [_table selectedRowIndexes];
  NSUInteger i = [selection firstIndex];
  while (i != NSNotFound)
    {
      if (i < [[_repository entries] count])
        {
          NSDictionary *entry = [[_repository entries] objectAtIndex: i];
          [paths addObject: [entry objectForKey: @"path"]];
          if ([entry objectForKey: @"original"] &&
              [[entry objectForKey: @"status"] rangeOfString: @"R"].location
                  != NSNotFound)
            [paths addObject: [entry objectForKey: @"original"]];
        }
      i = [selection indexGreaterThanIndex: i];
    }
  return paths;
}

- (IBAction) stage: (id)sender
{
  NSArray *paths = [self selectedPaths];
  if ([_command isBusy] || ![_repository root] || ![paths count])
    return;
  NSEnumerator *enumerator = [paths objectEnumerator];
  NSString *path;
  while ((path = [enumerator nextObject]) != nil)
    {
      NSString *absolute =
          [[[_repository root] stringByAppendingPathComponent: path]
              stringByResolvingSymlinksInPath];
      NSEnumerator *documents = [[self repositoryDocuments] objectEnumerator];
      YCodeEditorDocument *document;
      while ((document = [documents nextObject]) != nil)
        if ([[[document filePath] stringByResolvingSymlinksInPath]
                isEqual: absolute]
            && [document isModified])
          {
            [_status
                setStringValue:
                    @"Save the selected files in all project windows before staging. Git stages disk contents."];
            return;
          }
    }
  NSMutableArray *args =
      [NSMutableArray arrayWithObjects: @"add", @"-A", @"--", nil];
  [args addObjectsFromArray: paths];
  [self runArguments: args operation: @"stage"];
}

- (IBAction) unstage: (id)sender
{
  NSArray *paths = [self selectedPaths];
  if ([_command isBusy] || ![_repository root] || ![paths count])
    return;
  ASSIGN (_pendingPaths, paths);
  [self runArguments: [NSArray arrayWithObjects: @"rev-parse", @"--verify",
                                               @"HEAD", nil]
           operation: @"check HEAD"];
}

- (BOOL) canRevertPaths: (NSArray *)paths
{
  if ([_command isBusy] || _closed || ![_repository root] || ![paths count])
    return NO;
  NSEnumerator *enumerator = [paths objectEnumerator];
  NSString *path;
  while ((path = [enumerator nextObject]) != nil)
    {
      NSString *absolute =
          [[[_repository root] stringByAppendingPathComponent: path]
              stringByResolvingSymlinksInPath];
      NSEnumerator *documents = [[self repositoryDocuments] objectEnumerator];
      YCodeEditorDocument *document;
      while ((document = [documents nextObject]) != nil)
        if ([[[document filePath] stringByResolvingSymlinksInPath]
                isEqual: absolute]
            && [document isModified])
          {
            [_status
                setStringValue:
                    @"Save or close the selected files with unsaved edits before reverting."];
            return NO;
          }
    }
  return YES;
}

- (IBAction) revert: (id)sender
{
  NSArray *paths = [self selectedPaths];
  if (![self canRevertPaths: paths])
    return;
  NSIndexSet *selection = [_table selectedRowIndexes];
  NSUInteger row = [selection firstIndex];
  while (row != NSNotFound)
    {
      if (row < [[_repository entries] count] &&
          [[[[_repository entries] objectAtIndex: row] objectForKey: @"status"]
              isEqual: @"??"])
        {
          [_status
              setStringValue:
                  @"Untracked files have no committed version. Deselect them before reverting; no files were changed."];
          return;
        }
      row = [selection indexGreaterThanIndex: row];
    }
  /* Keep the selection fixed while the modal confirmation processes events. */
  paths = [[paths copy] autorelease];
  NSAlert *alert = AUTORELEASE ([NSAlert new]);
  [alert setMessageText: @"Revert selected files to the last commit?"];
  [alert
      setInformativeText:
          [NSString
              stringWithFormat:
                  @"Discard all staged and unstaged changes in these %lu paths and restore HEAD. Deleted files will be restored; staged new files absent from HEAD will be removed. This cannot be undone in the editor.\n\n%@",
                  (unsigned long)[paths count],
                  [paths componentsJoinedByString: @"\n"]]];
  [alert addButtonWithTitle: @"Cancel"];
  [alert addButtonWithTitle: @"Revert"];
  if ([alert runModal] != NSAlertSecondButtonReturn
      || ![self canRevertPaths: paths])
    return;
  ASSIGN (_pendingPaths, paths);
  NSMutableArray *args =
      [NSMutableArray arrayWithObjects: @"restore", @"--source=HEAD",
                                       @"--staged", @"--worktree", @"--", nil];
  [args addObjectsFromArray: paths];
  [self runArguments: args operation: @"revert"];
}

- (void) showDiffStaged: (BOOL)staged
{
  if ([_command isBusy] || ![_repository root] || _closed)
    return;
  NSMutableArray *args = [NSMutableArray
      arrayWithObjects: @"diff", @"--no-ext-diff", @"--no-textconv", nil];
  if (staged)
    [args addObject: @"--cached"];
  [args addObject: @"--"];
  NSArray *paths = [self selectedPaths];
  [args addObjectsFromArray: paths];
  if (!staged)
    {
      ASSIGN (_reviewPaths, [NSMutableArray array]);
      ASSIGN (_reviewOutput, [NSMutableString string]);
      NSEnumerator *entries = [[_repository entries] objectEnumerator];
      NSDictionary *entry;
      while ((entry = [entries nextObject]))
        if ([[entry objectForKey: @"status"] isEqual: @"??"]
            && (![paths count] ||
                [paths containsObject: [entry objectForKey: @"path"]]))
          [_reviewPaths addObject: [entry objectForKey: @"path"]];
    }
  [self runArguments: args operation: staged ? @"staged diff" : @"review diff"];
}

- (IBAction) diff: (id)sender
{
  [self showDiffStaged: NO];
}

- (IBAction) stagedDiff: (id)sender
{
  [self showDiffStaged: YES];
}

- (IBAction) historyViewChanged: (id)sender
{
  if ([_command isBusy] || _closed)
    return;
  BOOL history = [_historyView indexOfSelectedItem] == 1;
  [[_table enclosingScrollView] setHidden: history];
  [[_history enclosingScrollView] setHidden: !history];
  if (history)
    {
      [_table deselectAll: nil];
      [self history: nil];
    }
  else
    [self updateControls];
}

- (BOOL) readHistoryCount
{
  NSString *text = [[_historyCount stringValue]
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  NSScanner *scanner = [NSScanner scannerWithString: text];
  long long count;
  if (![scanner scanLongLong: &count] || ![scanner isAtEnd] || count < 1
      || count > 100000)
    {
      [_status
          setStringValue: @"Enter a whole number of commits from 1 to 100000."];
      return NO;
    }
  _historyLimit = (NSUInteger)count;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  if ([defaults integerForKey: @"YCodeGitHistoryCommitCount"] != count)
    {
      [defaults setInteger: count forKey: @"YCodeGitHistoryCommitCount"];
      [defaults synchronize];
    }
  return YES;
}

- (IBAction) historyCountChanged: (id)sender
{
  if ([_command isBusy] || _closed)
    return;
  [self history: nil];
}

- (IBAction) historyScopeChanged: (id)sender
{
  if ([_command isBusy] || _closed)
    return;
  [self history: nil];
}

- (IBAction) history: (id)sender
{
  if ([_command isBusy] || ![_repository root] || _closed)
    return;
  if (![self readHistoryCount])
    return;
  [_historyView selectItemAtIndex: 1];
  [[_table enclosingScrollView] setHidden: YES];
  [[_history enclosingScrollView] setHidden: NO];
  [_table deselectAll: nil];
  NSMutableArray *arguments = [NSMutableArray
      arrayWithObjects: @"log", @"--topo-order", @"--no-color",
                       @"--decorate=short",
                       [NSString
                           stringWithFormat: @"-%lu",
                                            (unsigned long)_historyLimit],
                       @"--date=short",
                       @"--format=%H%x00%P%x00%ad%x00%an%x00%D%x00%s", nil];
  if ([_historyScope indexOfSelectedItem] == 1)
    [arguments addObject: @"--all"];
  [arguments addObject: @"--"];
  [self runArguments: arguments operation: @"history"];
}

+ (NSArray *) historyRowsFromOutput: (NSString *)output
{
  return [YCodeGitParser historyRowsFromOutput: output];
}

- (IBAction) commit: (id)sender
{
  NSString *message = [_message stringValue];
  if ([[_body string] length])
    message = [NSString stringWithFormat: @"%@\n\n%@", message, [_body string]];
  if ([_command isBusy] || _closed || ![_repository root])
    return;
  if (![[message stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]]
          length])
    {
      [_status setStringValue: @"Enter a commit message first."];
      return;
    }
  NSArray *documents = [self repositoryDocuments];
  NSString *prefix = [[[_repository root] stringByResolvingSymlinksInPath]
      stringByAppendingString: @"/"];
  NSEnumerator *enumerator = [documents objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [enumerator nextObject]) != nil)
    if ([document isModified] &&
        [[[document filePath] stringByResolvingSymlinksInPath]
            hasPrefix: prefix])
      {
        [document checkForExternalChanges];
        if ([document hasExternalChanges] || ![document saveToFile])
          {
            [_status
                setStringValue:
                    @"Commit stopped: resolve external changes and save repository files first."];
            return;
          }
      }
  ASSIGN (_commitMessage, message);
  /* GNUstep reselects the subject after Return if the panel still has
     focus. That selection can block on the selection pasteboard while
     Git needs the main run loop to process its output. */
  if (sender == _message || [_message currentEditor])
    [_panel makeFirstResponder: _body];
  [self runArguments: [NSArray arrayWithObjects: @"status", @"--porcelain=v1",
                                               @"-z", @"--untracked-files=all",
                                               nil]
           operation: @"check commit status"];
}

- (BOOL) beginGitHubPublishWithName: (NSString *)name
                            remote: (NSString *)remote
                           private: (BOOL)isPrivate
{
  return [_github beginGitHubPublishWithName: name
                                      remote: remote
                                     private: isPrivate];
}

- (IBAction) shareOnGitHub: (id)sender
{
  if (!_continueSharing)
    [_github shareOnGitHub: sender];
}

- (IBAction) push: (id)sender
{
  [self preparePushForSharing: NO];
}

- (void) preparePushForSharing: (BOOL)sharing
{
  if ([_command isBusy] || _closed || ![_repository root])
    return;
  NSString *branch = [self selectedRemoteBranch];
  if (![[_remote stringValue] length] || ![branch length] ||
      [branch hasPrefix: @"-"]
      || ![[self class] branchForDirectory: [_repository root]])
    {
      [_status
          setStringValue:
              @"Git push failed: select a configured remote and a local branch first. Refresh after external configuration changes."];
      return;
    }
  if (![[_repository remotes] containsObject: [_remote stringValue]])
    {
      [_status setStringValue:
                   @"Save or select a configured remote before pushing."];
      return;
    }
  NSString *ref = [@"refs/heads/" stringByAppendingString: branch];
  ASSIGN (_nextArguments,
          ([NSArray arrayWithObjects: @"push", @"--progress", @"--set-upstream",
                                     @"--", [_remote stringValue],
                                     [@"HEAD:" stringByAppendingString: ref],
                                     nil]));
  NSMutableArray *args =
      [NSMutableArray arrayWithObjects: @"remote", @"get-url", @"--push", nil];
  if (sharing)
    [args addObject: @"--all"];
  [args addObject: @"--"];
  [args addObject: [_remote stringValue]];
  [self runArguments: args
           operation: sharing ? @"share destination" : @"push destination"];
}

- (IBAction) openFile: (id)sender
{
  if ([_command isBusy] || ![_repository root])
    return;
  NSIndexSet *selection = [_table selectedRowIndexes];
  NSUInteger i = [selection firstIndex];
  while (i != NSNotFound)
    {
      if (i < [[_repository entries] count])
        {
          NSString *path = [[_repository root]
              stringByAppendingPathComponent: [[[_repository entries]
                                                 objectAtIndex: i]
                                                 objectForKey: @"path"]];
          if (![[NSFileManager defaultManager] fileExistsAtPath: path])
            [_status
                setStringValue: @"The selected file no longer exists on disk."];
          else
            [[_owner editorController] openFile: path];
        }
      i = [selection indexGreaterThanIndex: i];
    }
  [[_owner window] makeKeyAndOrderFront: nil];
}

- (IBAction) cancel: (id)sender
{
  if (_continueSharing)
    {
      _continueSharing = NO;
      [self updateControls];
      [_status setStringValue: @"GitHub sharing cancelled."];
    }
  [_command cancel: sender];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)table
{
  return table == _history ? [_historyRows count]
                           : [[_repository entries] count];
}

- (id) tableView: (NSTableView *)table
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row
{
  if (table == _history)
    {
      id value =
          [[_historyRows objectAtIndex: row] objectForKey: [column identifier]];
      if ([[column identifier] isEqual: @"hash"] && [value length] > 8)
        return [value substringToIndex: 8];
      return value ?: @"";
    }
  NSDictionary *entry = [[_repository entries] objectAtIndex: row];
  if ([[column identifier] isEqual: @"status"])
    return [entry objectForKey: @"status"];
  if ([entry objectForKey: @"original"])
    return [NSString stringWithFormat: @"%@ → %@",
                                      [entry objectForKey: @"original"],
                                      [entry objectForKey: @"path"]];
  return [entry objectForKey: @"path"];
}

- (BOOL) tableView: (NSTableView *)table shouldSelectRow: (NSInteger)row
{
  return table != _history
         || (![_command isBusy] &&
             [[[_historyRows objectAtIndex: row] objectForKey: @"hash"] length]
                 > 0);
}

- (void) tableViewSelectionDidChange: (NSNotification *)notification
{
  [self updateControls];
  if ([notification object] == _history && ![_command isBusy]
      && !_loadingHistory)
    [self showCommit: nil];
}

@end
