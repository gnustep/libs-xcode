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

#import "YCodePreferences.h"
#import "YCodeSyntaxHighlighter.h"
#import "YCodeControlIcons.h"
#import "YCodeVariablesView.h"
#import "YCodeWindowController.h"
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
  if ([item action] == @selector (delete:))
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

/* AppKit no longer inserts separator items; use a fixed space instead. */
#ifdef GNUSTEP
#define YCodeToolbarSeparatorItemIdentifier NSToolbarSeparatorItemIdentifier
#else
#define YCodeToolbarSeparatorItemIdentifier NSToolbarSpaceItemIdentifier
#endif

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

/* Read-only output still supports selection and familiar copy shortcuts. */
@interface YCTranscriptTextView : NSTextView
@end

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

/* Stateful ANSI transcript decoder. Cursor controls are consumed: these panes
   are append-only transcripts, rather than terminal emulators. */
@interface YCANSITranscript : NSObject
{
  NSMutableDictionary *_attributes;
  NSMutableString *_sequence;
  NSUInteger _state;
  NSFont *_font;
  BOOL _bold;
}

- (NSAttributedString *) decode: (NSString *)text;
- (void) setFont: (NSFont *)font;
@end

@implementation YCANSITranscript
- (id) init
{
  if ((self = [super init]))
    {
      _font = RETAIN ([YCodePreferences fontForPane: @"Console"]);
      _attributes = [NSMutableDictionary new];
      _sequence = [NSMutableString new];
      [_attributes setObject: _font forKey: NSFontAttributeName];
      [_attributes setObject: [NSColor textColor]
                      forKey: NSForegroundColorAttributeName];
    }
  return self;
}

- (void) dealloc
{
  [_font release];
  [_attributes release];
  [_sequence release];
  [super dealloc];
}

- (void) setFont: (NSFont *)font
{
  ASSIGN (_font, font);
  NSFont *styled
      = _bold ? [[NSFontManager sharedFontManager] convertFont: _font
                                                   toHaveTrait: NSBoldFontMask]
              : _font;
  [_attributes setObject: styled ?: _font forKey: NSFontAttributeName];
}

- (NSColor *) color: (NSInteger)index
{
  static const unsigned char palette[16][3] = {
    { 0, 0, 0 },     { 170, 0, 0 },    { 0, 170, 0 },    { 170, 85, 0 },
    { 0, 0, 170 },   { 170, 0, 170 },  { 0, 170, 170 },  { 170, 170, 170 },
    { 85, 85, 85 },  { 255, 85, 85 },  { 85, 255, 85 },  { 255, 255, 85 },
    { 85, 85, 255 }, { 255, 85, 255 }, { 85, 255, 255 }, { 255, 255, 255 }
  };
  if (index < 0 || index > 255)
    return nil;
  if (index < 16)
    return [NSColor colorWithCalibratedRed: palette[index][0] / 255.0
                                     green: palette[index][1] / 255.0
                                      blue: palette[index][2] / 255.0
                                     alpha: 1];
  if (index >= 232)
    return [NSColor colorWithCalibratedWhite: (8 + (index - 232) * 10) / 255.0
                                       alpha: 1];
  NSInteger n = index - 16;
  NSInteger r = n / 36, g = (n / 6) % 6, b = n % 6;
  return [NSColor colorWithCalibratedRed: (r ? 55 + r * 40 : 0) / 255.0
                                   green: (g ? 55 + g * 40 : 0) / 255.0
                                    blue: (b ? 55 + b * 40 : 0) / 255.0
                                   alpha: 1];
}

- (void) applyStyle
{
  NSArray *codes = [_sequence componentsSeparatedByString: @";"];
  NSUInteger i;
  for (i = 0; i < [codes count]; i++)
    {
      NSInteger code = [[codes objectAtIndex: i] integerValue];
      NSColor *color = nil;
      NSString *key = NSForegroundColorAttributeName;
      if (code == 0)
        {
          _bold = NO;
          [_attributes removeAllObjects];
          [_attributes setObject: _font forKey: NSFontAttributeName];
          [_attributes setObject: [NSColor textColor]
                          forKey: NSForegroundColorAttributeName];
        }
      else if (code == 1 || code == 22)
        {
          _bold = code == 1;
          [self setFont: _font];
        }
      else if (code == 4 || code == 24)
        [_attributes
            setObject: [NSNumber numberWithInt: code == 4
                                                  ? NSUnderlineStyleSingle
                                                  : NSUnderlineStyleNone]
               forKey: NSUnderlineStyleAttributeName];
      else if (code == 39)
        [_attributes setObject: [NSColor textColor]
                        forKey: NSForegroundColorAttributeName];
      else if (code == 49)
        [_attributes removeObjectForKey: NSBackgroundColorAttributeName];
      else if ((code >= 30 && code <= 37) || (code >= 90 && code <= 97))
        color = [self color: code >= 90 ? code - 90 + 8 : code - 30];
      else if ((code >= 40 && code <= 47) || (code >= 100 && code <= 107))
        {
          key = NSBackgroundColorAttributeName;
          color = [self color: code >= 100 ? code - 100 + 8 : code - 40];
        }
      else if ((code == 38 || code == 48) && i + 1 < [codes count])
        {
          key = code == 38 ? NSForegroundColorAttributeName
                           : NSBackgroundColorAttributeName;
          NSInteger mode = [[codes objectAtIndex: ++i] integerValue];
          if (mode == 5 && i + 1 < [codes count])
            color = [self color: [[codes objectAtIndex: ++i] integerValue]];
          else if (mode == 2 && i + 3 < [codes count])
            {
              NSInteger red = [[codes objectAtIndex: ++i] integerValue];
              NSInteger green = [[codes objectAtIndex: ++i] integerValue];
              NSInteger blue = [[codes objectAtIndex: ++i] integerValue];
              CGFloat r = MAX (0, MIN (255, red)) / 255.0;
              CGFloat g = MAX (0, MIN (255, green)) / 255.0;
              CGFloat b = MAX (0, MIN (255, blue)) / 255.0;
              color = [NSColor colorWithCalibratedRed: r
                                                green: g
                                                 blue: b
                                                alpha: 1];
            }
          else
            break;
        }
      if (color)
        [_attributes setObject: color forKey: key];
    }
}

- (NSAttributedString *) decode: (NSString *)text
{
  NSMutableAttributedString *result
      = AUTORELEASE ([[NSMutableAttributedString alloc] init]);
  NSUInteger i, start = 0;
  for (i = 0; i < [text length]; i++)
    {
      unichar c = [text characterAtIndex: i];
      if (_state == 0 && c != 27)
        continue;
      if (_state == 0)
        {
          if (i > start)
            [result
                appendAttributedString:
                    AUTORELEASE ([[NSAttributedString alloc]
                        initWithString: [text substringWithRange: NSMakeRange (
                                                                    start,
                                                                    i - start)]
                            attributes: _attributes])];
          _state = 1;
        }
      else if (_state == 1)
        {
          [_sequence setString: @""];
          _state
              = c == '['
                    ? 2
                    : (c == ']' || c == 'P' || c == '^' || c == '_' ? 3 : 0);
        }
      else if (_state == 2)
        {
          if (c >= 0x40 && c <= 0x7e)
            {
              if (c == 'm')
                [self applyStyle];
              _state = 0;
            }
          else if ([_sequence length] < 1024)
            [_sequence appendFormat: @"%C", c];
          else
            _state = 0;
        }
      else if (_state == 3)
        {
          if (c == 7)
            _state = 0;
          else if (c == 27)
            _state = 4;
        }
      else if (_state == 4)
        _state = c == '\\' || c == 7 ? 0 : 3;
      start = i + 1;
    }
  if (start < [text length])
    [result
        appendAttributedString: AUTORELEASE ([[NSAttributedString alloc]
                                   initWithString: [text
                                                      substringFromIndex: start]
                                       attributes: _attributes])];
  return result;
}

@end

/* Custom toolbar views need their enabled state refreshed during validation,
   including after cancellation has finished draining the task's output. */
@interface YCodeTargetToolbarItem : NSToolbarItem
@end
@implementation YCodeTargetToolbarItem
- (void) validate
{
  [super validate];
  [(NSPopUpButton *)[self view]
      setEnabled: [[self target] validateToolbarItem: self]];
}

@end

static NSScrollView *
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
- (void) reloadIssueOutline;
- (void) refreshTargetSelectors;
- (void) updateBuildStatus: (id)sender;
- (void) stopBuildClock: (id)sender;
- (NSString *) buildStatusText;
- (void) populateTargetSelector: (NSPopUpButton *)selector;
- (void) appendConsoleOutput: (NSString *)output;
- (NSAttributedString *) decodeOutput: (NSString *)output
                              stream: (NSString *)stream;
- (void) consumeDiagnostics: (NSString *)output buffer: (NSMutableString *)buffer;
- (void) finishDiagnostics;
- (void) parseDiagnosticLine: (NSString *)line;
- (void) openBuildIssue: (id)sender;
- (void) setupResultNavigators;
- (void) consumeTestOutput: (NSString *)output buffer: (NSMutableString *)buffer;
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

- (void) fontsChanged: (NSNotification *)notification
{
  NSArray *views =
      [NSArray arrayWithObjects: _consoleTextView, _debuggerTextView, nil];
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
  RELEASE (_lastDebuggerActivity);
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  /* Windows and their views can survive until queued AppKit events drain. */
  [_mainSplitView setDelegate: nil];
  [_contentSplitView setDelegate: nil];
  [_editorSplitView setDelegate: nil];
  [_bottomTabView setDelegate: nil];
  [_toolbar setDelegate: nil];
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
  [_issuesOutlineView setTarget: nil];
  [_issuesOutlineView setDelegate: nil];
  [_issuesOutlineView setDataSource: nil];
  [_searchResultsTable setDataSource: nil];
  [_searchResultsTable setDelegate: nil];
  [_testResultsTable setDataSource: nil];
  [_testResultsTable setDelegate: nil];
  RELEASE (_searchResults);
  RELEASE (_testResults);
  RELEASE (_testOutput);
  RELEASE (_testErrors);
  RELEASE (_bottomView);
  RELEASE (_buildIssues);
  RELEASE (_issueGroups);
  RELEASE (_issueGroupsByPath);
  RELEASE (_diagnosticOutput);
  RELEASE (_diagnosticErrors);
  RELEASE (_buildDirectories);
  RELEASE (_diagnosticPattern);
  RELEASE (_ansiDecoders);
  RELEASE (_toolDiagnosticPattern);
  RELEASE (_directoryPattern);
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
      _collectingTests = NO;
      [_searchResults removeAllObjects];
      [_testResults removeAllObjects];
      [_testOutput setString: @""];
      [_testErrors setString: @""];
      [_searchResultsTable reloadData];
      [_testResultsTable reloadData];
      [_projectSearchField setStringValue: @""];
      [_searchStatus setStringValue: @"Enter text and press Return."];
      [_testStatus setStringValue: @"No tests run yet."];
      _collectingBuildIssues = NO;
      [_issuesOutlineView deselectAll: nil];
      [_buildIssues removeAllObjects];
      [_issueGroups removeAllObjects];
      [_issueGroupsByPath removeAllObjects];
      [self reloadIssueOutline];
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
  if (!_toolbar)
    {
      _toolbar = [[NSToolbar alloc] initWithIdentifier: @"YCodeMainToolbar"];
      [_toolbar setDelegate: self];
      [_toolbar setAllowsUserCustomization: YES];
      [_toolbar setAutosavesConfiguration: YES];
      [[self window] setToolbar: _toolbar];
      if (![[NSUserDefaults standardUserDefaults]
              boolForKey: @"YCodeTargetToolbarItemAdded"])
        {
          BOOL found = NO;
          NSEnumerator *enumerator = [[_toolbar items] objectEnumerator];
          NSToolbarItem *item;
          while ((item = [enumerator nextObject]) != nil)
            if ([[item itemIdentifier] isEqual: @"scheme"])
              found = YES;
          if (!found)
            [_toolbar insertItemWithItemIdentifier: @"scheme"
                                           atIndex: MIN (3, [[_toolbar items]
                                                               count])];
          [[NSUserDefaults standardUserDefaults]
              setBool: YES
               forKey: @"YCodeTargetToolbarItemAdded"];
        }
      // Migrate the target selector's position once, preserving other custom items.
      if (![[NSUserDefaults standardUserDefaults]
              boolForKey: @"YCodeTargetToolbarAfterSeparator"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          NSUInteger targetIndex = [identifiers indexOfObject: @"scheme"];
          if (targetIndex != NSNotFound)
            [_toolbar removeItemAtIndex: targetIndex];
          identifiers = [[_toolbar items] valueForKey: @"itemIdentifier"];
          NSUInteger separatorIndex =
              [identifiers indexOfObject: YCodeToolbarSeparatorItemIdentifier];
          if (separatorIndex == NSNotFound)
            {
              separatorIndex = [identifiers count];
              [_toolbar insertItemWithItemIdentifier:
                            YCodeToolbarSeparatorItemIdentifier
                                             atIndex: separatorIndex];
            }
          [_toolbar insertItemWithItemIdentifier: @"scheme"
                                         atIndex: separatorIndex + 1];
#ifdef GNUSTEP
          // GNUstep saves removals but not programmatic insertions.
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [[NSUserDefaults standardUserDefaults]
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [[NSUserDefaults standardUserDefaults]
              setObject: configuration
                 forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [[NSUserDefaults standardUserDefaults]
              setBool: YES
               forKey: @"YCodeTargetToolbarAfterSeparator"];
          [[NSUserDefaults standardUserDefaults] synchronize];
        }
      // Add Build to older saved layouts once; subsequent customization is respected.
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      if (![defaults boolForKey: @"YCodeBuildToolbarItemAdded"])
        {
          NSArray *items = [_toolbar items];
          NSUInteger index, insertionIndex = 0;
          BOOL hasBuild = NO;
          for (index = 0; index < [items count]; index++)
            {
              NSString *identifier =
                  [[items objectAtIndex: index] itemIdentifier];
              if ([identifier isEqualToString: @"build"])
                hasBuild = YES;
              if ([identifier isEqualToString: @"run"])
                insertionIndex = index;
            }
          if (!hasBuild)
            [_toolbar insertItemWithItemIdentifier: @"build"
                                           atIndex: insertionIndex];
          [defaults setBool: YES forKey: @"YCodeBuildToolbarItemAdded"];
        }
      if (![defaults boolForKey: @"YCodeCleanAndStepToolbarItemsAdded"])
        {
          NSArray *newItems = [NSArray
              arrayWithObjects: @"clean", @"stepInto", @"stepOut", nil];
          NSArray *anchors =
              [NSArray arrayWithObjects: @"build", @"next", @"stepInto", nil];
          NSUInteger i;
          for (i = 0; i < [newItems count]; i++)
            {
              NSArray *identifiers =
                  [[_toolbar items] valueForKey: @"itemIdentifier"];
              if ([identifiers containsObject: [newItems objectAtIndex: i]])
                continue;
              NSUInteger index =
                  [identifiers indexOfObject: [anchors objectAtIndex: i]];
              if (index == NSNotFound)
                index = [identifiers
                    indexOfObject: YCodeToolbarSeparatorItemIdentifier];
              else if (i > 0)
                index++;
              if (index == NSNotFound)
                index = [identifiers count];
              [_toolbar insertItemWithItemIdentifier: [newItems objectAtIndex: i]
                                             atIndex: index];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeCleanAndStepToolbarItemsAdded"];
          [defaults synchronize];
        }
      if (![defaults boolForKey: @"YCodeArchitectureToolbarItemAdded"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          if (![identifiers containsObject: @"architecture"])
            {
              NSUInteger index = [identifiers indexOfObject: @"scheme"];
              [_toolbar insertItemWithItemIdentifier: @"architecture"
                                             atIndex: index == NSNotFound
                                                         ? [identifiers count]
                                                         : index + 1];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeArchitectureToolbarItemAdded"];
          [defaults synchronize];
        }
      if (![defaults boolForKey: @"YCodeBuildStatusToolbarItemAdded"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          if (![identifiers containsObject: @"buildStatus"])
            {
              NSUInteger index = [identifiers indexOfObject: @"architecture"];
              index = index == NSNotFound ? [identifiers count] : index + 1;
              [_toolbar insertItemWithItemIdentifier: @"buildStatus"
                                             atIndex: index];
              [_toolbar insertItemWithItemIdentifier:
                            YCodeToolbarSeparatorItemIdentifier
                                             atIndex: index + 1];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeBuildStatusToolbarItemAdded"];
          [defaults synchronize];
        }
      // Add the bottom-pane control to existing layouts once.
      if (![defaults boolForKey: @"YCodeBottomToolbarItemAdded"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          if (![identifiers containsObject: @"bottom"])
            {
              NSUInteger index = [identifiers indexOfObject: @"inspector"];
              if (index == NSNotFound)
                {
                  index = [identifiers indexOfObject: @"navigator"];
                  index
                      = index == NSNotFound ? [identifiers count] : index + 1;
                }
              [_toolbar insertItemWithItemIdentifier: @"bottom" atIndex: index];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeBottomToolbarItemAdded"];
          [defaults synchronize];
        }
    }
}

- (void) populateTargetSelector: (NSPopUpButton *)selector
{
  [selector removeAllItems];
  [selector addItemWithTitle: @"Automatic"];
  NSEnumerator *enumerator = [[[_project project] targets] objectEnumerator];
  PBXTarget *target;
  NSString *selection = [[_project buildSystem] targetName];
  while ((target = [enumerator nextObject]) != nil)
    {
      if (![[target name] length])
        continue;
      // Insert individual items so a target named Automatic remains distinct.
      NSMenuItem *entry
          = AUTORELEASE ([[NSMenuItem alloc] initWithTitle: [target name]
                                                    action: NULL
                                             keyEquivalent: @""]);
      [entry setRepresentedObject: [target name]];
      [[selector menu] addItem: entry];
      if ([[target name] isEqual: selection])
        [selector selectItem: entry];
    }
  [selector setEnabled: [selector numberOfItems] > 1
                       && ![[_project buildSystem] isBusy]];
}

- (void) populateArchitectureSelector: (NSPopUpButton *)selector
{
  [selector removeAllItems];
  [selector
      addItemWithTitle: [NSString stringWithFormat: @"Native (%@)",
                                                  [YCodeBuildSystem
                                                      hostArchitecture]]];
  NSEnumerator *names =
      [[[_project buildSystem] availableArchitectures] objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      [selector addItemWithTitle: name];
      [[selector lastItem] setRepresentedObject: name];
      if ([name isEqual: [[_project buildSystem] architecture]])
        [selector selectItem: [selector lastItem]];
    }
  [selector setEnabled: _project != nil && ![[_project buildSystem] isBusy]];
}

- (void) selectArchitecture: (NSPopUpButton *)sender
{
  if (_project && ![[_project buildSystem] isBusy])
    [[_project buildSystem]
        setArchitecture: [[sender selectedItem] representedObject]];
  [self refreshTargetSelectors];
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
  NSEnumerator *enumerator = [[_toolbar items] objectEnumerator];
  NSToolbarItem *item;
  while ((item = [enumerator nextObject]) != nil)
    {
      if ([[item itemIdentifier] isEqual: @"buildStatus"])
        {
          NSTextField *field = (NSTextField *)[item view];
          [field setTextColor:
                     [YCodeSyntaxHighlighter
                         plainTextColorForBackground: [field backgroundColor]]];
          [field setStringValue: text];
          [[item view] setToolTip: text];
        }
    }
}

- (void) refreshTargetSelectors
{
  [self updateBuildStatus: nil];
  NSEnumerator *enumerator = [[_toolbar items] objectEnumerator];
  NSToolbarItem *item;
  while ((item = [enumerator nextObject]) != nil)
    {
      if ([[item itemIdentifier] isEqual: @"scheme"] &&
          [[item view] isKindOfClass: [NSPopUpButton class]])
        [self populateTargetSelector: (NSPopUpButton *)[item view]];
      if ([[item itemIdentifier] isEqual: @"architecture"] &&
          [[item view] isKindOfClass: [NSPopUpButton class]])
        [self populateArchitectureSelector: (NSPopUpButton *)[item view]];
    }
}

- (void) selectBuildTarget: (NSPopUpButton *)sender
{
  if (!_project || [[_project buildSystem] isBusy])
    {
      [self refreshTargetSelectors];
      return;
    }
  [[_project buildSystem]
      setTargetName: [[sender selectedItem] representedObject]];
  [[_project buildSystem] setScheme: nil];
  [self refreshTargetSelectors];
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
  if (_inspectorTabView == nil)
    {
      _inspectorTabView =
          [[NSTabView alloc] initWithFrame: [_inspectorView bounds]];
      [_inspectorTabView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_inspectorView addSubview: _inspectorTabView];
      RELEASE (_inspectorTabView);
    }

  if ([_inspectorTabView numberOfTabViewItems] == 0)
    {
      YCFileInspectorView *inspector = [[YCFileInspectorView alloc]
          initWithFrame: [_inspectorTabView contentRect]];
      [self registerInspectorView: inspector];
      RELEASE (inspector);
      YCImageInspectorView *imageInspector = [[YCImageInspectorView alloc]
          initWithFrame: [_inspectorTabView contentRect]];
      [self registerInspectorView: imageInspector];
      RELEASE (imageInspector);
      YCSoundInspectorView *soundInspector = [[YCSoundInspectorView alloc]
          initWithFrame: [_inspectorTabView contentRect]];
      [self registerInspectorView: soundInspector];
      RELEASE (soundInspector);
    }
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  [center removeObserver: self
                    name: YCodeCurrentDocumentDidChangeNotification
                  object: nil];
  [center addObserver: self
             selector: @selector (updateInspectors:)
                 name: YCodeCurrentDocumentDidChangeNotification
               object: nil];
  [center removeObserver: self
                    name: @"YCodeFileModificationDidChange"
                  object: nil];
  [center addObserver: self
             selector: @selector (fileModificationChanged:)
                 name: @"YCodeFileModificationDidChange"
               object: nil];
  [self updateInspectors: nil];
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
  {
    NSEnumerator *itemEnumerator =
        [[_inspectorTabView tabViewItems] objectEnumerator];
    NSTabViewItem *item;
    while ((item = [itemEnumerator nextObject]) != nil)
      if ([[item identifier] isEqual: [inspector inspectorIdentifier]])
        return;
  }
  NSTabViewItem *item = [[NSTabViewItem alloc]
      initWithIdentifier: [inspector inspectorIdentifier]];
  [item setLabel: [inspector inspectorTitle]];
  [inspector setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [item setView: inspector];
  [_inspectorTabView addTabViewItem: item];
  RELEASE (item);
  [inspector inspectDocument: [_editorController currentDocument]];
}

- (void) updateInspectors: (NSNotification *)notification
{
  if (notification && [notification object] != _editorController)
    return;
  [self fileModificationChanged: nil];
  [self updateBuildStatus: nil];
  [self updateDebuggerViews];
  NSString *identifier = [[_editorController currentDocument] isImageDocument]
                             ? @"image"
                             : @"file";
  if ([[_editorController currentDocument] isSoundDocument])
    {
      identifier = @"sound";
      // The sound preview's waveform and playback controls live in this pane.
      if (_project && ![self isInspectorVisible])
        [self setInspectorVisible: YES];
    }
  [_inspectorTabView selectTabViewItemWithIdentifier: identifier];
  {
    NSEnumerator *itemEnumerator =
        [[_inspectorTabView tabViewItems] objectEnumerator];
    NSTabViewItem *item;
    while ((item = [itemEnumerator nextObject]) != nil)
      [(YCInspectorView *)[item view]
          inspectDocument: _project ? [_editorController currentDocument]
                                   : nil];
  }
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
          [[NSOutlineView alloc] initWithFrame: [_bottomView bounds]];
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
      [_bottomTabView addTabViewItem: issuesTab];
      RELEASE (issuesTab);

      NSTabViewItem *debuggerTab =
          [[NSTabViewItem alloc] initWithIdentifier: @"debugger"];
      [debuggerTab setLabel: @"Debugger"];
      NSView *debuggerView = AUTORELEASE (
          [[NSView alloc] initWithFrame: [_bottomTabView contentRect]]);
      NSRect bounds = [debuggerView bounds];
      _debuggerControls = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 256, 30)]);
      NSArray *titles =
          [NSArray arrayWithObjects: @"Go", @"Pause", @"Continue", @"Restart",
                                    @"Next", @"Step Into", @"Step Out", nil];
      NSArray *icons =
          [NSArray arrayWithObjects: @"go", @"pause", @"continue", @"restart",
                                    @"next", @"stepInto", @"stepOut", nil];
      CGFloat x = 2;
      NSUInteger index;
      for (index = 0; index < [titles count]; index++)
        {
          NSButton *button = AUTORELEASE (
              [[NSButton alloc] initWithFrame: NSMakeRect (x, 1, 32, 28)]);
          [button setTitle: [titles objectAtIndex: index]];
          [button setImage: YCodeControlIcon ([icons objectAtIndex: index], 20)];
          [button setImagePosition: NSImageOnly];
          [button setToolTip: [@"Debugger: " stringByAppendingString:
                                                [titles objectAtIndex: index]]];
          [button setBezelStyle: NSRoundedBezelStyle];
          [button setTag: index];
          [button setTarget: self];
          [button setAction: @selector (debugAction:)];
          [button setEnabled: NO];
          [_debuggerControls addSubview: button];
          x += 36;
        }
      NSScrollView *controlsScroll = AUTORELEASE ([[NSScrollView alloc]
          initWithFrame: NSMakeRect (0, MAX (0, NSHeight (bounds) - 46),
                                    MAX (0, NSWidth (bounds) - 40), 46)]);
      [controlsScroll
          setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      [controlsScroll setHasHorizontalScroller: YES];
      [controlsScroll setAutohidesScrollers: YES];
      [controlsScroll setDocumentView: _debuggerControls];
      [debuggerView addSubview: controlsScroll];
      _debuggerTextView = AUTORELEASE ([[YCTranscriptTextView alloc]
          initWithFrame: NSMakeRect (0, 0, NSWidth (bounds),
                                    MAX (0, NSHeight (bounds) - 74))]);
      [_debuggerTextView setEditable: NO];
      [_debuggerTextView setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [_debuggerTextView setAutoresizingMask: NSViewWidthSizable];
      [_debuggerTextView setHorizontallyResizable: NO];
      [[_debuggerTextView textContainer] setWidthTracksTextView: YES];
      NSScrollView *debugScroll
          = YCodeScrollViewWithDocumentView (_debuggerTextView);
      [debugScroll setHasHorizontalScroller: NO];
      [debugScroll setFrame: NSMakeRect (0, 28, NSWidth (bounds),
                                        MAX (0, NSHeight (bounds) - 74))];
      _debuggerVariablesView = AUTORELEASE ([[YCodeVariablesView alloc]
          initWithFrame: [debugScroll frame]
             transcript: debugScroll]);
      [debuggerView addSubview: _debuggerVariablesView];
      NSButton *variablesButton = AUTORELEASE ([[NSButton alloc]
          initWithFrame: NSMakeRect (MAX (0, NSWidth (bounds) - 36),
                                    MAX (0, NSHeight (bounds) - 45), 32, 28)]);
      [variablesButton
          setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
      [variablesButton setTitle: @"Variables"];
      [variablesButton
          setImage: YCodeControlIcon ([_debuggerVariablesView variablesVisible]
                                         ? @"variablesHide"
                                         : @"variablesShow",
                                     20)];
      [variablesButton setImagePosition: NSImageOnly];
      [variablesButton setBezelStyle: NSRoundedBezelStyle];
      [variablesButton setToolTip: [_debuggerVariablesView variablesVisible]
                                      ? @"Hide variables"
                                      : @"Show variables"];
      [variablesButton setTarget: _debuggerVariablesView];
      [variablesButton setAction: @selector (toggleVariables:)];
      [debuggerView addSubview: variablesButton];
      _debuggerCommandField = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (4, 2, MAX (0, NSWidth (bounds) - 8), 24)]);
      [_debuggerCommandField setAutoresizingMask: NSViewWidthSizable];
      [[_debuggerCommandField cell] setPlaceholderString: @"GDB command"];
      [_debuggerCommandField
          setToolTip: @"Command for the selected debugger backend"];
      [_debuggerCommandField setTarget: self];
      [_debuggerCommandField setAction: @selector (debugConsoleCommand:)];
      [_debuggerCommandField setEnabled: NO];
      [debuggerView addSubview: _debuggerCommandField];
      [debuggerTab setView: debuggerView];
      [_bottomTabView addTabViewItem: debuggerTab];
      RELEASE (debuggerTab);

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
  YCANSITranscript *decoder = [_ansiDecoders objectForKey: stream];
  if (!decoder)
    {
      decoder = AUTORELEASE ([YCANSITranscript new]);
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
  if ([_project isDocumentEdited]
      && ![_project saveProjectToPath: [_project projectPath]])
    {
      [self appendConsoleOutput:
                @"Build cancelled: unable to save the project.\n"];
      return NO;
    }
  return YES;
}

- (void) updateDebuggerViews
{
  YCodeDebugger *debugger = _project ? [[_project buildSystem] debugger] : nil;
  [_debuggerVariablesView setDebugger: debugger];
  {
    NSEnumerator *documentEnumerator =
        [[_editorController openDocuments] objectEnumerator];
    YCodeEditorDocument *document;
    while ((document = [documentEnumerator nextObject]) != nil)
      {
        YCEditorRulerView *ruler
            = (YCEditorRulerView *)[[document scrollView] verticalRulerView];
        [ruler setDebugger: debugger
                      file: [document filePath]
                    active: [[_project buildSystem] isDebugging] ||
                           [debugger isReady]];
      }
  }
  [_debuggerCommandField
      setEnabled: [debugger isReady] && ![debugger isRunning]];
  {
    NSEnumerator *buttonEnumerator =
        [[_debuggerControls subviews] objectEnumerator];
    NSButton *button;
    while ((button = [buttonEnumerator nextObject]) != nil)
      if ([button action] == @selector (debugAction:))
        [button
            setEnabled: [self validateDebuggerAction: @selector (debugAction:)
                                                tag: [button tag]]];
  }
  [_toolbar validateVisibleItems];
  NSString *activity = [debugger sessionDescription];
  if (![_lastDebuggerActivity isEqual: activity])
    {
      ASSIGN (_lastDebuggerActivity, activity);
      [self updateBuildStatus: nil];
    }
}

- (void) debuggerDidChange: (NSNotification *)notification
{
  if (_project && [notification object] == [[_project buildSystem] debugger])
    [self updateDebuggerViews];
}

- (void) buildSystem: (id)buildSystem didReceiveDebuggerOutput: (NSString *)output
{
  NSTextStorage *storage = [_debuggerTextView textStorage];
  [storage appendAttributedString: [self decodeOutput: output
                                              stream: @"debugger"]];
  [_debuggerTextView scrollRangeToVisible: NSMakeRange ([storage length], 0)];
}

- (BOOL) validateDebuggerAction: (SEL)action tag: (NSInteger)tag
{
  YCodeBuildSystem *build = [_project buildSystem];
  if (action == @selector (debugProject:))
    return _project && ![build isBusy];
  YCodeDebugger *debugger = [build debugger];
  if (action == @selector (toggleBreakpoint:))
    return [debugger
        canSetBreakpointAtFile: [[_editorController currentDocument] filePath]];
  if (![build isDebugging] || ![debugger isReady])
    return NO;
  return [debugger canPerformAction: (YCodeDebuggerAction)tag];
}

- (IBAction) debugProject: (id)sender
{
  if ([self prepareRun] && [self prepareBuild] &&
      [[_project buildSystem] debug])
    {
      [_debuggerTextView setString: @""];
      [_bottomTabView selectTabViewItemWithIdentifier: @"debugger"];
    }
}

- (IBAction) debugAction: (id)sender
{
  if (![[_project buildSystem] isDebugging])
    return;
  NSInteger index = [sender tag];
  if (index >= YCodeDebuggerRun && index <= YCodeDebuggerFrameDown)
    [[[_project buildSystem] debugger]
        performAction: (YCodeDebuggerAction)index];
}

- (IBAction) debugConsoleCommand: (id)sender
{
  if (![[[_project buildSystem] debugger] isReady])
    return;
  [self buildSystem: [_project buildSystem]
      didReceiveDebuggerOutput: [NSString
                                   stringWithFormat: @"(%@) %@\n",
                                                    [[[_project buildSystem]
                                                        debugger] displayName],
                                                    [sender stringValue]]];
  [[[_project buildSystem] debugger] consoleCommand: [sender stringValue]];
  [sender setStringValue: @""];
}

- (IBAction) toggleBreakpoint: (id)sender
{
  YCodeEditorDocument *document = [_editorController currentDocument];
  if (![self validateDebuggerAction: @selector (toggleBreakpoint:) tag: 0])
    return;
  NSString *text = [document content];
  NSUInteger position = [[document textView] selectedRange].location;
  NSUInteger offset = 0, line = 1;
  while (offset < position && offset < [text length])
    {
      NSUInteger end;
      [text getLineStart: NULL
                     end: &end
             contentsEnd: NULL
                forRange: NSMakeRange (offset, 0)];
      if (end > position || end <= offset)
        break;
      offset = end;
      line++;
    }
  [[[_project buildSystem] debugger] toggleBreakpointAtFile: [document filePath]
                                                       line: line];
  [self setBottomPanelVisible: YES];
  [_bottomTabView selectTabViewItemWithIdentifier: @"debugger"];
}

- (void) buildSystem: (id)buildSystem
      stoppedAtFile: (NSString *)file
               line: (NSUInteger)line
{
  if (![_editorController openFile: file])
    return;
  YCodeEditorDocument *document = [_editorController currentDocument];
  NSString *text = [document content];
  NSUInteger offset = 0, current = 1, end = 0;
  while (offset < [text length] && current < line)
    {
      [text getLineStart: NULL
                     end: &end
             contentsEnd: NULL
                forRange: NSMakeRange (offset, 0)];
      if (end <= offset)
        break;
      offset = end;
      current++;
    }
  [text getLineStart: NULL
                 end: NULL
         contentsEnd: &end
            forRange: NSMakeRange (offset, 0)];
  [document setSelectedRange: NSMakeRange (offset, end - offset)];
  [self setBottomPanelVisible: YES];
  [_bottomTabView selectTabViewItemWithIdentifier: @"debugger"];
  [self updateDebuggerViews];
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
  if ([item action] == @selector (selectArchitecture:))
    return _project != nil && ![[_project buildSystem] isBusy];
  if ([item action] == @selector (selectBuildTarget:))
    return [[[_project project] targets] count] > 0
           && ![[_project buildSystem] isBusy];
  if ([item action] == @selector (debugProject:) ||
      [item action] == @selector (debugAction:))
    return [self validateDebuggerAction: [item action] tag: [item tag]];
  if ([item action] == @selector (stopProject:))
    return [[_project buildSystem] isBusy];
  if ([item action] == @selector (runProject:) ||
      [item action] == @selector (buildProject:) ||
      [item action] == @selector (cleanProject:))
    return _project != nil && ![[_project buildSystem] isBusy];
  return YES;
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
  [_issuesOutlineView deselectAll: nil];
  [_buildIssues removeAllObjects];
  [_issueGroups removeAllObjects];
  [_issueGroupsByPath removeAllObjects];
  [self reloadIssueOutline];
  [_diagnosticOutput setString: @""];
  [_diagnosticErrors setString: @""];
  [_buildDirectories removeAllObjects];
  _collectingBuildIssues = YES;
  [[_bottomTabView tabViewItemAtIndex: 1] setLabel: @"Issues"];
  [self appendConsoleOutput: @"Building project...\n"];
}

- (void) buildSystemDidFinishBuild: (id)buildSystem success: (BOOL)success
{
  if (success)
    [_navigatorController refreshApplicationIcons];
  [self refreshTargetSelectors];
  [self finishDiagnostics];
  [self appendConsoleOutput: success ? @"Build succeeded.\n"
                                    : @"Build failed.\n"];
  [self setBottomPanelVisible: YES];
  if ([_buildIssues count] > 0)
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
  if (_collectingTests)
    {
      _collectingTests = NO;
      [_testStatus setStringValue: @"Tests cancelled."];
    }
  [self finishDiagnostics];
  [self appendConsoleOutput: @"Project stopped.\n"];
}

- (void) buildSystem: (id)buildSystem didReceiveOutput: (NSString *)output
{
  [self appendConsoleOutput: output];
  if (_collectingTests)
    [self consumeTestOutput: output buffer: _testOutput];
  if (_collectingBuildIssues)
    [self consumeDiagnostics: output buffer: _diagnosticOutput];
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
  if (_collectingTests)
    [self consumeTestOutput: error buffer: _testErrors];
  if (_collectingBuildIssues)
    [self consumeDiagnostics: error buffer: _diagnosticErrors];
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
  if (_searchResults)
    return;
  _searchResults = [NSMutableArray new];
  _testResults = [NSMutableArray new];
  _testOutput = [NSMutableString new];
  _testErrors = [NSMutableString new];
  NSUInteger index;
  for (index = 1; index <= 2; index++)
    {
      NSView *view = [[_navigatorTabView tabViewItemAtIndex: index] view];
      NSRect bounds = [view bounds];
      NSControl *control;
      if (index == 1)
        {
          _projectSearchField = AUTORELEASE ([[NSSearchField alloc]
              initWithFrame: NSMakeRect (4, NSHeight (bounds) - 30,
                                        MAX (0, NSWidth (bounds) - 8), 24)]);
          [[_projectSearchField cell] setPlaceholderString: @"Search project"];
          [[_projectSearchField cell] setSendsWholeSearchString: YES];
          control = _projectSearchField;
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
      [table setDataSource: (id)self];
      [table setDelegate: (id)self];
      NSScrollView *scrollView = YCodeScrollViewWithDocumentView (table);
      // An empty table shrinks to its rows; the viewport must retain the
      // full area below the search controls rather than the table's frame.
      [scrollView setFrame: resultsFrame];
      [view addSubview: scrollView];
      if (index == 1)
        {
          _searchResultsTable = table;
          _searchStatus = status;
        }
      else
        {
          _testResultsTable = table;
          _testStatus = status;
          [table setTarget: self];
          [table setAction: @selector (openTestResult:)];
          [table setDoubleAction: @selector (openTestResult:)];
        }
    }
}

- (NSArray *) projectSearchPaths
{
  [_navigatorController reloadProjectTree];
  NSMutableArray *pending =
      [NSMutableArray arrayWithArray: [_navigatorController rootItems]];
  NSMutableSet *paths = [NSMutableSet set];
  while ([pending count])
    {
      YCodeProjectNavigatorItem *item =
          [[[pending lastObject] retain] autorelease];
      [pending removeLastObject];
      [pending addObjectsFromArray: [item children]];
      NSString *path =
          [_navigatorController resolvedFilePathForNavigatorItem: item];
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
  if ([query length] && _project)
    {
      NSEnumerator *enumerator = [[self projectSearchPaths] objectEnumerator];
      NSString *path;
      while ((path = [enumerator nextObject]) != nil)
        {
          NSString *text = nil;
          NSEnumerator *documents =
              [[_editorController openDocuments] objectEnumerator];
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
          NSString *prefix =
              [[_project projectDirectoryPath] stringByAppendingString: @"/"];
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
  if (![_editorController openFile: [result objectForKey: @"path"]])
    return;
  YCodeEditorDocument *document = [_editorController currentDocument];
  NSRange range = [[result objectForKey: @"range"] rangeValue];
  if (NSMaxRange (range) <= [[document content] length])
    [document setSelectedRange: range];
  [[self window] makeFirstResponder: [document textView]];
}

- (void) openTestResult: (id)sender
{
  NSInteger row = [_testResultsTable selectedRow];
  if (!_project || row < 0 || row >= (NSInteger)[_testResults count])
    return;
  NSString *name = [[_testResults objectAtIndex: row] objectForKey: @"name"];
  NSString *className = nil, *methodName = nil;
  NSRegularExpression *identifier = [NSRegularExpression
      regularExpressionWithPattern: @"\\[([^ ]+) +([^] ]+)\\]"
                           options: 0
                             error: NULL];
  NSTextCheckingResult *identity =
      [identifier firstMatchInString: name
                             options: 0
                               range: NSMakeRange (0, [name length])];
  if (identity)
    {
      className = [name substringWithRange: [identity rangeAtIndex: 1]];
      methodName = [name substringWithRange: [identity rangeAtIndex: 2]];
    }
  else
    {
      NSArray *parts = [name componentsSeparatedByString: @"."];
      if ([parts count] >= 2)
        {
          className = [parts objectAtIndex: [parts count] - 2];
          methodName = [parts lastObject];
          if ([methodName hasSuffix: @"()"])
            methodName = [methodName substringToIndex: [methodName length] - 2];
        }
    }
  if (![className length] || ![methodName length])
    return;
  NSString *escapedClass =
      [NSRegularExpression escapedPatternForString: className];
  NSString *escapedMethod =
      [NSRegularExpression escapedPatternForString: methodName];
  NSRegularExpression *ignored = [NSRegularExpression
      regularExpressionWithPattern:
          @"//[^\\r\\n]*|/\\*[\\s\\S]*?\\*/|\"(?:\\\\[\\s\\S]|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'"
                           options: 0
                             error: NULL];
  NSMutableArray *locations = [NSMutableArray array];
  NSEnumerator *paths = [[self projectSearchPaths] objectEnumerator];
  NSString *path;
  while ((path = [paths nextObject]) != nil)
    {
      NSString *extension = [[path pathExtension] lowercaseString];
      BOOL swift = [extension isEqual: @"swift"];
      if (!swift && ![extension isEqual: @"m"] && ![extension isEqual: @"mm"])
        continue;
      NSString *text = nil;
      NSEnumerator *documents =
          [[_editorController openDocuments] objectEnumerator];
      YCodeEditorDocument *document;
      while ((document = [documents nextObject]) != nil)
        if ([[document filePath] isEqual: path])
          text = [document content];
      NSStringEncoding encoding;
      if (!text)
        text = [NSString stringWithContentsOfFile: path
                                     usedEncoding: &encoding
                                            error: NULL];
      if (!text)
        continue;
      // Mask comments and strings without changing source offsets.
      NSMutableString *source = [[text mutableCopy] autorelease];
      NSEnumerator *comments = [[ignored
          matchesInString: text
                  options: 0
                    range: NSMakeRange (0, [text length])] objectEnumerator];
      NSTextCheckingResult *match;
      while ((match = [comments nextObject]) != nil)
        {
          NSRange range = [match range];
          NSMutableString *spaces = [NSMutableString string];
          NSUInteger i;
          for (i = range.location; i < NSMaxRange (range); i++)
            {
              unichar c = [text characterAtIndex: i];
              [spaces
                  appendFormat: @"%C",
                               (unichar)((c == '\n' || c == '\r') ? c : ' ')];
            }
          [source replaceCharactersInRange: range withString: spaces];
        }
      NSString *classPattern
          = swift ? [NSString stringWithFormat:
                                  @"\\b(?:class|extension)\\s+%@\\b[^{}]*\\{",
                                  escapedClass]
                  : [NSString stringWithFormat: @"@implementation\\s+%@\\b",
                                               escapedClass];
      NSString *methodPattern
          = swift ? [NSString stringWithFormat: @"\\bfunc\\s+(%@)\\s*\\(",
                                               escapedMethod]
                  : [NSString stringWithFormat:
                                  @"-\\s*\\(\\s*void\\s*\\)\\s*(%@)\\s*\\{",
                                  escapedMethod];
      NSRegularExpression *classes =
          [NSRegularExpression regularExpressionWithPattern: classPattern
                                                    options: 0
                                                      error: NULL];
      NSRegularExpression *methods =
          [NSRegularExpression regularExpressionWithPattern: methodPattern
                                                    options: 0
                                                      error: NULL];
      NSEnumerator *implementations = [[classes
          matchesInString: source
                  options: 0
                    range: NSMakeRange (0, [source length])] objectEnumerator];
      while ((match = [implementations nextObject]) != nil)
        {
          NSUInteger start = NSMaxRange ([match range]), end = [source length];
          if (swift)
            {
              NSUInteger i, depth = 1;
              for (i = start; i < [source length]; i++)
                {
                  unichar c = [source characterAtIndex: i];
                  if (c == '{')
                    depth++;
                  else if (c == '}' && --depth == 0)
                    {
                      end = i;
                      break;
                    }
                }
            }
          else
            {
              NSRange close =
                  [source rangeOfString: @"@end"
                                options: 0
                                  range: NSMakeRange (start, end - start)];
              if (close.location == NSNotFound)
                continue;
              end = close.location;
            }
          NSTextCheckingResult *method =
              [methods firstMatchInString: source
                                  options: 0
                                    range: NSMakeRange (start, end - start)];
          if (method)
            [locations
                addObject: [NSDictionary
                              dictionaryWithObjectsAndKeys:
                                  path, @"path",
                                  [NSValue
                                      valueWithRange: [method rangeAtIndex: 1]],
                                  @"range", nil]];
        }
    }
  if ([locations count] != 1)
    {
      [_testStatus setStringValue: [locations count]
                                      ? @"Multiple test definitions found."
                                      : @"Test source could not be found."];
      return;
    }
  NSDictionary *location = [locations objectAtIndex: 0];
  if ([_editorController openFile: [location objectForKey: @"path"]])
    {
      YCodeEditorDocument *document = [_editorController currentDocument];
      NSRange range = [[location objectForKey: @"range"] rangeValue];
      [document setSelectedRange: range];
      NSTextView *textView = [document textView];
      [[self window] makeFirstResponder: textView];
      NSLayoutManager *layout = [textView layoutManager];
      NSRange glyphs = [layout glyphRangeForCharacterRange: range
                                      actualCharacterRange: NULL];
      NSRect methodRect =
          [layout boundingRectForGlyphRange: glyphs
                            inTextContainer: [textView textContainer]];
      methodRect.origin.y += [textView textContainerOrigin].y;
      NSRect visible = [textView visibleRect];
      CGFloat y = NSMidY (methodRect) - NSHeight (visible) / 2;
      y = MAX (NSMinY ([textView bounds]),
               MIN (y, NSMaxY ([textView bounds]) - NSHeight (visible)));
      [textView scrollPoint: NSMakePoint (NSMinX (visible), y)];
    }
}

- (IBAction) testProject: (id)sender
{
  if (!_project)
    {
      [_testStatus setStringValue: @"Open a project to run tests."];
      return;
    }
  if ([[_project buildSystem] isBusy])
    {
      [_testStatus setStringValue: @"Project is busy. Stop it first."];
      return;
    }
  if ([self prepareBuild])
    [[_project buildSystem] test];
  else
    [_testStatus setStringValue: @"Tests cancelled. See console."];
}

- (void) buildSystemDidStartTests: (id)buildSystem
{
  [self refreshTargetSelectors];
  [_testResults removeAllObjects];
  [_testOutput setString: @""];
  [_testErrors setString: @""];
  [_testResultsTable reloadData];
  _collectingTests = YES;
  [_testStatus setStringValue: @"Running tests…"];
  [_navigatorTabView selectTabViewItemWithIdentifier: @"test"];
  [self setBottomPanelVisible: YES];
}

- (void) consumeTestOutput: (NSString *)output buffer: (NSMutableString *)buffer
{
  [buffer appendString: output];
  NSRange newline;
  while ((newline = [buffer rangeOfString: @"\n"]).location != NSNotFound)
    {
      NSString *line = [buffer substringToIndex: newline.location];
      [buffer deleteCharactersInRange: NSMakeRange (0, NSMaxRange (newline))];
      NSString *name = nil;
      NSString *status = nil;
      NSRange start = [line rangeOfString: @"Test Case '"];
      if (start.location != NSNotFound)
        {
          NSString *tail = [line substringFromIndex: NSMaxRange (start)];
          NSRange quote = [tail rangeOfString: @"'"];
          if (quote.location == NSNotFound)
            continue;
          name = [tail substringToIndex: quote.location];
          NSString *state = [tail substringFromIndex: NSMaxRange (quote)];
          if ([state rangeOfString: @"passed"].location != NSNotFound)
            status = @"Passed";
          else if ([state rangeOfString: @"failed"].location != NSNotFound)
            status = @"Failed";
          else if ([state rangeOfString: @"skipped"].location != NSNotFound)
            status = @"Skipped";
          else if ([state rangeOfString: @"started"].location != NSNotFound)
            status = @"Running";
        }
      else
        {
          start = [line rangeOfString: @"XCTest:"];
          if (start.location == NSNotFound)
            continue;
          NSString *tail = [[line substringFromIndex: NSMaxRange (start)]
              stringByTrimmingCharactersInSet:
                  [NSCharacterSet whitespaceAndNewlineCharacterSet]];
          if ([tail hasSuffix: @" PASSED"])
            status = @"Passed";
          else if ([tail hasSuffix: @" FAILED"])
            status = @"Failed";
          if (status)
            name = [tail substringToIndex: [tail length] - 7];
        }
      if (!status)
        continue;
      NSDictionary *result = [NSDictionary
          dictionaryWithObjectsAndKeys: name, @"name", status, @"status",
                                       [NSString stringWithFormat: @"%@: %@",
                                                                  status,
                                                                  name],
                                       @"display", nil];
      NSUInteger index;
      for (index = 0; index < [_testResults count]; index++)
        if ([[[_testResults objectAtIndex: index] objectForKey: @"name"]
                isEqual: name])
          break;
      if (index == [_testResults count])
        [_testResults addObject: result];
      else
        [_testResults replaceObjectAtIndex: index withObject: result];
    }
  [_testResultsTable reloadData];
}

- (void) buildSystemDidFinishTests: (id)buildSystem success: (BOOL)success
{
  [self refreshTargetSelectors];
  [self consumeTestOutput: @"\n" buffer: _testOutput];
  [self consumeTestOutput: @"\n" buffer: _testErrors];
  _collectingTests = NO;
  NSUInteger passed = 0, failed = 0, skipped = 0;
  NSEnumerator *enumerator = [_testResults objectEnumerator];
  NSDictionary *result;
  while ((result = [enumerator nextObject]) != nil)
    {
      NSString *status = [result objectForKey: @"status"];
      if ([status isEqual: @"Passed"])
        passed++;
      else if ([status isEqual: @"Failed"])
        failed++;
      else if ([status isEqual: @"Skipped"])
        skipped++;
    }
  NSString *summary
      = success ? [NSString
                      stringWithFormat: @"%lu passed, %lu failed, %lu skipped",
                                       (unsigned long)passed,
                                       (unsigned long)failed,
                                       (unsigned long)skipped]
                : @"Tests failed. See console.";
  if (success && ![_testResults count])
    summary = @"No XCTest results. See console.";
  if (!success && ![_testResults count])
    {
      NSString *details = [[buildSystem buildErrors]
          stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if (![details length])
        details = @"Build or test runner failed. See console for details.";
      [_testResults
          addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                                      @"Test run", @"name", @"Failed",
                                      @"status",
                                      [@"Unable to run tests: "
                                          stringByAppendingString: details],
                                      @"display", nil]];
      [_testResultsTable reloadData];
    }
  [_testStatus setStringValue: summary];
  [_testStatus setToolTip: summary];
}

#pragma mark - Build Issues

- (void) sizeIssuesColumn: (NSNotification *)notification
{
  CGFloat width = [[_issuesOutlineView enclosingScrollView] contentSize].width;
  if (width <= 0)
    return;
  NSTableColumn *column = [[_issuesOutlineView tableColumns] objectAtIndex: 0];
  if (fabs ([column width] - MAX (80, width - 3)) > 0.5)
    [column setWidth: MAX (80, width - 3)];
}

- (void) tabView: (NSTabView *)tabView didSelectTabViewItem: (NSTabViewItem *)item
{
  if (tabView == _bottomTabView)
    [self sizeIssuesColumn: nil];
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

- (void) consumeDiagnostics: (NSString *)output buffer: (NSMutableString *)buffer
{
  NSUInteger previousCount = [_buildIssues count];
  [buffer appendString: output];
  NSRange newline;
  while ((newline = [buffer rangeOfString: @"\n"]).location != NSNotFound)
    {
      NSString *line = [buffer substringToIndex: newline.location];
      NSAttributedString *styled =
          [self decodeOutput: line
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
  [[_bottomTabView tabViewItemAtIndex: 1]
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
                                   ?: [_project projectDirectoryPath];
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
      NSString *base =
          [_buildDirectories lastObject] ?: [_project projectDirectoryPath];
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
      [[_project projectDirectoryPath] stringByAppendingString: @"/"];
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

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tableView
{
  if (tableView == _searchResultsTable)
    return [_searchResults count];
  if (tableView == _testResultsTable)
    return [_testResults count];
  return 0;
}

- (id) tableView: (NSTableView *)tableView
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row
{
  if (tableView == _searchResultsTable || tableView == _testResultsTable)
    {
      NSArray *results
          = tableView == _searchResultsTable ? _searchResults : _testResults;
      if (row < 0 || row >= (NSInteger)[results count])
        return nil;
      return [[results objectAtIndex: row] objectForKey: @"display"];
    }
  return nil;
}

- (void) tableView: (NSTableView *)tableView
    willDisplayCell: (id)cell
     forTableColumn: (NSTableColumn *)column
                row: (NSInteger)row
{
  if (tableView != _testResultsTable)
    return;
  NSString *status = nil;
  if (row >= 0 && row < (NSInteger)[_testResults count])
    status = [[_testResults objectAtIndex: row] objectForKey: @"status"];
  NSColor *color = [NSColor controlTextColor];
  if ([status isEqualToString: @"Failed"])
    color = [NSColor redColor];
  else if ([status isEqualToString: @"Passed"])
    color = [NSColor greenColor];
  [cell setTextColor: color];
}

- (NSString *) tableView: (NSTableView *)tableView
         toolTipForCell: (NSCell *)cell
                   rect: (NSRectPointer)rect
            tableColumn: (NSTableColumn *)column
                    row: (NSInteger)row
          mouseLocation: (NSPoint)point
{
  if (tableView == _searchResultsTable || tableView == _testResultsTable)
    {
      NSArray *results
          = tableView == _searchResultsTable ? _searchResults : _testResults;
      if (row < 0 || row >= (NSInteger)[results count])
        return nil;
      return [[results objectAtIndex: row] objectForKey: @"display"];
    }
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

- (void) tableViewSelectionDidChange: (NSNotification *)notification
{
  if ([notification object] == _searchResultsTable)
    [self openSearchResult: nil];
  if ([notification object] == _testResultsTable)
    [self openTestResult: nil];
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
  if (![_editorController openFile: path])
    {
      [self
          appendConsoleOutput:
              [NSString stringWithFormat: @"Unable to open issue source: %@\n",
                                         path]];
      return;
    }
  YCodeEditorDocument *document = [_editorController currentDocument];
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
  [[self window] makeFirstResponder: [document textView]];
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

#pragma mark - NSToolbarDelegate

- (NSArray *) toolbarAllowedItemIdentifiers: (NSToolbar *)toolbar
{
  return
      [NSArray arrayWithObjects: @"clean", @"build", @"run", @"debug", @"stop",
                                @"pause", @"continue", @"next", @"stepInto",
                                @"stepOut", @"restart", @"go", @"up", @"down",
                                YCodeToolbarSeparatorItemIdentifier, @"scheme",
                                @"architecture", @"buildStatus", @"navigator",
                                @"bottom", @"inspector",
                                NSToolbarFlexibleSpaceItemIdentifier, nil];
}

- (NSArray *) toolbarDefaultItemIdentifiers: (NSToolbar *)toolbar
{
  return [NSArray arrayWithObjects: @"clean", @"build", @"run", @"debug",
                                   @"stop", @"pause", @"continue", @"next",
                                   @"stepInto", @"stepOut",
                                   YCodeToolbarSeparatorItemIdentifier,
                                   @"scheme", @"architecture", @"buildStatus",
                                   YCodeToolbarSeparatorItemIdentifier,
                                   NSToolbarFlexibleSpaceItemIdentifier,
                                   @"navigator", @"bottom", @"inspector", nil];
}

- (NSToolbarItem *) toolbar: (NSToolbar *)toolbar
        itemForItemIdentifier: (NSString *)itemIdentifier
    willBeInsertedIntoToolbar: (BOOL)flag
{
  Class itemClass = ([itemIdentifier isEqual: @"scheme"] ||
                     [itemIdentifier isEqual: @"architecture"])
                        ? [YCodeTargetToolbarItem class]
                        : [NSToolbarItem class];
  NSToolbarItem *item =
      [[itemClass alloc] initWithItemIdentifier: itemIdentifier];

  NSArray *debugIdentifiers = [NSArray
      arrayWithObjects: @"go", @"pause", @"continue", @"restart", @"next",
                       @"stepInto", @"stepOut", @"up", @"down", nil];
  NSUInteger debugIndex = [debugIdentifiers indexOfObject: itemIdentifier];
  if ([itemIdentifier isEqualToString: @"buildStatus"])
    {
      NSTextField *field = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (0, 0, 400, 26)]);
      [field setEditable: NO];
      [field setSelectable: NO];
      [field setFont: [NSFont systemFontOfSize: 12]];
      [field
          setTextColor: [YCodeSyntaxHighlighter
                           plainTextColorForBackground: [field
                                                           backgroundColor]]];
      [field setStringValue: [self buildStatusText]];
      [field setToolTip: [self buildStatusText]];
      [item setLabel: @"Status"];
      [item setPaletteLabel: @"Project Status"];
      [item setView: field];
      [item setMinSize: NSMakeSize (320, 26)];
      [item setMaxSize: NSMakeSize (540, 26)];
      [item setVisibilityPriority: NSToolbarItemVisibilityPriorityHigh];
    }
  else if ([itemIdentifier isEqualToString: @"architecture"])
    {
      NSPopUpButton *selector = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (0, 0, 155, 26)
              pullsDown: NO]);
      [selector setTarget: self];
      [selector setAction: @selector (selectArchitecture:)];
      [selector
          setToolTip:
              @"Build architecture; cross-builds require a configured toolchain"];
      [self populateArchitectureSelector: selector];
      [item setTarget: self];
      [item setAction: @selector (selectArchitecture:)];
      [item setLabel: @"Architecture"];
      [item setPaletteLabel: @"Architecture"];
      [item setView: selector];
      [item setMinSize: NSMakeSize (130, 26)];
      [item setMaxSize: NSMakeSize (190, 26)];
    }
  else if ([itemIdentifier isEqualToString: @"scheme"])
    {
      NSPopUpButton *selector = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (0, 0, 190, 26)
              pullsDown: NO]);
      [selector setTarget: self];
      [selector setAction: @selector (selectBuildTarget:)];
      [selector setToolTip: @"Target for Build, Run, Debug, and Tests"];
      [self populateTargetSelector: selector];
      [item setTarget: self];
      [item setAction: @selector (selectBuildTarget:)];
      [item setLabel: @"Target"];
      [item setPaletteLabel: @"Target"];
      [item setView: selector];
      [item setMinSize: NSMakeSize (140, 26)];
      [item setMaxSize: NSMakeSize (260, 26)];
    }
  else if (debugIndex != NSNotFound)
    {
      NSArray *labels = [NSArray
          arrayWithObjects: @"Go", @"Pause", @"Continue", @"Restart", @"Next",
                           @"Step Into", @"Step Out", @"Up", @"Down", nil];
      [item setLabel: [labels objectAtIndex: debugIndex]];
      [item setPaletteLabel: [labels objectAtIndex: debugIndex]];
      [item setToolTip: [@"Debugger: " stringByAppendingString:
                                          [labels objectAtIndex: debugIndex]]];
      [item setTarget: self];
      [item setAction: @selector (debugAction:)];
      [item setTag: debugIndex];
      [item setImage: YCodeControlIcon (itemIdentifier, 24)];
    }
  else if ([itemIdentifier isEqualToString: @"debug"])
    {
      [item setLabel: @"Debug"];
      [item setPaletteLabel: @"Debug"];
      [item setToolTip: @"Build and open the debugger"];
      [item setTarget: self];
      [item setAction: @selector (debugProject:)];
      [item setImage: YCodeControlIcon (@"debug", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"clean"])
    {
      [item setLabel: @"Clean"];
      [item setPaletteLabel: @"Clean"];
      [item setToolTip: @"Clean the current project's build products"];
      [item setTarget: self];
      [item setAction: @selector (cleanProject:)];
      [item setImage: YCodeControlIcon (@"clean", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"build"])
    {
      [item setLabel: @"Build"];
      [item setPaletteLabel: @"Build"];
      [item setToolTip: @"Build the current project without running it"];
      [item setTarget: self];
      [item setAction: @selector (buildProject:)];
      [item setImage: YCodeControlIcon (@"build", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"run"])
    {
      [item setLabel: @"Run"];
      [item setPaletteLabel: @"Run"];
      [item setToolTip: @"Build and run the current project"];
      [item setTarget: self];
      [item setAction: @selector (runProject:)];
      [item setImage: YCodeControlIcon (@"run", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"stop"])
    {
      [item setLabel: @"Stop"];
      [item setPaletteLabel: @"Stop"];
      [item setToolTip: @"Stop the running project"];
      [item setTarget: self];
      [item setAction: @selector (stopProject:)];
      [item setImage: YCodeControlIcon (@"stop", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"navigator"])
    {
      [item setLabel: @"Navigator"];
      [item setPaletteLabel: @"Navigator"];
      [item setToolTip: @"Toggle navigator visibility"];
      [item setTarget: self];
      [item setAction: @selector (toggleNavigator:)];
      [item setImage: YCodeControlIcon (@"navigator", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"bottom"])
    {
      [item setLabel: @"Bottom Pane"];
      [item setPaletteLabel: @"Bottom Pane"];
      [item setToolTip: @"Show or hide the console, issues, and debugger pane"];
      [item setTarget: self];
      [item setAction: @selector (toggleBottomPanel:)];
      [item setImage: YCodeControlIcon (@"bottom", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"inspector"])
    {
      [item setLabel: @"Inspector"];
      [item setPaletteLabel: @"Inspector"];
      [item setToolTip: @"Toggle inspector visibility"];
      [item setTarget: self];
      [item setAction: @selector (toggleInspector:)];
      [item setImage: YCodeControlIcon (@"inspector", 24)];
    }

  return AUTORELEASE (item);
}

@end
