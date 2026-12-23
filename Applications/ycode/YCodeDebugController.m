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
#import "YCodeDebugController.h"
#import "YCodeWindowControllerPrivate.h"
#import "YCodeControlIcons.h"
#import "YCodeVariablesView.h"
#import "YCodeProject.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCEditorView.h"

@implementation YCodeDebugController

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
  RELEASE (_lastDebuggerActivity);
  [super dealloc];
}

- (void) setup
{
  NSTabViewItem *debuggerTab =
      [[NSTabViewItem alloc] initWithIdentifier: @"debugger"];
  [debuggerTab setLabel: @"Debugger"];
  NSView *debuggerView = AUTORELEASE (
      [[NSView alloc] initWithFrame: [[_owner bottomTabView] contentRect]]);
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
      [button
          setToolTip: [@"Debugger: "
                         stringByAppendingString: [titles
                                                     objectAtIndex: index]]];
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
  [controlsScroll setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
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
  [variablesButton setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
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
  [[_debuggerCommandField cell] setPlaceholderString: @"Debugger command"];
  [_debuggerCommandField
      setToolTip: @"Command for the selected debugger backend"];
  [_debuggerCommandField setTarget: self];
  [_debuggerCommandField setAction: @selector (debugConsoleCommand:)];
  [_debuggerCommandField setEnabled: NO];
  [debuggerView addSubview: _debuggerCommandField];
  [debuggerTab setView: debuggerView];
  [[_owner bottomTabView] addTabViewItem: debuggerTab];
  RELEASE (debuggerTab);
}

- (NSTextView *) textView
{
  return _debuggerTextView;
}

- (void) updateDebuggerViews
{
  YCodeDebugger *debugger =
      [_owner project] ? [[[_owner project] buildSystem] debugger] : nil;
  [_debuggerVariablesView setDebugger: debugger];
  {
    NSEnumerator *documentEnumerator =
        [[[_owner editorController] openDocuments] objectEnumerator];
    YCodeEditorDocument *document;
    while ((document = [documentEnumerator nextObject]) != nil)
      {
        YCEditorRulerView *ruler
            = (YCEditorRulerView *)[[document scrollView] verticalRulerView];
        [ruler setDebugger: debugger
                      file: [document filePath]
                    active: [[[_owner project] buildSystem] isDebugging] ||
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
      if (sel_isEqual ([button action], @selector (debugAction:)))
        [button
            setEnabled: [self validateDebuggerAction: @selector (debugAction:)
                                                tag: [button tag]]];
  }
  [[[_owner window] toolbar] validateVisibleItems];
  NSString *activity = [debugger sessionDescription];
  if (![_lastDebuggerActivity isEqual: activity])
    {
      ASSIGN (_lastDebuggerActivity, activity);
      [_owner updateBuildStatus: nil];
    }
}

- (void) debuggerDidChange: (NSNotification *)notification
{
  if ([_owner project] &&
      [notification object] == [[[_owner project] buildSystem] debugger])
    [self updateDebuggerViews];
}

- (void) buildSystem: (id)buildSystem didReceiveDebuggerOutput: (NSString *)output
{
  NSTextStorage *storage = [_debuggerTextView textStorage];
  [storage appendAttributedString: [_owner decodeOutput: output
                                                stream: @"debugger"]];
  [_debuggerTextView scrollRangeToVisible: NSMakeRange ([storage length], 0)];
}

- (BOOL) validateDebuggerAction: (SEL)action tag: (NSInteger)tag
{
  YCodeBuildSystem *build = [[_owner project] buildSystem];
  if (sel_isEqual (action, @selector (debugProject:)))
    return [_owner project] && ![build isBusy];
  YCodeDebugger *debugger = [build debugger];
  if (sel_isEqual (action, @selector (toggleBreakpoint:)))
    return [debugger canSetBreakpointAtFile: [[[_owner editorController]
                                                currentDocument] filePath]];
  if (![build isDebugging] || ![debugger isReady])
    return NO;
  return [debugger canPerformAction: (YCodeDebuggerAction)tag];
}

- (IBAction) debugProject: (id)sender
{
  if ([_owner prepareRun] && [_owner prepareBuild] &&
      [[[_owner project] buildSystem] debug])
    {
      [_debuggerTextView setString: @""];
      [[_owner bottomTabView] selectTabViewItemWithIdentifier: @"debugger"];
    }
}

- (IBAction) debugAction: (id)sender
{
  if (![[[_owner project] buildSystem] isDebugging])
    return;
  NSInteger index = [sender tag];
  if (index >= YCodeDebuggerRun && index <= YCodeDebuggerFrameDown)
    [[[[_owner project] buildSystem] debugger]
        performAction: (YCodeDebuggerAction)index];
}

- (IBAction) debugConsoleCommand: (id)sender
{
  if (![[[[_owner project] buildSystem] debugger] isReady])
    return;
  [self buildSystem: [[_owner project] buildSystem]
      didReceiveDebuggerOutput: [NSString
                                   stringWithFormat: @"(%@) %@\n",
                                                    [[[[_owner project]
                                                        buildSystem] debugger]
                                                        displayName],
                                                    [sender stringValue]]];
  [[[[_owner project] buildSystem] debugger]
      consoleCommand: [sender stringValue]];
  [sender setStringValue: @""];
}

- (IBAction) toggleBreakpoint: (id)sender
{
  YCodeEditorDocument *document = [[_owner editorController] currentDocument];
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
  [[[[_owner project] buildSystem] debugger]
      toggleBreakpointAtFile: [document filePath]
                        line: line];
  [_owner setBottomPanelVisible: YES];
  [[_owner bottomTabView] selectTabViewItemWithIdentifier: @"debugger"];
}

- (void) buildSystem: (id)buildSystem
      stoppedAtFile: (NSString *)file
               line: (NSUInteger)line
{
  if (![[_owner editorController] openFile: file])
    return;
  YCodeEditorDocument *document = [[_owner editorController] currentDocument];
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
  [_owner setBottomPanelVisible: YES];
  [[_owner bottomTabView] selectTabViewItemWithIdentifier: @"debugger"];
  [self updateDebuggerViews];
}

@end
