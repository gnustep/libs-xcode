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
#import "YCodeLanguage.h"
#import "YCodeEditorController.h"
#import "YCodeProjectReplace.h"
#import "YCodeWindowController.h"
#import "YCodeCompilerSettings.h"
#import "YCodeBuildSystem.h"
#import "YCodeEditorDocument.h"
#import "YCodeProject.h"
#import "YCodeSyntaxHighlighter.h"
#import "YCodeFileWatcher.h"
#import "YCodeEditorFileMonitor.h"
#import "YCodeEditorSession.h"
#import "YCodeCodeIntelligenceController.h"
#import "YCodeFindController.h"

@interface YCodeEditorTabItem : NSTabViewItem
{
  NSButton *_closeButton;
  BOOL _labelDrawn;
}

- (NSButton *) closeButton;
- (void) closeTab: (id)sender;
- (void) prepareToDrawLabel;
- (void) updateCloseButtonVisibility;
@end

@implementation YCodeEditorTabItem
- (id) initWithIdentifier: (id)identifier
{
  self = [super initWithIdentifier: identifier];
  if (self)
    {
      _closeButton = [[NSButton alloc] initWithFrame: NSZeroRect];
      [_closeButton setTitle: @"×"];
      [_closeButton setFont: [NSFont systemFontOfSize: 14]];
      [_closeButton setBordered: NO];
      [_closeButton setButtonType: NSMomentaryChangeButton];
      [_closeButton setToolTip: @"Close file"];
      [_closeButton setTarget: self];
      [_closeButton setAction: @selector (closeTab:)];
    }
  return self;
}

- (void) dealloc
{
  [_closeButton removeFromSuperview];
  RELEASE (_closeButton);
  [super dealloc];
}

- (NSButton *) closeButton
{
  return _closeButton;
}

- (void) prepareToDrawLabel
{
  _labelDrawn = NO;
}

- (void) updateCloseButtonVisibility
{
  [_closeButton setHidden: !_labelDrawn];
}

- (NSSize) sizeOfLabel: (BOOL)truncate
{
  NSSize size = [super sizeOfLabel: truncate];
  size.width += 22;
  size.height = MAX (size.height, 16);
  return size;
}

- (void) drawLabel: (BOOL)truncate inRect: (NSRect)rect
{
  NSRect labelRect = rect;
  labelRect.size.width = MAX (0, rect.size.width - 22);
  [super drawLabel: truncate inRect: labelRect];
  if (rect.size.width >= 22)
    {
      if ([_closeButton superview] != [self tabView])
        [[self tabView] addSubview: _closeButton];
      [_closeButton
          setFrame: NSMakeRect (NSMaxX (rect) - 18, NSMidY (rect) - 8, 16, 16)];
      _labelDrawn = YES;
    }
}

- (void) closeTab: (id)sender
{
  // Closing may release this item and its button during the action.
  AUTORELEASE (RETAIN (self));
  id controller = [[self tabView] delegate];
  if ([controller respondsToSelector: @selector (closeFile:)])
    [controller closeFile: [self identifier]];
}

@end

@implementation YCodeEditorTabView
- (void) dealloc
{
  RELEASE (_previousTabsButton);
  RELEASE (_nextTabsButton);
  RELEASE (_visibleTabRects);
  [super dealloc];
}

- (NSRect) contentRect
{
  NSRect rect = NSInsetRect ([self bounds], 3, 3);
  rect.size.width = MAX (0, rect.size.width);
  rect.size.height = MAX (0, rect.size.height - 28);
  if ([self isFlipped])
    rect.origin.y += 28;
  return rect;
}

- (CGFloat) widthForTab: (NSTabViewItem *)item
{
  return MIN (240, MAX (60, [item sizeOfLabel: NO].width + 20));
}

// Use the same tab rectangles for drawing and hit testing, independently of
// theme layouts which may silently omit overflowing tabs.
- (void) layoutEditorTabs
{
  NSArray *items = [self tabViewItems];
  NSUInteger count = [items count];
  NSUInteger i;
  CGFloat total = 0;
  NSRect bounds = [self bounds];
  CGFloat width = MAX (0, NSWidth (bounds) - 6);
  CGFloat y = [self isFlipped] ? NSMinY (bounds) + 2 : NSMaxY (bounds) - 28;
  CGFloat x = NSMinX (bounds) + 3;
  CGFloat rightEdge;
  BOOL overflow;

  if (!_previousTabsButton)
    {
      _previousTabsButton = [[NSButton alloc] initWithFrame: NSZeroRect];
      [_previousTabsButton setTitle: @"◀"];
      [_previousTabsButton setToolTip: @"Show previous file tabs"];
      [_previousTabsButton setTarget: self];
      [_previousTabsButton setAction: @selector (scrollTabsLeft:)];
      [self addSubview: _previousTabsButton];
      _nextTabsButton = [[NSButton alloc] initWithFrame: NSZeroRect];
      [_nextTabsButton setTitle: @"▶"];
      [_nextTabsButton setToolTip: @"Show next file tabs"];
      [_nextTabsButton setTarget: self];
      [_nextTabsButton setAction: @selector (scrollTabsRight:)];
      [self addSubview: _nextTabsButton];
      _visibleTabRects = [[NSMutableArray alloc] init];
    }
  for (i = 0; i < count; i++)
    total += [self widthForTab: [items objectAtIndex: i]];
  overflow = count > 1 && total > width;
  [_previousTabsButton setHidden: !overflow];
  [_nextTabsButton setHidden: !overflow];
  if (overflow)
    {
      CGFloat arrowWidth = MIN (24, width / 3);
      [_previousTabsButton setFrame: NSMakeRect (x, y, arrowWidth, 26)];
      [_nextTabsButton
          setFrame: NSMakeRect (x + width - arrowWidth, y, arrowWidth, 26)];
      x += arrowWidth;
      width -= 2 * arrowWidth;
    }
  else
    _firstVisibleTab = 0;
  rightEdge = x + width;
  if (count == 0)
    _firstVisibleTab = 0;
  else if (_firstVisibleTab >= count)
    _firstVisibleTab = count - 1;

  if (_revealSelectedTab && count)
    {
      NSInteger selected =
          [self indexOfTabViewItem: [self selectedTabViewItem]];
      if (selected != NSNotFound)
        {
          CGFloat required = 0;
          if ((NSUInteger)selected < _firstVisibleTab)
            _firstVisibleTab = selected;
          for (i = _firstVisibleTab; i <= (NSUInteger)selected; i++)
            required
                += MIN (width, [self widthForTab: [items objectAtIndex: i]]);
          while (required > width && _firstVisibleTab < (NSUInteger)selected)
            {
              required -= MIN (
                  width,
                  [self widthForTab: [items objectAtIndex: _firstVisibleTab]]);
              _firstVisibleTab++;
            }
        }
    }
  _revealSelectedTab = NO;
  [_visibleTabRects removeAllObjects];
  _visibleTabEnd = _firstVisibleTab;
  for (i = 0; i < count; i++)
    {
      NSRect rect = NSZeroRect;
      if (i >= _firstVisibleTab && i == _visibleTabEnd)
        {
          CGFloat tabWidth
              = MIN (width, [self widthForTab: [items objectAtIndex: i]]);
          if (tabWidth > 0 && x + tabWidth <= rightEdge)
            {
              rect = NSMakeRect (x, y, tabWidth, 26);
              x += tabWidth;
              _visibleTabEnd = i + 1;
            }
        }
      [_visibleTabRects addObject: [NSValue valueWithRect: rect]];
    }
  [_previousTabsButton setEnabled: _firstVisibleTab > 0];
  [_nextTabsButton setEnabled: _visibleTabEnd < count];
}

- (void) scrollTabsLeft: (id)sender
{
  if (_firstVisibleTab > 0)
    _firstVisibleTab--;
  [self setNeedsDisplay: YES];
}

- (void) scrollTabsRight: (id)sender
{
  if (_visibleTabEnd < [[self tabViewItems] count])
    _firstVisibleTab++;
  [self setNeedsDisplay: YES];
}

- (void) selectTabViewItem: (NSTabViewItem *)item
{
  [super selectTabViewItem: item];
  _revealSelectedTab = YES;
  [self setNeedsDisplay: YES];
}

- (void) resizeSubviewsWithOldSize: (NSSize)size
{
  [super resizeSubviewsWithOldSize: size];
  _revealSelectedTab = YES;
  [self setNeedsDisplay: YES];
}

- (NSTabViewItem *) tabViewItemAtPoint: (NSPoint)point
{
  NSUInteger i;
  [self layoutEditorTabs];
  for (i = 0; i < [_visibleTabRects count]; i++)
    if (NSPointInRect (point, [[_visibleTabRects objectAtIndex: i] rectValue]))
      return [self tabViewItemAtIndex: i];
  return nil;
}

- (void) drawRect: (NSRect)rect
{
  NSUInteger i;
  [self layoutEditorTabs];
  [[NSColor windowBackgroundColor] set];
  NSRectFill ([self bounds]);
  for (i = 0; i < [[self tabViewItems] count]; i++)
    {
      NSTabViewItem *item = [self tabViewItemAtIndex: i];
      NSRect tabRect = [[_visibleTabRects objectAtIndex: i] rectValue];
      BOOL selected = item == [self selectedTabViewItem];
      BOOL closable = [item isKindOfClass: [YCodeEditorTabItem class]];
      if (closable)
        [(YCodeEditorTabItem *)item prepareToDrawLabel];
      if (!NSIsEmptyRect (tabRect))
        {
          NSRect labelRect = NSInsetRect (tabRect, 10, 4);
          [selected ? [NSColor controlBackgroundColor] : [NSColor controlColor]
              set];
          NSRectFill (tabRect);
          [[NSColor gridColor] set];
          NSFrameRect (tabRect);
          if (selected)
            {
              // Theme background colors may be identical. Keep an explicit
              // selection marker above the label and close button.
              NSRect indicatorRect = tabRect;
              indicatorRect.size.height = 3;
              if (![self isFlipped])
                indicatorRect.origin.y = NSMaxY (tabRect) - 3;
              [[NSColor keyboardFocusIndicatorColor] set];
              NSRectFill (indicatorRect);
            }
          if (NSWidth (labelRect) > 0)
            {
              [NSGraphicsContext saveGraphicsState];
              NSRectClip (labelRect);
              [item drawLabel: YES inRect: labelRect];
              [NSGraphicsContext restoreGraphicsState];
            }
        }
      if (closable)
        [(YCodeEditorTabItem *)item updateCloseButtonVisibility];
    }
}

- (void) removeTabViewItem: (NSTabViewItem *)item
{
  if ([item isKindOfClass: [YCodeEditorTabItem class]])
    [[(YCodeEditorTabItem *)item closeButton] removeFromSuperview];
  [super removeTabViewItem: item];
  _revealSelectedTab = YES;
  [self setNeedsDisplay: YES];
}

@end

NSString *const YCodeCurrentDocumentDidChangeNotification
    = @"YCodeCurrentDocumentDidChangeNotification";

@implementation YCodeEditorController

- (id) init
{
  self = [super init];
  if (self)
    {
      _findController = [[YCodeFindController alloc] initWithOwner: self];
      _intelligence =
          [[YCodeCodeIntelligenceController alloc] initWithOwner: self];
      _session = [[YCodeEditorSession alloc] initWithOwner: self];
      _monitor = [[YCodeEditorFileMonitor alloc] initWithOwner: self];
      [[NSNotificationCenter defaultCenter]
          addObserver: _session
             selector: @selector (saveCursorPositions:)
                 name: NSApplicationWillTerminateNotification
               object: nil];
      _openDocuments = [[NSMutableArray alloc] init];
      _documentTabs = [[NSMutableDictionary alloc] init];
      _editorFont = [[YCodePreferences fontForPane: @"Editor"] retain];
      _backgroundColor =
          [[YCodeSyntaxHighlighter preferredColorForKey: @"background"] retain];
      _textColor = [[YCodeSyntaxHighlighter
          plainTextColorForBackground: _backgroundColor] retain];
      _showLineNumbers = ![[NSUserDefaults standardUserDefaults]
          boolForKey: @"YCodeHideEditorRulers"];
      _syntaxHighlighting = YES;
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (editorPreferencesChanged:)
                 name: @"YCodeEditorColorsDidChange"
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (editorPreferencesChanged:)
                 name: @"YCodeEditorRulersDidChange"
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (editorFontsChanged:)
                 name: @"YCodeFontsDidChange"
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (fileModificationChanged:)
                 name: @"YCodeFileModificationDidChange"
               object: self];
    }
  return self;
}

- (void) dealloc
{
  if ([_tabView delegate] == self)
    [_tabView setDelegate: nil];
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [[NSNotificationCenter defaultCenter] removeObserver: _session];
  [_session saveCursorPositions: nil];
  [self stopWatchingFiles];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  /* Pending notifications and timers can outlive the project window. */
  [_openDocuments makeObjectsPerformSelector: @selector (setEditorController:)
                                  withObject: nil];
  RELEASE (_project);
  RELEASE (_tabView);
  RELEASE (_openDocuments);
  RELEASE (_documentTabs);
  RELEASE (_currentDocument);
  RELEASE (_editorFont);
  RELEASE (_backgroundColor);
  RELEASE (_textColor);
  RELEASE (_monitor);
  RELEASE (_session);
  RELEASE (_intelligence);
  RELEASE (_findController);
  [super dealloc];
}

- (void) editorFontsChanged: (NSNotification *)notification
{
  [self setEditorFont: [YCodePreferences fontForPane: @"Editor"]];
}

- (void) fileModificationChanged: (NSNotification *)notification
{
  [_intelligence synchronizeLanguageServer];
  NSEnumerator *savedDocuments = [_openDocuments objectEnumerator];
  YCodeEditorDocument *savedDocument;
  while ((savedDocument = [savedDocuments nextObject]))
    if (![savedDocument isModified])
      [_intelligence savedPath: [savedDocument filePath]];
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [enumerator nextObject]) != nil)
    {
      NSString *path = [document filePath];
      NSString *name = [path lastPathComponent];
      NSTabViewItem *item = [_documentTabs objectForKey: path];
      [item setLabel: [document isModified]
                         ? [@"* " stringByAppendingString: name]
                         : name];
      if ([document hasExternalChanges])
        [item setLabel: [@"! " stringByAppendingString: [item label]]];
      [item
          setToolTip:
              [document hasExternalChanges]
                  ? [path
                        stringByAppendingString:
                            @" — Changed outside Ycode; local contents preserved"]
                  : path];
    }
  [_tabView setNeedsDisplay: YES];
}

- (void) startWatchingFiles
{
  _fileWatchingStopped = NO;
  [_monitor updateFileWatchers];
}

- (BOOL) fileWatchingStopped
{
  return _fileWatchingStopped;
}

- (void) stopWatchingFiles
{
  _fileWatchingStopped = YES;
  [_intelligence stop];
  [_monitor clearFileWatchers];
}

- (void) editorPreferencesChanged: (NSNotification *)notification
{
  // Keep the settings applied by openFile: in sync with the saved preferences.
  ASSIGN (_backgroundColor,
          [YCodeSyntaxHighlighter preferredColorForKey: @"background"]);
  ASSIGN (_textColor, [YCodeSyntaxHighlighter preferredColorForKey: @"text"]);
  _showLineNumbers = ![[NSUserDefaults standardUserDefaults]
      boolForKey: @"YCodeHideEditorRulers"];
}

#pragma mark - Project Association

- (YCodeProject *) project
{
  return _project;
}

- (void) setProject: (YCodeProject *)project
{
  if (_project != project)
    {
      [self restartCodeIntelligence: nil];
      [_intelligence resetHistory];
    }
  ASSIGN (_project, project);
  [_session restoreLastSourceFile];
}

#pragma mark - Tab View Association

- (NSTabView *) tabView
{
  return _tabView;
}

- (void) setTabView: (NSTabView *)tabView
{
  ASSIGN (_tabView, tabView);
  [_tabView setDelegate: self];
  [_tabView setTabViewType: NSTopTabsBezelBorder];
  [_session restoreLastSourceFile];
}

#pragma mark - Document Management

- (NSArray *) openDocuments
{
  return _openDocuments;
}

- (YCodeEditorDocument *) currentDocument
{
  return _currentDocument;
}

- (void) setCurrentDocument: (YCodeEditorDocument *)document
{
  if (_currentDocument != document)
    {
      [_intelligence invalidateDefinition];
      [_session saveCursorPositionForDocument: _currentDocument];
      ASSIGN (_currentDocument, document);
      [_intelligence scheduleForDocument: document];
      [_findController updateFindPanel];
      [_session rememberCurrentSourceFile];
      [[NSNotificationCenter defaultCenter]
          postNotificationName: YCodeCurrentDocumentDidChangeNotification
                        object: self];

      // Update tab view selection
      if (document && _tabView)
        {
          NSTabViewItem *tab = [self tabForDocument: document];
          if (tab)
            {
              [_tabView selectTabViewItem: tab];
            }
        }
    }
}

#pragma mark - Optional Code Intelligence

- (BOOL) canGoToDefinition
{
  return [_intelligence canGoToDefinition];
}

- (BOOL) canGoBack
{
  return [_intelligence canGoBack];
}

- (IBAction) restartCodeIntelligence: (id)sender
{
  [_intelligence restartCodeIntelligence: sender];
}

- (IBAction) goToDefinition: (id)sender
{
  [_intelligence goToDefinition: sender];
}

- (void) showCodeInformation: (id)sender
{
  [_intelligence showCodeInformation: sender];
}

- (void) showDocumentSymbols: (id)sender
{
  [_intelligence showDocumentSymbols: sender];
}

- (void) findReferences: (id)sender
{
  [_intelligence findReferences: sender];
}

- (void) renameSymbol: (id)sender
{
  [_intelligence renameSymbol: sender];
}

- (void) requestSemanticRename: (NSString *)name
                    snapshots: (NSDictionary *)snapshots
{
  [_intelligence requestSemanticRename: name snapshots: snapshots];
}

- (void) showCodeIntelligenceStatus: (id)sender
{
  [_intelligence showCodeIntelligenceStatus: sender];
}

- (void) completeCode: (id)sender
{
  [_intelligence completeCode: sender];
}

- (void) languageServer: (YCodeLanguageServer *)server
    receivedDefinition: (id)result
               context: (id)context
                 error: (NSString *)error
{
  [_intelligence languageServer: server
             receivedDefinition: result
                        context: context
                          error: error];
}

- (IBAction) goBack: (id)sender
{
  [_intelligence goBack: sender];
}

- (void) quickOpenFile: (id)sender
{
  [_intelligence quickOpenFile: sender];
}

- (void) activateCodeItem: (NSDictionary *)item
{
  [_intelligence activateCodeItem: item];
}

- (void) languageServer: (YCodeLanguageServer *)server
           diagnostics: (NSArray *)diagnostics
               forPath: (NSString *)path
                  text: (NSString *)text
{
  [_intelligence languageServer: server
                    diagnostics: diagnostics
                        forPath: path
                           text: text];
}

- (void) showCodeDiagnostics: (id)sender
{
  [_intelligence showCodeDiagnostics: sender];
}

#pragma mark - File Operations

- (BOOL) openFile: (NSString *)filePath
{
  if (!filePath || [filePath length] == 0)
    {
      return NO;
    }

  // Check if file is already open
  YCodeEditorDocument *existingDoc = [self documentForFilePath: filePath];
  if (existingDoc)
    {
      [self setCurrentDocument: existingDoc];
      return YES;
    }

  // Create new document
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: filePath];
  [document setEditorController: self];

  // Apply editor settings
  NSTextView *textView = [document textView];
  if (textView)
    {
      [textView setFont: _editorFont];
      [textView setBackgroundColor: _backgroundColor];
      [textView setTextColor: _textColor];
    }

  // Load file content
  if ([document loadFromFile])
    {
      [_openDocuments addObject: document];

      // Create tab
      NSTabViewItem *tabItem =
          [[YCodeEditorTabItem alloc] initWithIdentifier: filePath];
      [tabItem setLabel: [filePath lastPathComponent]];
      [tabItem setView: [document editorView]];
      /* Avoid GNUstep key-loop reconstruction through a closed tab. */
      [tabItem setInitialFirstResponder: [document textView]
                                            ?: [document editorView]];
      [tabItem setToolTip: filePath];

      if (_tabView)
        {
          [_tabView addTabViewItem: tabItem];
        }

      [_documentTabs setObject: tabItem forKey: filePath];
      [_monitor updateFileWatchers];
      [self setCurrentDocument: document];
      // Restore known files; unseen files begin at the first character.
      NSString *key = [_session cursorPositionKeyForDocument: document];
      id saved = key ? [[NSUserDefaults standardUserDefaults] objectForKey: key]
                     : nil;
      NSUInteger location = 0;
      if ([saved isKindOfClass: [NSNumber class]] && [saved doubleValue] >= 0)
        location
            = MIN ([saved unsignedIntegerValue], [[textView string] length]);
      [document setSelectedRange: NSMakeRange (location, 0)];

      [_intelligence synchronizeLanguageServer];
      RELEASE (tabItem);
      RELEASE (document);
      return YES;
    }
  else
    {
      [document setEditorController: nil];
      RELEASE (document);
      return NO;
    }
}

- (BOOL) confirmClosingDocument: (YCodeEditorDocument *)document
{
  // Check for unsaved changes
  if ([document isModified])
    {
      NSAlert *alert = [[NSAlert alloc] init];
      [alert
          setMessageText: [NSString
                             stringWithFormat:
                                 @"Do you want to save the changes to \"%@\"?",
                                 [document fileName]]];
      [alert setInformativeText:
                 @"Your changes will be lost if you don't save them."];
      [alert addButtonWithTitle: @"Save"];
      [alert addButtonWithTitle: @"Don't Save"];
      [alert addButtonWithTitle: @"Cancel"];

      NSInteger result = [alert runModal];
      RELEASE (alert);

      if (result == NSAlertThirdButtonReturn)
        {
          return NO; // Cancel
        }
      else if (result == NSAlertFirstButtonReturn)
        {
          if (![document saveToFile])
            {
              return NO; // Save failed
            }
        }
    }

  return YES;
}

- (BOOL) canCloseFiles
{
  NSEnumerator *documents = [[self openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]) != nil)
    if (![self confirmClosingDocument: document])
      return NO;
  [_session saveCursorPositions: nil];
  return YES;
}

- (BOOL) closeFile: (NSString *)filePath
{
  YCodeEditorDocument *document = [self documentForFilePath: filePath];
  if (!document)
    {
      return NO;
    }

  if (![self confirmClosingDocument: document])
    return NO;

  [_session saveCursorPositionForDocument: document];

  [_intelligence clearCodeDiagnosticsForDocument: document];
  [_intelligence closePath: [document filePath]];

  // Remove tab
  NSTabViewItem *tabItem = [_documentTabs objectForKey: filePath];
  if (tabItem && _tabView)
    {
      [_tabView removeTabViewItem: tabItem];
    }
  [_documentTabs removeObjectForKey: filePath];

  // Remove document
  [document setEditorController: nil];
  [_openDocuments removeObject: document];
  [_monitor updateFileWatchers];

  // Update current document
  if (_currentDocument == document)
    {
      if ([_openDocuments count] > 0)
        {
          [self setCurrentDocument: [_openDocuments lastObject]];
        }
      else
        {
          [self setCurrentDocument: nil];
        }
    }

  return YES;
}

- (BOOL) saveCurrentFile
{
  if (_currentDocument)
    {
      return [_currentDocument saveToFile];
    }
  return NO;
}

- (BOOL) saveAllFiles
{
  BOOL allSaved = YES;
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;

  while ((document = [enumerator nextObject]) != nil)
    {
      if ([document isModified])
        {
          if (![document saveToFile])
            {
              allSaved = NO;
            }
        }
    }

  return allSaved;
}

#pragma mark - Document Operations

- (YCodeEditorDocument *) documentForFilePath: (NSString *)filePath
{
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;

  while ((document = [enumerator nextObject]) != nil)
    {
      if ([[document filePath] isEqualToString: filePath])
        {
          return document;
        }
    }

  return nil;
}

- (NSTabViewItem *) tabForDocument: (YCodeEditorDocument *)document
{
  if (document)
    {
      return [_documentTabs objectForKey: [document filePath]];
    }
  return nil;
}

#pragma mark - Editor Settings

- (NSFont *) editorFont
{
  return _editorFont;
}

- (void) setEditorFont: (NSFont *)font
{
  ASSIGN (_editorFont, font);

  // Apply to all open documents
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;

  while ((document = [enumerator nextObject]) != nil)
    {
      [[document textView] setFont: font];
      [[document textView] sizeToFit];
      [[[document scrollView] horizontalRulerView] setNeedsDisplay: YES];
      [[[document scrollView] verticalRulerView] setNeedsDisplay: YES];
    }
}

- (NSColor *) backgroundColor
{
  return _backgroundColor;
}

- (void) setBackgroundColor: (NSColor *)color
{
  ASSIGN (_backgroundColor, color);
  ASSIGN (_textColor,
          [YCodeSyntaxHighlighter plainTextColorForBackground: color]);

  // Apply to all open documents
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;

  while ((document = [enumerator nextObject]) != nil)
    {
      [[document textView] setBackgroundColor: color];
      [[document textView] setTextColor: _textColor];
      [document applySyntaxHighlighting];
    }
}

- (NSColor *) textColor
{
  return _textColor;
}

- (void) setTextColor: (NSColor *)color
{
  color =
      [YCodeSyntaxHighlighter plainTextColorForBackground: _backgroundColor];
  ASSIGN (_textColor, color);

  // Apply to all open documents
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;

  while ((document = [enumerator nextObject]) != nil)
    {
      [[document textView] setTextColor: color];
      [document applySyntaxHighlighting];
    }
}

- (BOOL) showLineNumbers
{
  return _showLineNumbers;
}

- (void) setShowLineNumbers: (BOOL)show
{
  _showLineNumbers = show;
  // TODO: Update line number display in all documents
}

- (BOOL) syntaxHighlighting
{
  return _syntaxHighlighting;
}

- (void) setSyntaxHighlighting: (BOOL)highlighting
{
  _syntaxHighlighting = highlighting;

  // Apply to all open documents
  NSEnumerator *enumerator = [_openDocuments objectEnumerator];
  YCodeEditorDocument *document;

  while ((document = [enumerator nextObject]) != nil)
    {
      [document applySyntaxHighlighting];
    }
}

#pragma mark - Editor Actions

- (IBAction) newFile: (id)sender
{
  // Create new untitled document
  static NSInteger untitledCounter = 1;
  NSString *fileName =
      [NSString stringWithFormat: @"Untitled-%ld", (long)untitledCounter++];

  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: fileName content: @""];
  if (!document)
    {
      NSBeep ();
      return;
    }
  [document setEditorController: self];
  [_openDocuments addObject: document];

  // Create tab
  NSTabViewItem *tabItem =
      [[YCodeEditorTabItem alloc] initWithIdentifier: fileName];
  [tabItem setLabel: fileName];
  [tabItem setView: [document editorView]];
  /* Avoid GNUstep key-loop reconstruction through a closed tab. */
  [tabItem
      setInitialFirstResponder: [document textView] ?: [document editorView]];

  if (_tabView)
    {
      [_tabView addTabViewItem: tabItem];
    }

  [_documentTabs setObject: tabItem forKey: fileName];
  [self setCurrentDocument: document];

  RELEASE (tabItem);
  RELEASE (document);
}

- (IBAction) saveFile: (id)sender
{
  [self saveCurrentFile];
}

- (IBAction) closeCurrentFile: (id)sender
{
  if (_currentDocument)
    {
      [self closeFile: [_currentDocument filePath]];
    }
}

- (void) closeFindPanel
{
  [_findController closeFindPanel];
}

- (IBAction) findInFile: (id)sender
{
  [_findController findInFile: sender];
}

- (IBAction) replaceInFile: (id)sender
{
  [_findController replaceInFile: sender];
}

- (IBAction) findNext: (id)sender
{
  [_findController findNext: sender];
}

- (IBAction) findPrevious: (id)sender
{
  [_findController findPrevious: sender];
}

- (IBAction) replaceMatch: (id)sender
{
  [_findController replaceMatch: sender];
}

- (IBAction) replaceAndFind: (id)sender
{
  [_findController replaceAndFind: sender];
}

- (IBAction) replaceAll: (id)sender
{
  [_findController replaceAll: sender];
}

#pragma mark - NSTabViewDelegate

- (void) tabView: (NSTabView *)tabView
    didSelectTabViewItem: (NSTabViewItem *)tabViewItem
{
  NSString *filePath = [tabViewItem identifier];
  YCodeEditorDocument *document = [self documentForFilePath: filePath];
  if (document)
    {
      [self setCurrentDocument: document];
    }
}

- (BOOL) tabView: (NSTabView *)tabView
    shouldSelectTabViewItem: (NSTabViewItem *)tabViewItem
{
  return YES;
}

@end
