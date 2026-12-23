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
#import "YCodePreferences.h"
#import "YCodeSyntaxHighlighter.h"
#import "YCodeControlIcons.h"
#import "YCodeVariablesView.h"
#import "YCodeWindowController.h"
#import "YCodeANSITranscript.h"
#import "YCodeGitController.h"
#import "YCodeProjectReplace.h"
#import "YCodeTerminalView.h"
#import "YCodeProject.h"
#import <XCode/PBXProject.h>
#import <XCode/PBXTarget.h>
#import "YCodeProjectNavigatorController.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCTreeView.h"
#import "YCodeProjectNavigatorItem.h"
#import "YCEditorView.h"
#import "YCInspectorView.h"
#import "YCFileInspectorView.h"
#import "YCImageInspectorView.h"
#import "YCSoundInspectorView.h"
#import "YCodeWindowControllerPrivate.h"
#import "YCodeToolbarController.h"
#import "YCodeInspectorController.h"
#import "YCodeDebugController.h"
#import "YCodeBuildIssueController.h"
#import "YCodeSearchController.h"
#import "YCodeTestController.h"

/* Route keyboard and Edit menu removal through the navigator confirmation. */
@interface YCodeNavigatorOutlineView : NSOutlineView
@end

@implementation YCodeNavigatorOutlineView
- (void) delete: (id)sender
{
  [(YCodeProjectNavigatorController *)[self delegate] deleteItem: self];
}

- (BOOL) validateMenuItem: (NSMenuItem *)item
{
  if (sel_isEqual ([item action], @selector (delete:)))
    {
      NSMenuItem *probe = AUTORELEASE ([[NSMenuItem alloc]
          initWithTitle: @"Remove"
                 action: @selector (deleteItem:)
          keyEquivalent: @""]);
      return [(id)[self delegate] validateMenuItem: probe];
    }
  return YES;
}

- (void) keyDown: (NSEvent *)event
{
  NSString *characters = [event charactersIgnoringModifiers];
  if ([characters length] == 1)
    {
      unichar key = [characters characterAtIndex: 0];
      if (key == NSDeleteCharacter || key == NSBackspaceCharacter
          || key == NSDeleteFunctionKey)
        {
          [self delete: self];
          return;
        }
    }
  [super keyDown: event];
}

@end

/* Read-only output still supports selection and familiar copy shortcuts. */
@implementation YCTranscriptTextView
- (id) initWithFrame: (NSRect)frame
{
  if ((self = [super initWithFrame: frame]))
    {
      [self setEditable: NO];
      [self setSelectable: YES];
      NSMenu *menu = [[NSMenu alloc] initWithTitle: @"Output"];
      NSMenuItem *copy = [[NSMenuItem alloc] initWithTitle: @"Copy"
                                                    action: @selector (copy:)
                                             keyEquivalent: @""];
      [copy setTarget: self];
      [menu addItem: copy];
      RELEASE (copy);
      NSMenuItem *select =
          [[NSMenuItem alloc] initWithTitle: @"Select All"
                                     action: @selector (selectAll:)
                              keyEquivalent: @""];
      [select setTarget: self];
      [menu addItem: select];
      RELEASE (select);
      [self setMenu: menu];
      RELEASE (menu);
    }
  return self;
}

- (void) rightMouseDown: (NSEvent *)event
{
  [[self window] makeFirstResponder: self];
  [NSMenu popUpContextMenu: [self menu] withEvent: event forView: self];
}

- (void) keyDown: (NSEvent *)event
{
  NSUInteger flags = [event modifierFlags];
  if ((flags & NSControlKeyMask)
      && !(flags & (NSAlternateKeyMask | NSCommandKeyMask)))
    {
      NSString *key = [[event charactersIgnoringModifiers] lowercaseString];
      if ([key isEqual: @"c"])
        {
          [self copy: nil];
          return;
        }
      if ([key isEqual: @"a"])
        {
          [self selectAll: nil];
          return;
        }
    }
  [super keyDown: event];
}

@end

NSScrollView *
YCodeScrollViewWithDocumentView (NSView *documentView)
{
  NSScrollView *scrollView =
      [[NSScrollView alloc] initWithFrame: [documentView frame]];

  [scrollView setHasVerticalScroller: YES];
  [scrollView setHasHorizontalScroller: YES];
  [scrollView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [scrollView setDocumentView: documentView];

  return AUTORELEASE (scrollView);
}

@interface YCodeWindowController (Private)
- (void) bottomPanelResized: (NSNotification *)notification;
- (void) saveWindowFrame: (NSNotification *)notification;
- (void) restoreSidebarWidths;
- (void) fontsChanged: (NSNotification *)notification;
- (void) refreshTargetSelectors;
- (void) updateBuildStatus: (id)sender;
- (void) stopBuildClock: (id)sender;
- (NSString *) buildStatusText;
- (void) appendConsoleOutput: (NSString *)output;
- (NSAttributedString *) decodeOutput: (NSString *)output
                              stream: (NSString *)stream;
- (void) openBuildIssue: (id)sender;
- (void) setupResultNavigators;
@end

@implementation YCodeWindowController

- (id) init
{
  static NSPoint nextWindowLocation = { 0.0, 0.0 };
  NSRect contentRect = NSMakeRect (100, 100, 980, 680);
  NSUInteger styleMask = NSTitledWindowMask | NSClosableWindowMask
                         | NSMiniaturizableWindowMask | NSResizableWindowMask;
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: contentRect
                                  styleMask: styleMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];

  self = [super initWithWindow: window];
  RELEASE (window);

  if (self)
    {
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      _navigatorWidth = [defaults doubleForKey: @"YCodeNavigatorWidth"];
      _inspectorWidth = [defaults doubleForKey: @"YCodeInspectorWidth"];
      if (!isfinite (_navigatorWidth) || _navigatorWidth < 80)
        _navigatorWidth = 250;
      if (!isfinite (_inspectorWidth) || _inspectorWidth < 80)
        _inspectorWidth = 250;
      _navigatorVisible = ![defaults boolForKey: @"YCodeNavigatorHidden"];
      _inspectorVisible = ![defaults boolForKey: @"YCodeInspectorHidden"];
      _buildPanelHeight = [defaults doubleForKey: @"YCodeBottomPanelHeight"];
      if (!isfinite (_buildPanelHeight) || _buildPanelHeight <= 0)
        _buildPanelHeight = 220;
      _bottomPanelVisible = NO;

      // Initialize controllers
      _navigatorController = [[YCodeProjectNavigatorController alloc] init];
      _editorController = [[YCodeEditorController alloc] init];

      [[self window] setTitle: @"Ycode"];
      [[self window] setMinSize: NSMakeSize (700, 420)];
      [self setupInterface];
      [self setShouldCascadeWindows: NO];
      [[self window] setFrameUsingName: @"YCodeMainWindow"];
      nextWindowLocation =
          [[self window] cascadeTopLeftFromPoint: nextWindowLocation];
      [self restoreSidebarWidths];
      [self fontsChanged: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (cursorPositionChanged:)
                 name: NSTextViewDidChangeSelectionNotification
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (cursorPositionChanged:)
                 name: NSTextDidChangeNotification
               object: nil];
      // Share the last position across projects. A frame autosave name can
      // only be owned by one live window, so save each window explicitly.
      NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
      [center addObserver: self
                 selector: @selector (updateBuildStatus:)
                     name: @"YCodeBuildStatusChanged"
                   object: nil];
      [center addObserver: self
                 selector: @selector (updateBuildStatus:)
                     name: NSApplicationDidBecomeActiveNotification
                   object: nil];
      [center addObserver: self
                 selector: @selector (updateBuildStatus:)
                     name: NSWindowDidBecomeKeyNotification
                   object: [self window]];
      [center addObserver: self
                 selector: @selector (bottomPanelResized:)
                     name: NSSplitViewDidResizeSubviewsNotification
                   object: _editorSplitView];
      [center addObserver: self
                 selector: @selector (stopBuildClock:)
                     name: NSWindowWillCloseNotification
                   object: [self window]];
      [center addObserver: self
                 selector: @selector (closeWorkflowPanels:)
                     name: NSWindowWillCloseNotification
                   object: [self window]];
      [center addObserver: self
                 selector: @selector (issueColorsChanged:)
                     name: YCodeIssueColorsDidChangeNotification
                   object: nil];
      [center addObserver: self
                 selector: @selector (updateBuildStatus:)
                     name: @"YCodeEditorColorsDidChange"
                   object: nil];
      [center addObserver: self
                 selector: @selector (fontsChanged:)
                     name: @"YCodeFontsDidChange"
                   object: nil];
      [center addObserver: self
                 selector: @selector (sidebarResized:)
                     name: NSSplitViewDidResizeSubviewsNotification
                   object: _mainSplitView];
      [center addObserver: self
                 selector: @selector (sidebarResized:)
                     name: NSSplitViewDidResizeSubviewsNotification
                   object: _contentSplitView];
      [_navigatorView setPostsFrameChangedNotifications: YES];
      [_inspectorView setPostsFrameChangedNotifications: YES];
      [center addObserver: self
                 selector: @selector (sidebarResized:)
                     name: NSViewFrameDidChangeNotification
                   object: _navigatorView];
      [center addObserver: self
                 selector: @selector (sidebarResized:)
                     name: NSViewFrameDidChangeNotification
                   object: _inspectorView];
      [center addObserver: self
                 selector: @selector (saveWindowFrame:)
                     name: NSWindowDidMoveNotification
                   object: [self window]];
      [center addObserver: self
                 selector: @selector (saveWindowFrame:)
                     name: NSWindowDidResizeNotification
                   object: [self window]];
      [center addObserver: self
                 selector: @selector (saveWindowFrame:)
                     name: NSWindowWillCloseNotification
                   object: [self window]];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (debuggerDidChange:)
                 name: YCodeDebuggerDidChangeNotification
               object: nil];
    }
  return self;
}

- (void) issueColorsChanged: (NSNotification *)notification
{
  [_issues issueColorsChanged: notification];
}

- (void) fontsChanged: (NSNotification *)notification
{
  NSArray *views = [NSArray
      arrayWithObjects: _consoleTextView, [_debuggerPane textView], nil];
  NSArray *panes = [NSArray arrayWithObjects: @"Console", @"Debugger", nil];
  NSUInteger i;
  for (i = 0; i < [views count]; i++)
    {
      NSTextView *view = [views objectAtIndex: i];
      NSFont *font = [YCodePreferences fontForPane: [panes objectAtIndex: i]];
      [YCodePreferences applyFont: font toText: [view textStorage]];
      NSMutableDictionary *typing = [NSMutableDictionary
          dictionaryWithDictionary: [view typingAttributes]];
      [typing setObject: font forKey: NSFontAttributeName];
      [view setTypingAttributes: typing];
    }
  [_issues refreshFont];
}

- (void) restoreSidebarWidths
{
  BOOL restoring = _restoringSidebars;
  _restoringSidebars = YES;
  if (_navigatorVisible)
    {
      CGFloat desired = MIN (
          _navigatorWidth, MAX (80, NSWidth ([_mainSplitView bounds]) - 400));
      CGFloat position = NSMaxX ([_navigatorView frame]);
#ifdef GNUSTEP
      position = (position + NSMinX ([_contentSplitView frame])) / 2;
#endif
      [_mainSplitView setPosition: position + desired
                                  - NSWidth ([_navigatorView frame])
                 ofDividerAtIndex: 0];
    }
  if (_inspectorVisible)
    {
      CGFloat desired
          = MIN (_inspectorWidth,
                 MAX (80, NSWidth ([_contentSplitView bounds]) - 250));
      CGFloat position = NSMaxX ([_editorView frame]);
#ifdef GNUSTEP
      position = (position + NSMinX ([_inspectorView frame])) / 2;
#endif
      [_contentSplitView
               setPosition: position + NSWidth ([_inspectorView frame])
                           - desired
          ofDividerAtIndex: 0];
    }
  _restoringSidebars = restoring;
}

#ifndef GNUSTEP
/* Keep collapsed sidebars out of AppKit's proportional resize calculation. */
- (void) splitView: (NSSplitView *)splitView
    resizeSubviewsWithOldSize: (NSSize)oldSize
{
  if (splitView != _mainSplitView && splitView != _contentSplitView)
    {
      [splitView adjustSubviews];
      return;
    }
  if ([[splitView subviews] count] != 2)
    return;
  BOOL restoring = _restoringSidebars;
  _restoringSidebars = YES;
  NSRect bounds = [splitView bounds];
  CGFloat width = MAX (0, NSWidth (bounds));
  CGFloat height = MAX (0, NSHeight (bounds));
  BOOL visible
      = splitView == _mainSplitView ? _navigatorVisible : _inspectorVisible;
  CGFloat sidebar
      = splitView == _mainSplitView ? _navigatorWidth : _inspectorWidth;
  CGFloat divider = visible ? [splitView dividerThickness] : 0;
  sidebar = visible ? MIN (sidebar, MAX (0, width - divider - 250)) : 0;
  CGFloat leftWidth = splitView == _mainSplitView
                          ? sidebar
                          : MAX (0, width - sidebar - divider);
  NSView *left = [[splitView subviews] objectAtIndex: 0];
  NSView *right = [[splitView subviews] objectAtIndex: 1];
  [left setFrame: NSMakeRect (0, 0, leftWidth, height)];
  [right setFrame: NSMakeRect (leftWidth + divider, 0,
                              MAX (0, width - leftWidth - divider), height)];
  _restoringSidebars = restoring;
}

#endif

- (void) sidebarResized: (NSNotification *)notification
{
  if (_restoringSidebars)
    return;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  CGFloat width = NSWidth ([_navigatorView frame]);
  if (_navigatorVisible && width >= 80)
    {
      _navigatorWidth = width;
      [defaults setDouble: width forKey: @"YCodeNavigatorWidth"];
    }
  width = NSWidth ([_inspectorView frame]);
  if (_inspectorVisible && width >= 80)
    {
      _inspectorWidth = width;
      [defaults setDouble: width forKey: @"YCodeInspectorWidth"];
    }
  [defaults synchronize];
}

- (void) bottomPanelResized: (NSNotification *)notification
{
  if (_restoringBottomPanel || !_bottomPanelVisible ||
      [_bottomView superview] != _editorSplitView)
    return;
  CGFloat height = NSHeight ([_bottomView frame]);
  if (isfinite (height) && height > 0)
    {
      _buildPanelHeight = height;
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      [defaults setDouble: height forKey: @"YCodeBottomPanelHeight"];
      [defaults synchronize];
    }
}

- (void) saveWindowFrame: (NSNotification *)notification
{
  if (![[self window] isMiniaturized])
    [[self window] saveFrameUsingName: @"YCodeMainWindow"];
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  /* Windows and their views can survive until queued AppKit events drain. */
  [_mainSplitView setDelegate: nil];
  [_contentSplitView setDelegate: nil];
  [_editorSplitView setDelegate: nil];
  [_bottomTabView setDelegate: nil];
  if ([self isWindowLoaded] && [[self window] delegate] == self)
    [[self window] setDelegate: nil];
  [_terminalView stop];
  [self stopBuildClock: nil];
  [[_project buildSystem] setDelegate: nil];
  [[_project buildSystem] stop];
  [_gitController close];
  RELEASE (_gitController);
  [_projectReplace close];
  RELEASE (_projectReplace);
  RELEASE (_project);
  RELEASE (_navigatorController);
  RELEASE (_editorController);
  RELEASE (_ansiDecoders);
  RELEASE (_toolbarController);
  RELEASE (_inspectors);
  RELEASE (_debuggerPane);
  RELEASE (_issues);
  RELEASE (_search);
  RELEASE (_tests);
  RELEASE (_bottomView);
  [super dealloc];
}

- (void) windowDidLoad
{
  [super windowDidLoad];
  [self setupInterface];
}

#pragma mark - Project Management

- (YCodeProject *) project
{
  return _project;
}

- (void) setProject: (YCodeProject *)project
{
  if (_project != project)
    {
      [_terminalView stop];
      [self stopBuildClock: nil];
      _hasBuildDuration = NO;
      _buildDuration = 0;
      [[_project buildSystem] setDelegate: nil];
      [[_project buildSystem] stop];
      [_search reset];
      [_tests reset];
      [_issues reset];
    }
  if (_project != project)
    {
      [_gitController close];
      DESTROY (_gitController);
      [_projectReplace close];
      DESTROY (_projectReplace);
    }
  ASSIGN (_project, project);
  [[_project buildSystem] setDelegate: self];

  if (_project)
    {
      ASSIGN (_navigatorController, [_project navigatorController]);
      ASSIGN (_editorController, [_project editorController]);
    }

  [_navigatorController setProject: _project];
  [_editorController setProject: _project];

  if (_navigatorOutlineView)
    {
      [_navigatorController setOutlineView: _navigatorOutlineView];
      // Menu item targets belong to the controller, which changes with the project.
      [_navigatorOutlineView setMenu: [_navigatorController contextMenu]];
    }

  if (_editorTabView)
    {
      [_editorController setTabView: _editorTabView];
    }
  [self updateInspectors: nil];
  [self refreshTargetSelectors];

  if (_project)
    {
      if ([_project projectPath])
        {
          [[self window] setTitle: [[_project projectPath] lastPathComponent]];
        }
      if ([[[_bottomTabView selectedTabViewItem] identifier]
              isEqual: @"terminal"])
        [self tabView: _bottomTabView
            didSelectTabViewItem: [_bottomTabView selectedTabViewItem]];
    }
}

- (void) openProject: (NSString *)projectPath
{
  if (projectPath != nil && [projectPath length] > 0)
    {
      YCodeProject *project = [[YCodeProject alloc] init];
      NSError *error = nil;
      NSURL *projectURL = [NSURL fileURLWithPath: projectPath];

      if ([project readFromURL: projectURL ofType: @"xcodeproj" error: &error])
        {
          [self setProject: project];
        }
      else
        {
          NSString *message
              = (error != nil) ? [error localizedDescription]
                               : @"The selected project could not be opened.";
          NSAlert *alert = [[NSAlert alloc] init];
          [alert setMessageText: @"Unable to open project"];
          [alert setInformativeText: message];
          [alert runModal];
          RELEASE (alert);
        }

      RELEASE (project);
    }
}

- (void) closeProject
{
  [self setProject: nil];
  [[self window] setTitle: @"Ycode"];
}

#pragma mark - Interface Setup

- (void) setupInterface
{
  /* GNUstep can call windowDidLoad during initWithWindow:. Create the
     controllers on the first setup, before installing any of their views. */
  if (!_toolbarController)
    {
      _tests = [[YCodeTestController alloc] initWithOwner: self];
      _search = [[YCodeSearchController alloc] initWithOwner: self];
      _issues = [[YCodeBuildIssueController alloc] initWithOwner: self];
      _debuggerPane = [[YCodeDebugController alloc] initWithOwner: self];
      _inspectors = [[YCodeInspectorController alloc] initWithOwner: self];
      _toolbarController = [[YCodeToolbarController alloc] initWithOwner: self];
    }
  NSView *contentView = [[self window] contentView];
  NSRect bounds = [contentView bounds];
  CGFloat width = MAX (NSWidth (bounds), 700);
  CGFloat height = MAX (NSHeight (bounds), 420);
  CGFloat navigatorWidth = MIN (220, width * 0.3);
  CGFloat inspectorWidth = MIN (240, MAX (0, width - navigatorWidth - 240));
  CGFloat editorWidth = MAX (0, width - navigatorWidth - inspectorWidth);
  NSRect bottomFrame = NSMakeRect (0, 0, editorWidth, 170);
  NSRect mainFrame = NSMakeRect (0, 0, width, height);
  NSRect navigatorFrame
      = NSMakeRect (0, 0, navigatorWidth, NSHeight (mainFrame));
  NSRect contentFrame
      = NSMakeRect (0, 0, width - navigatorWidth, NSHeight (mainFrame));
  NSRect editorFrame = NSMakeRect (0, 0, editorWidth, NSHeight (contentFrame));
  NSRect inspectorFrame
      = NSMakeRect (0, 0, inspectorWidth, NSHeight (contentFrame));

  if (_mainSplitView == nil)
    {
      _mainSplitView = [[NSSplitView alloc] initWithFrame: mainFrame];
      [_mainSplitView setVertical: YES];
      [_mainSplitView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [contentView addSubview: _mainSplitView];
      RELEASE (_mainSplitView);
    }

  if (_navigatorView == nil)
    {
      _navigatorView = [[NSView alloc] initWithFrame: navigatorFrame];
      [_navigatorView setAutoresizingMask: NSViewHeightSizable];
      [_mainSplitView addSubview: _navigatorView];
      RELEASE (_navigatorView);
    }

  if (_contentSplitView == nil)
    {
      _contentSplitView = [[NSSplitView alloc] initWithFrame: contentFrame];
      [_contentSplitView setVertical: YES];
      [_contentSplitView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_mainSplitView addSubview: _contentSplitView];
      RELEASE (_contentSplitView);
    }

  if (_editorView == nil)
    {
      _editorView = [[NSView alloc] initWithFrame: editorFrame];
      [_editorView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_contentSplitView addSubview: _editorView];
      RELEASE (_editorView);
    }

  if (_inspectorView == nil)
    {
      _inspectorView = [[NSView alloc] initWithFrame: inspectorFrame];
      [_inspectorView setAutoresizingMask: NSViewHeightSizable];
      [_contentSplitView addSubview: _inspectorView];
      RELEASE (_inspectorView);
    }

  if (_bottomView == nil)
    {
      _bottomView = [[NSView alloc] initWithFrame: bottomFrame];
      [_bottomView setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
      // Retained while hidden and detached from the editor split view.
    }

  [self setupToolbar];
  [self setupNavigatorArea];
  [self setupEditorArea];
  [self setupInspectorArea];
  [self setupBottomPanel];

  // Configure split views
  if (_mainSplitView)
    {
      [_mainSplitView setDelegate: self];
      [_mainSplitView setDividerStyle: NSSplitViewDividerStyleThin];
    }

  if (_contentSplitView)
    {
      [_contentSplitView setDelegate: self];
      [_contentSplitView setDividerStyle: NSSplitViewDividerStyleThin];
    }

  // Set initial visibility
  [self setNavigatorVisible: _navigatorVisible];
  [self setInspectorVisible: _inspectorVisible];
  [self setBottomPanelVisible: _bottomPanelVisible];
}

- (void) setupToolbar
{
  [_toolbarController setupToolbar];
}

- (void) selectArchitecture: (NSPopUpButton *)sender
{
  [_toolbarController selectArchitecture: sender];
}

- (void) stopBuildClock: (id)sender
{
  if (_buildStartedAt > 0)
    {
      _buildDuration
          = MAX (0, [NSDate timeIntervalSinceReferenceDate] - _buildStartedAt);
      _hasBuildDuration = YES;
      _buildStartedAt = 0;
    }
  [_buildStatusTimer invalidate];
  DESTROY (_buildStatusTimer);
}

- (NSString *) buildStatusText
{
  NSString *name = [[_project projectPath] lastPathComponent];
  if ([[name pathExtension] isEqual: @"xcodeproj"] ||
      [[name pathExtension] isEqual: @"pcproj"])
    name = [name stringByDeletingPathExtension];
  if (![name length])
    name = @"No Project";
  NSString *branch =
      [YCodeGitController branchForDirectory: [_project projectDirectoryPath]];
  if ([branch length])
    name = [NSString stringWithFormat: @"%@ - Git: %@", name, branch];
  NSString *activity = @"Ready";
  switch ([[_project buildSystem] status])
    {
    case YCodeBuildStatusBuilding:
      activity = [[_project buildSystem] isPreparingDebugSession]
                     ? @"Building for Debug"
                     : @"Building";
      break;
    case YCodeBuildStatusRunning:
      activity = [[_project buildSystem] isDebugging]
                     ? [[[_project buildSystem] debugger] sessionDescription]
                     : @"Running";
      break;
    case YCodeBuildStatusCleaning:
      activity = @"Cleaning";
      break;
    case YCodeBuildStatusTesting:
      activity = @"Testing";
      break;
    case YCodeBuildStatusFailed:
      activity = @"Failed";
      break;
    case YCodeBuildStatusCancelled:
      activity = @"Cancelled";
      break;
    default:
      break;
    }
  NSTimeInterval duration
      = _buildStartedAt > 0 ? MAX (0, [NSDate timeIntervalSinceReferenceDate]
                                          - _buildStartedAt)
                            : _buildDuration;
  NSString *time = (_hasBuildDuration || _buildStartedAt > 0)
                       ? [NSString stringWithFormat: @"%.1fs", duration]
                       : @"—";
  YCodeEditorDocument *document = [_editorController currentDocument];
  NSString *encoding = [document fileEncodingName];
  if ([encoding length])
    name = [NSString stringWithFormat: @"%@ - %@", name, encoding];
  NSTextView *view = [document textView];
  if (view)
    {
      NSString *text = [view string];
      NSUInteger location = MIN ([view selectedRange].location, [text length]);
      NSUInteger row = 1;
      NSUInteger start = 0;
      while (start < location)
        {
          NSUInteger end, contentsEnd;
          [text getLineStart: NULL
                         end: &end
                 contentsEnd: &contentsEnd
                    forRange: NSMakeRange (start, 0)];
          if (end > location || end <= start)
            break;
          /* The last unterminated line still contains the caret at EOF. */
          if (end == contentsEnd)
            break;
          start = end;
          row++;
        }
      return
          [NSString stringWithFormat: @"%@ - Col %lu, Row %lu - %@ - %@", name,
                                     (unsigned long)(location - start + 1),
                                     (unsigned long)row, activity, time];
    }
  return [NSString stringWithFormat: @"%@ - %@ - %@", name, activity, time];
}

- (void) cursorPositionChanged: (NSNotification *)notification
{
  if ([notification object] == [[_editorController currentDocument] textView])
    [self updateBuildStatus: nil];
}

- (void) updateBuildStatus: (id)sender
{
  if ([[_project buildSystem] status] != YCodeBuildStatusBuilding)
    [self stopBuildClock: nil];
  NSString *text = [self buildStatusText];
  [_toolbarController displayStatus: text];
}

- (void) refreshTargetSelectors
{
  [_toolbarController refreshTargetSelectors];
}

- (void) selectBuildTarget: (NSPopUpButton *)sender
{
  [_toolbarController selectBuildTarget: sender];
}

- (void) setupNavigatorArea
{
  if (_navigatorTabView == nil)
    {
      _navigatorTabView =
          [[NSTabView alloc] initWithFrame: [_navigatorView bounds]];
      [_navigatorTabView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_navigatorView addSubview: _navigatorTabView];
      RELEASE (_navigatorTabView);
      {
        NSEnumerator *titleEnumerator =
            [[NSArray arrayWithObjects: @"Project", @"Search", @"Test", nil]
                objectEnumerator];
        NSString *title;
        while ((title = [titleEnumerator nextObject]) != nil)
          {
            NSTabViewItem *item = [[NSTabViewItem alloc]
                initWithIdentifier: [title lowercaseString]];
            [item setLabel: title];
            NSView *content =
                [[NSView alloc] initWithFrame: [_navigatorTabView contentRect]];
            [item setView: content];
            RELEASE (content);
            [_navigatorTabView addTabViewItem: item];
            RELEASE (item);
          }
      }
    }

  [self setupResultNavigators];

  if (_navigatorOutlineView == nil)
    {
      NSView *projectView = [[_navigatorTabView tabViewItemAtIndex: 0] view];
      NSRect outlineFrame = [projectView bounds];
      NSScrollView *scrollView = nil;
      NSTableColumn *column = nil;

      _navigatorOutlineView =
          [[YCodeNavigatorOutlineView alloc] initWithFrame: outlineFrame];
      [_navigatorOutlineView setAutoresizingMask: NSViewNotSizable];
      [_navigatorOutlineView setHeaderView: nil];
      [_navigatorOutlineView setGridStyleMask: NSTableViewGridNone];
      [_navigatorOutlineView setColumnAutoresizingStyle:
                                 NSTableViewLastColumnOnlyAutoresizingStyle];

      column = [[NSTableColumn alloc] initWithIdentifier: @"name"];
      [column setTitle: @"Project"];
      [column setMinWidth: 0];
      [column setResizingMask: NSTableColumnAutoresizingMask];
      [column setWidth: NSWidth (outlineFrame)];
      [_navigatorOutlineView addTableColumn: column];
      [_navigatorOutlineView setOutlineTableColumn: column];
      RELEASE (column);

      // A table's frame is sized by its columns and rows, not by its pane.
      scrollView
          = AUTORELEASE ([[NSScrollView alloc] initWithFrame: outlineFrame]);
      [scrollView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [scrollView setHasVerticalScroller: YES];
      [scrollView setBorderType: NSNoBorder];
      [scrollView setHasHorizontalScroller: NO];
      [scrollView setDocumentView: _navigatorOutlineView];
      [projectView addSubview: scrollView];
      [_navigatorOutlineView sizeToFit];
      RELEASE (_navigatorOutlineView);
    }

  if (_navigatorOutlineView)
    {
      [_navigatorController setOutlineView: _navigatorOutlineView];
      [_navigatorOutlineView setMenu: [_navigatorController contextMenu]];
    }
}

- (void) setupEditorArea
{
  if (_editorSplitView == nil)
    {
      _editorSplitView =
          [[NSSplitView alloc] initWithFrame: [_editorView bounds]];
      [_editorSplitView setVertical: NO];
      [_editorSplitView setDividerStyle: NSSplitViewDividerStyleThin];
      [_editorSplitView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_editorView addSubview: _editorSplitView];
      RELEASE (_editorSplitView);
    }
  if (_editorTabView == nil)
    {
      _editorTabView =
          [[YCodeEditorTabView alloc] initWithFrame: [_editorSplitView bounds]];
      [_editorTabView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_editorSplitView addSubview: _editorTabView];
      RELEASE (_editorTabView);
    }
  [_editorController setTabView: _editorTabView];
  [_editorTabView setDelegate: _editorController];
}

- (void) setupInspectorArea
{
  [_inspectors setupInspectorArea];
}

- (void) setDocumentEdited: (BOOL)edited
{
  NSEnumerator *documents =
      [[_editorController openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]) != nil)
    {
      if ([document isModified])
        edited = YES;
    }
  [super setDocumentEdited: edited];
}

- (void) fileModificationChanged: (NSNotification *)notification
{
  if (notification && [notification object] != _editorController)
    return;
  [self setDocumentEdited: [_project isDocumentEdited]];
}

- (void) registerInspectorView: (YCInspectorView *)inspector
{
  [_inspectors registerInspectorView: inspector];
}

- (void) updateInspectors: (NSNotification *)notification
{
  [_inspectors updateInspectors: notification];
}

- (void) setupBottomPanel
{
  // Reusing the text view in a second scroll view leaves stale clip observers.
  if ([_bottomTabView numberOfTabViewItems] > 0)
    return;
  if (_bottomTabView == nil)
    {
      _bottomTabView = [[NSTabView alloc] initWithFrame: [_bottomView bounds]];
      [_bottomTabView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_bottomView addSubview: _bottomTabView];
      RELEASE (_bottomTabView);
    }

  if (_consoleTextView == nil)
    {
      _consoleTextView =
          [[YCTranscriptTextView alloc] initWithFrame: [_bottomView bounds]];
      [_consoleTextView setEditable: NO];
      [_consoleTextView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    }

  if (_bottomTabView)
    {
      [_bottomTabView setDelegate: self];

      // Add console tab
      NSTabViewItem *consoleTab =
          [[NSTabViewItem alloc] initWithIdentifier: @"console"];
      [consoleTab setLabel: @"Console"];
      [consoleTab setView: YCodeScrollViewWithDocumentView (_consoleTextView)];
      [_bottomTabView addTabViewItem: consoleTab];
      RELEASE (consoleTab);

      // Add issues tab
      [_issues setup];
      [_debuggerPane setup];
      NSTabViewItem *terminalTab =
          [[NSTabViewItem alloc] initWithIdentifier: @"terminal"];
      [terminalTab setLabel: @"Terminal"];
      _terminalView = [[YCodeTerminalView alloc]
          initWithFrame: [_bottomTabView contentRect]];
      [terminalTab setView: _terminalView];
      [_bottomTabView addTabViewItem: terminalTab];
      RELEASE (_terminalView);
      RELEASE (terminalTab);
    }
}

#pragma mark - Panel Visibility

- (BOOL) isNavigatorVisible
{
  return _navigatorVisible;
}

- (void) setNavigatorVisible: (BOOL)visible
{
  if (_navigatorVisible != visible)
    {
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      [defaults setBool: !visible forKey: @"YCodeNavigatorHidden"];
      [defaults synchronize];
    }
  _restoringSidebars = YES;
  _navigatorVisible = visible;
  if (_navigatorView)
    {
      [_navigatorView setHidden: !visible];

      // Adjust split view
      if (_mainSplitView && [[_mainSplitView subviews] count] > 0)
        {
          NSView *firstSubview = [[_mainSplitView subviews] objectAtIndex: 0];
          if (visible)
            {
              [firstSubview
                  setFrame: NSMakeRect (0, 0, _navigatorWidth,
                                       NSHeight ([firstSubview frame]))];
            }
          else
            {
              [firstSubview
                  setFrame: NSMakeRect (0, 0, 0,
                                       NSHeight ([firstSubview frame]))];
            }
#ifdef GNUSTEP
          [_mainSplitView adjustSubviews];
#else
          [self splitView: _mainSplitView
              resizeSubviewsWithOldSize: [_mainSplitView bounds].size];
#endif
        }
    }
  [self restoreSidebarWidths];
  _restoringSidebars = NO;
}

- (BOOL) isInspectorVisible
{
  return _inspectorVisible;
}

- (void) setInspectorVisible: (BOOL)visible
{
  if (_inspectorVisible != visible)
    {
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      [defaults setBool: !visible forKey: @"YCodeInspectorHidden"];
      [defaults synchronize];
    }
  _restoringSidebars = YES;
  _inspectorVisible = visible;
  if (_inspectorView)
    {
      [_inspectorView setHidden: !visible];

      // Adjust split view
      if (_contentSplitView && [[_contentSplitView subviews] count] > 1)
        {
          NSView *lastSubview = [[_contentSplitView subviews] lastObject];
          if (visible)
            {
              [lastSubview
                  setFrame: NSMakeRect (0, 0, _inspectorWidth,
                                       NSHeight ([lastSubview frame]))];
            }
          else
            {
              [lastSubview
                  setFrame: NSMakeRect (0, 0, 0,
                                       NSHeight ([lastSubview frame]))];
            }
#ifdef GNUSTEP
          [_contentSplitView adjustSubviews];
#else
          [self splitView: _contentSplitView
              resizeSubviewsWithOldSize: [_contentSplitView bounds].size];
#endif
        }
    }
  [self restoreSidebarWidths];
  _restoringSidebars = NO;
}

- (BOOL) isBottomPanelVisible
{
  return _bottomPanelVisible;
}

- (void) setBottomPanelVisible: (BOOL)visible
{
  _bottomPanelVisible = visible;
  if (!_editorSplitView || !_bottomView)
    return;
  _restoringBottomPanel = YES;
  if (visible && [_bottomView superview] == nil)
    {
      CGFloat height = NSHeight ([_editorSplitView bounds]);
      CGFloat panelHeight = _buildPanelHeight > 0 ? _buildPanelHeight : 220;
      panelHeight
          = MIN (panelHeight,
                 MAX (0, height - 100 - [_editorSplitView dividerThickness]));
      [_bottomView
          setFrame: NSMakeRect (0, 0, NSWidth ([_editorSplitView bounds]),
                               panelHeight)];
      [_bottomView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_editorSplitView addSubview: _bottomView];
      [_editorSplitView adjustSubviews];
      CGFloat position
          = height - panelHeight - [_editorSplitView dividerThickness];
#ifdef GNUSTEP
      position += [_editorSplitView dividerThickness] / 2;
#endif
      [_editorSplitView setPosition: MAX (0, position) ofDividerAtIndex: 0];
    }
  else if (!visible && [_bottomView superview])
    {
      [_bottomView removeFromSuperview];
      [_editorSplitView adjustSubviews];
    }
  _restoringBottomPanel = NO;
}

#pragma mark - Actions

- (IBAction) toggleNavigator: (id)sender
{
  [self setNavigatorVisible: !_navigatorVisible];
}

- (IBAction) toggleInspector: (id)sender
{
  [self setInspectorVisible: !_inspectorVisible];
}

- (IBAction) toggleBottomPanel: (id)sender
{
  [self setBottomPanelVisible: !_bottomPanelVisible];
}

- (NSAttributedString *) decodeOutput: (NSString *)output
                              stream: (NSString *)stream
{
  if (!_ansiDecoders)
    _ansiDecoders = [NSMutableDictionary new];
  YCodeANSITranscript *decoder = [_ansiDecoders objectForKey: stream];
  if (!decoder)
    {
      decoder = AUTORELEASE ([YCodeANSITranscript new]);
      [_ansiDecoders setObject: decoder forKey: stream];
    }
  NSString *pane =
      [stream hasPrefix: @"issue"]
          ? @"Issues"
          : ([stream isEqual: @"debugger"] ? @"Debugger" : @"Console");
  [decoder setFont: [YCodePreferences fontForPane: pane]];
  return [decoder decode: output];
}

- (void) appendConsoleOutput: (NSString *)output
{
  if (!_consoleTextView || !output)
    return;
  NSTextStorage *storage = [_consoleTextView textStorage];
  [storage appendAttributedString: [self decodeOutput: output
                                              stream: @"console"]];
  [_consoleTextView scrollRangeToVisible: NSMakeRange ([storage length], 0)];
}

- (NSString *) chooseRunExecutable
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setTitle: @"Choose Project Executable"];
  [panel
      setMessage:
          @"Select the executable to use for Run and Debug. Build first if needed. For an application, select the executable inside its bundle."];
  [panel setCanChooseDirectories: NO];
  [panel setCanChooseFiles: YES];
  [panel setAllowsMultipleSelection: NO];
  [panel setTreatsFilePackagesAsDirectories: YES];
  [panel
      setDirectoryURL: [NSURL fileURLWithPath: [_project projectDirectoryPath]]];
  return [panel runModal] == NSModalResponseOK ? [[panel URL] path] : nil;
}

/* Resolve and persist a directory project's executable only for Run/Debug. */
- (BOOL) prepareRun
{
  if (!_project || [[_project buildSystem] isBusy])
    return NO;
  if (![_project isDirectoryProject])
    return YES;
  id configured = [[_project settings] objectForKey: @"Executable"];
  if ([configured isKindOfClass: [NSString class]] && [configured length])
    return YES;
  NSString *executable = [_project settingsExecutablePath];
  if (![executable length])
    {
      executable = [self chooseRunExecutable];
      if (![executable length])
        return NO;
      BOOL directory = NO;
      NSFileManager *manager = [NSFileManager defaultManager];
      if (![manager fileExistsAtPath: executable isDirectory: &directory]
          || directory || ![manager isExecutableFileAtPath: executable])
        {
          NSAlert *alert = AUTORELEASE ([[NSAlert alloc] init]);
          [alert setMessageText: @"The selected file is not executable."];
          [alert runModal];
          return NO;
        }
      NSString *root =
          [[_project projectDirectoryPath] stringByAppendingString: @"/"];
      if ([executable hasPrefix: root])
        executable = [executable substringFromIndex: [root length]];
    }
  RETAIN (configured);
  [[_project settings] setObject: executable forKey: @"Executable"];
  BOOL saved = [_project saveProjectToPath: [_project projectPath]];
  if (!saved)
    {
      if (configured)
        [[_project settings] setObject: configured forKey: @"Executable"];
      else
        [[_project settings] removeObjectForKey: @"Executable"];
      NSAlert *alert = AUTORELEASE ([[NSAlert alloc] init]);
      [alert setMessageText: @"The project settings could not be saved."];
      [alert runModal];
    }
  RELEASE (configured);
  return saved;
}

- (BOOL) prepareBuild
{
  if (!_project || [[_project buildSystem] isBusy])
    return NO;
  [self setBottomPanelVisible: YES];
  [_bottomTabView selectTabViewItemWithIdentifier: @"console"];
  if (![_editorController saveAllFiles])
    {
      [self appendConsoleOutput:
                @"Build cancelled: unable to save edited files.\n"];
      return NO;
    }
  NSError *error = nil;
  if ([_project isDocumentEdited]
      && ![_project saveProjectToPath: [_project projectPath] error: &error])
    {
      [self appendConsoleOutput:
                error
                    ? [NSString stringWithFormat: @"Build cancelled. %@\n",
                                                 [error localizedDescription]]
                    : @"Build cancelled: unable to save the project.\n"];
      return NO;
    }
  return YES;
}

- (void) updateDebuggerViews
{
  [_debuggerPane updateDebuggerViews];
}

- (void) debuggerDidChange: (NSNotification *)notification
{
  [_debuggerPane debuggerDidChange: notification];
}

- (void) buildSystem: (id)buildSystem didReceiveDebuggerOutput: (NSString *)output
{
  [_debuggerPane buildSystem: buildSystem didReceiveDebuggerOutput: output];
}

- (BOOL) validateDebuggerAction: (SEL)action tag: (NSInteger)tag
{
  return [_debuggerPane validateDebuggerAction: action tag: tag];
}

- (IBAction) debugProject: (id)sender
{
  [_debuggerPane debugProject: sender];
}

- (IBAction) debugAction: (id)sender
{
  [_debuggerPane debugAction: sender];
}

- (IBAction) debugConsoleCommand: (id)sender
{
  [_debuggerPane debugConsoleCommand: sender];
}

- (IBAction) toggleBreakpoint: (id)sender
{
  [_debuggerPane toggleBreakpoint: sender];
}

- (void) buildSystem: (id)buildSystem
      stoppedAtFile: (NSString *)file
               line: (NSUInteger)line
{
  [_debuggerPane buildSystem: buildSystem stoppedAtFile: file line: line];
}

- (IBAction) runProject: (id)sender
{
  if ([self prepareRun] && [self prepareBuild])
    [_project runProject];
}

- (IBAction) buildProject: (id)sender
{
  if ([self prepareBuild])
    [_project buildProject];
}

- (IBAction) cleanProject: (id)sender
{
  if (!_project || [[_project buildSystem] isBusy])
    return;
  [self setBottomPanelVisible: YES];
  [_bottomTabView selectTabViewItemWithIdentifier: @"console"];
  [_project cleanProject];
}

- (IBAction) stopProject: (id)sender
{
  [[_project buildSystem] stop];
}

- (BOOL) validateToolbarItem: (NSToolbarItem *)item
{
  return [_toolbarController validateToolbarItem: item];
}

- (void) buildSystemDidStartBuild: (id)buildSystem
{
  [self stopBuildClock: nil];
  _buildStartedAt = [NSDate timeIntervalSinceReferenceDate];
  _buildStatusTimer = RETAIN ([NSTimer
      scheduledTimerWithTimeInterval: 0.1
                              target: self
                            selector: @selector (updateBuildStatus:)
                            userInfo: nil
                             repeats: YES]);
  [self refreshTargetSelectors];
  [_ansiDecoders removeAllObjects];
  [_issues beginBuild];
  [self appendConsoleOutput: @"Building project...\n"];
}

- (void) buildSystemDidFinishBuild: (id)buildSystem success: (BOOL)success
{
  if (success)
    [_navigatorController refreshApplicationIcons];
  [self refreshTargetSelectors];
  [_issues finishDiagnostics];
  [self appendConsoleOutput: success ? @"Build succeeded.\n"
                                    : @"Build failed.\n"];
  [self setBottomPanelVisible: YES];
  if ([_issues hasIssues])
    [_bottomTabView selectTabViewItemWithIdentifier: @"issues"];
}

- (void) buildSystemDidStartRun: (id)buildSystem
{
  [self setBottomPanelVisible: YES];
  [self refreshTargetSelectors];
  [self updateDebuggerViews];
  [_ansiDecoders removeAllObjects];
  [_bottomTabView selectTabViewItemWithIdentifier: [buildSystem isDebugging]
                                                      ? @"debugger"
                                                      : @"console"];
  if ([buildSystem isDebugging])
    [self buildSystem: buildSystem
        didReceiveDebuggerOutput:
            @"Starting debugger. Click the source gutter to add/remove breakpoints; Shift-click to enable/disable.\n"];
  else
    [self appendConsoleOutput: @"Starting project session...\n"];
}

- (void) buildSystemDidFinishRun: (id)buildSystem
{
  [self refreshTargetSelectors];
  [self updateDebuggerViews];
  [self appendConsoleOutput: [(YCodeBuildSystem *)buildSystem status]
                                    == YCodeBuildStatusFailed
                                ? @"Run failed.\n"
                                : @"Project exited.\n"];
}

- (void) buildSystemDidStartClean: (id)buildSystem
{
  [self refreshTargetSelectors];
}

- (void) buildSystemDidFinishClean: (id)buildSystem
{
  [_navigatorController refreshApplicationIcons];
  [self refreshTargetSelectors];
}

- (void) buildSystemDidCancel: (id)buildSystem
{
  [self refreshTargetSelectors];
  [_tests cancel];
  [_issues finishDiagnostics];
  [self appendConsoleOutput: @"Project stopped.\n"];
}

- (void) buildSystem: (id)buildSystem didReceiveOutput: (NSString *)output
{
  [self appendConsoleOutput: output];
  [_tests receive: output error: NO];
  [_issues receive: output error: NO];
}

- (void) buildSystem: (id)buildSystem didReceiveError: (NSString *)error
{
  if ([buildSystem isDebugging])
    [self buildSystem: buildSystem didReceiveDebuggerOutput: error];
  else
    {
      NSTextStorage *storage = [_consoleTextView textStorage];
      [storage appendAttributedString: [self decodeOutput: error
                                                  stream: @"consoleErrors"]];
      [_consoleTextView
          scrollRangeToVisible: NSMakeRange ([storage length], 0)];
    }
  [_tests receive: error error: YES];
  [_issues receive: error error: YES];
}

#pragma mark - Search and Tests

- (void) closeWorkflowPanels: (NSNotification *)notification
{
  [_gitController close];
  DESTROY (_gitController);
  [_projectReplace close];
  DESTROY (_projectReplace);
}

- (IBAction) replaceInProject: (id)sender
{
  if (!_project)
    return;
  if (!_projectReplace)
    _projectReplace =
        [[YCodeProjectReplace alloc] initWithWindowController: self];
  [_projectReplace show];
}

- (IBAction) showSourceControl: (id)sender
{
  if (!_project)
    return;
  if (!_gitController)
    _gitController =
        [[YCodeGitController alloc] initWithWindowController: self];
  [_gitController show];
}

- (void) setupResultNavigators
{
  if ([_search isInstalled])
    return;
  NSUInteger index;
  for (index = 1; index <= 2; index++)
    {
      NSView *view = [[_navigatorTabView tabViewItemAtIndex: index] view];
      NSRect bounds = [view bounds];
      NSControl *control;
      if (index == 1)
        {
          NSSearchField *field = AUTORELEASE ([[NSSearchField alloc]
              initWithFrame: NSMakeRect (4, NSHeight (bounds) - 30,
                                        MAX (0, NSWidth (bounds) - 8), 24)]);
          [[field cell] setPlaceholderString: @"Search project"];
          [[field cell] setSendsWholeSearchString: YES];
          control = field;
          [control setAction: @selector (searchProject:)];
        }
      else
        {
          NSButton *button = AUTORELEASE ([[NSButton alloc]
              initWithFrame: NSMakeRect (4, NSHeight (bounds) - 30,
                                        MAX (0, NSWidth (bounds) - 8), 24)]);
          [button setTitle: @"Run Tests"];
          [button setBezelStyle: NSRoundedBezelStyle];
          control = button;
          [control setAction: @selector (testProject:)];
        }
      [control setTarget: self];
      [control setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      [view addSubview: control];
      NSTextField *status = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (4, NSHeight (bounds) - 58,
                                    MAX (0, NSWidth (bounds) - 8), 24)]);
      [status setEditable: NO];
      [status setBezeled: NO];
      [status setDrawsBackground: NO];
      [status setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      [status setStringValue: index == 1 ? @"Enter text and press Return."
                                        : @"No tests run yet."];
      [view addSubview: status];
      NSRect resultsFrame = NSMakeRect (0, 0, NSWidth (bounds),
                                        MAX (0, NSHeight (bounds) - 62));
      NSTableView *table
          = AUTORELEASE ([[NSTableView alloc] initWithFrame: resultsFrame]);
      NSTableColumn *column
          = AUTORELEASE ([[NSTableColumn alloc] initWithIdentifier: @"result"]);
      [column setWidth: 600];
      [column setEditable: NO];
      [table addTableColumn: column];
      [table setHeaderView: nil];
      [table setGridStyleMask: NSTableViewGridNone];
      [table setRowHeight: 38];
      [[column dataCell] setWraps: YES];
      NSScrollView *scrollView = YCodeScrollViewWithDocumentView (table);
      // An empty table shrinks to its rows; the viewport must retain the
      // full area below the search controls rather than the table's frame.
      [scrollView setFrame: resultsFrame];
      [view addSubview: scrollView];
      if (index == 1)
        [_search installTable: table
                       status: status
                        field: (NSSearchField *)control];
      else
        [_tests installTable: table status: status];
    }
}

- (NSArray *) projectSearchPaths
{
  return [_search projectSearchPaths];
}

- (IBAction) searchProject: (id)sender
{
  [_search searchProject: sender];
}

- (void) openSearchResult: (id)sender
{
  [_search openSearchResult: sender];
}

- (void) openTestResult: (id)sender
{
  [_tests openTestResult: sender];
}

- (IBAction) testProject: (id)sender
{
  [_tests testProject: sender];
}

- (void) buildSystemDidStartTests: (id)buildSystem
{
  [_tests buildSystemDidStartTests: buildSystem];
}

- (void) buildSystemDidFinishTests: (id)buildSystem success: (BOOL)success
{
  [_tests buildSystemDidFinishTests: buildSystem success: success];
}

#pragma mark - Build Issues

- (void) tabView: (NSTabView *)tabView didSelectTabViewItem: (NSTabViewItem *)item
{
  if (tabView == _bottomTabView)
    [_issues sizeIssuesColumn: nil];
  if (tabView == _bottomTabView && [[item identifier] isEqual: @"terminal"]
      && _project)
    {
      NSError *error = nil;
      if (![_terminalView startInDirectory: [_project projectDirectoryPath]
                                     error: &error])
        [[NSAlert alertWithError: error] runModal];
      [[self window] makeFirstResponder: _terminalView];
    }
}

- (BOOL) isTerminalVisible
{
  return _bottomPanelVisible &&
         [[[_bottomTabView selectedTabViewItem] identifier]
             isEqual: @"terminal"];
}

- (IBAction) openTerminal: (id)sender
{
  if (!_project)
    return;
  if ([self isTerminalVisible])
    {
      [[self window]
          makeFirstResponder: [[_editorController currentDocument] textView]];
      [self setBottomPanelVisible: NO];
      return;
    }
  [self setBottomPanelVisible: YES];
  [_bottomTabView selectTabViewItemWithIdentifier: @"terminal"];
  // Selecting an already-selected tab does not always send a delegate callback.
  [self tabView: _bottomTabView
      didSelectTabViewItem: [_bottomTabView selectedTabViewItem]];
}

- (void) openBuildIssue: (id)sender
{
  [_issues openBuildIssue: sender];
}

#pragma mark - Controllers

- (YCodeProjectNavigatorController *) navigatorController
{
  return _navigatorController;
}

- (YCodeEditorController *) editorController
{
  return _editorController;
}

- (NSTabView *) bottomTabView
{
  return _bottomTabView;
}

- (NSTabView *) navigatorTabView
{
  return _navigatorTabView;
}

- (NSView *) inspectorView
{
  return _inspectorView;
}

- (NSView *) bottomView
{
  return _bottomView;
}

@end
