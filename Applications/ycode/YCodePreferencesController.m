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

#import "YCodePreferencesController.h"
#import "YCodePreferences.h"
#import "YCodeSyntaxHighlighter.h"
#import "YCodeCompilerSettings.h"
#import "YCodeLanguageServer.h"
#import "YCodeProject.h"

#include <float.h>

/* The Fonts panel routes actions to the main window when it becomes key. */
@interface YCodePreferencesPanel : NSPanel
@end

@implementation YCodePreferencesPanel
- (BOOL) canBecomeMainWindow
{
  return YES;
}

@end

/* Keep font-panel actions in the responder chain of the selected preference. */
@interface YCodePreferenceFontButton : NSButton
@end

@implementation YCodePreferenceFontButton
- (BOOL) acceptsFirstResponder
{
  return YES;
}

- (void) changeFont: (id)sender
{
  NSString *pane = [[YCodePreferences fontPanes] objectAtIndex: [self tag]];
  NSFont *font = [sender convertFont: [YCodePreferences fontForPane: pane]];
  if (font && [font pointSize] >= 6 && [font pointSize] <= 144)
    {
      [YCodePreferences setFont: font forPane: pane];
      [[NSFontManager sharedFontManager] setSelectedFont: font isMultiple: NO];
      [[self target] performSelector: @selector (refreshFontPreferences)];
    }
}

@end

@interface YCodeTerminalFontButton : NSButton
@end
@implementation YCodeTerminalFontButton
- (BOOL) acceptsFirstResponder
{
  return YES;
}

- (void) changeFont: (id)sender
{
  [YCodePreferences
      setTerminalFont: [sender convertFont: [YCodePreferences terminalFont]]];
  [[NSFontManager sharedFontManager]
      setSelectedFont: [YCodePreferences terminalFont]
           isMultiple: NO];
  [[self target] performSelector: @selector (refreshTerminalPreferences)];
}

@end

@interface AppController (Preferences)
- (YCodeProject *) currentProject;
@end

@implementation YCodePreferencesController

- (id) initWithOwner: (AppController *)owner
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
  RELEASE (_fontChoices);
  RELEASE (_compilerSettingsPanel);
  RELEASE (_editorColorWells);
  RELEASE (_preferencesPanel);
  RELEASE (_issueColorWells);
  [super dealloc];
}

- (void) refreshEditorColorWells
{
  NSArray *keys = [YCodeSyntaxHighlighter colorPreferenceKeys];
  NSUInteger i;
  for (i = 0; i < [_editorColorWells count]; i++)
    [[_editorColorWells objectAtIndex: i]
        setColor: [YCodeSyntaxHighlighter
                     preferredColorForKey: [keys objectAtIndex: i]]];
}

- (void) changeEditorColor: (NSColorWell *)sender
{
  NSString *key = [[YCodeSyntaxHighlighter colorPreferenceKeys]
      objectAtIndex: [sender tag]];
  [YCodeSyntaxHighlighter setPreferredColor: [sender color] forKey: key];
  [self refreshEditorColorWells];
}

- (void) resetEditorColors: (id)sender
{
  [YCodeSyntaxHighlighter resetColorPreferences];
  [self refreshEditorColorWells];
}

- (void) changeFileWatching: (id)sender
{
  [YCodePreferences
      setFileWatchingEnabled: [_fileWatchingCheckbox state] == NSOnState];
}

- (void) changeTabPreferences: (id)sender
{
  [YCodePreferences
      setControlIndentWidth: [_controlIndentChoice indexOfSelectedItem] + 1];
  [YCodePreferences setTabWidth: [_tabWidthChoice indexOfSelectedItem] + 1
                      useSpaces: [_spacesForTabs state] == NSOnState
             useProjectSettings: [_projectIndentation state] == NSOnState];
}

- (void) setupTabPreferences
{
  _tabPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _tabPreferencesView];
  NSTextField *label = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 404, 190, 24)]);
  [label setStringValue: @"Tab / indent width (spaces):"];
  [label setEditable: NO];
  [label setSelectable: NO];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [_tabPreferencesView addSubview: label];
  _tabWidthChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (260, 401, 110, 28)
          pullsDown: NO]);
  NSUInteger width;
  for (width = 1; width <= 16; width++)
    [_tabWidthChoice
        addItemWithTitle: [NSString
                             stringWithFormat: @"%lu", (unsigned long)width]];
  [_tabWidthChoice setTarget: self];
  [_tabWidthChoice setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _tabWidthChoice];
  _spacesForTabs = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 360, 350, 28)]);
  [_spacesForTabs setButtonType: NSSwitchButton];
  [_spacesForTabs setTitle: @"Insert spaces instead of tab characters"];
  [_spacesForTabs setTarget: self];
  [_spacesForTabs setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _spacesForTabs];
  _projectIndentation = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 320, 350, 28)]);
  [_projectIndentation setButtonType: NSSwitchButton];
  [_projectIndentation setTitle: @"Honor project .clang-format settings"];
  [_projectIndentation setTarget: self];
  [_projectIndentation setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _projectIndentation];
  NSTextField *controlLabel = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 276, 230, 24)]);
  [controlLabel setStringValue: @"Auto indentation (spaces):"];
  [controlLabel setEditable: NO];
  [controlLabel setSelectable: NO];
  [controlLabel setBezeled: NO];
  [controlLabel setDrawsBackground: NO];
  [_tabPreferencesView addSubview: controlLabel];
  _controlIndentChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (260, 273, 110, 28)
          pullsDown: NO]);
  for (width = 1; width <= 16; width++)
    [_controlIndentChoice
        addItemWithTitle: [NSString
                             stringWithFormat: @"%lu", (unsigned long)width]];
  [_controlIndentChoice setTarget: self];
  [_controlIndentChoice setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _controlIndentChoice];
  NSTextField *hint = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 140, 350, 120)]);
  [hint
      setStringValue:
          @"Auto indentation adds spaces after control statements and opening braces, and removes the same amount after closing braces. It is independent of tab width and project settings. Changes apply immediately; existing whitespace is preserved."];
  [hint setEditable: NO];
  [hint setSelectable: NO];
  [hint setBezeled: NO];
  [hint setDrawsBackground: NO];
  [hint setFont: [NSFont systemFontOfSize: 12]];
  [_tabPreferencesView addSubview: hint];
}

- (void) refreshTerminalPreferences
{
  NSFont *font = [YCodePreferences terminalFont];
  [_terminalFontChoice
      setTitle: [NSString stringWithFormat: @"%@ — %g pt…", [font displayName],
                                          (double)[font pointSize]]];
  [_terminalCursorWell setColor: [YCodePreferences terminalCursorColor]];
  [_terminalCursorShapeChoice
      selectItemAtIndex: [YCodePreferences terminalCursorShape]];
  NSString *lines = [NSString
      stringWithFormat: @"%lu", (unsigned long)
                                   [YCodePreferences terminalScrollbackLines]];
  if ([_terminalScrollbackChoice indexOfItemWithTitle: lines] < 0)
    [_terminalScrollbackChoice addItemWithTitle: lines];
  [_terminalScrollbackChoice selectItemWithTitle: lines];
  [_terminalForegroundWell
      setColor: [YCodePreferences terminalForegroundColor]];
  [_terminalBackgroundWell
      setColor: [YCodePreferences terminalBackgroundColor]];
  [_terminalBellCheckbox setState: [YCodePreferences terminalAudibleBell]
                                      ? NSOnState
                                      : NSOffState];
  [_terminalBlinkCheckbox setState: [YCodePreferences terminalCursorBlink]
                                       ? NSOnState
                                       : NSOffState];
}

- (void) changeTerminalPreferences: (id)sender
{
  if (sender == _terminalCursorWell)
    [YCodePreferences setTerminalCursorColor: [_terminalCursorWell color]];
  else if (sender == _terminalCursorShapeChoice)
    [YCodePreferences setTerminalCursorShape: [_terminalCursorShapeChoice
                                                 indexOfSelectedItem]];
  else if (sender == _terminalForegroundWell
           || sender == _terminalBackgroundWell)
    [YCodePreferences
        setTerminalForegroundColor: [_terminalForegroundWell color]
                   backgroundColor: [_terminalBackgroundWell color]];
  else if (sender == _terminalScrollbackChoice)
    [YCodePreferences
        setTerminalScrollbackLines: [[_terminalScrollbackChoice
                                       titleOfSelectedItem] integerValue]];
  else if (sender == _terminalBellCheckbox)
    [YCodePreferences
        setTerminalAudibleBell: [_terminalBellCheckbox state] == NSOnState];
  else if (sender == _terminalBlinkCheckbox)
    [YCodePreferences
        setTerminalCursorBlink: [_terminalBlinkCheckbox state] == NSOnState];
  // Do not refresh active wells here: setColor: writes back to the shared
  // Color panel and can overwrite an in-progress color selection.
}

- (void) resetTerminalPreferences: (id)sender
{
  [_terminalForegroundWell deactivate];
  [_terminalBackgroundWell deactivate];
  [_terminalCursorWell deactivate];
  [YCodePreferences resetTerminalPreferences];
  [self refreshTerminalPreferences];
}

- (void) setupTerminalPreferences
{
  _terminalPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _terminalPreferencesView];
  NSArray *labels = [NSArray
      arrayWithObjects: @"Fixed-pitch font", @"Text color", @"Background color",
                       @"Cursor color", @"Cursor shape",
                       @"Scrollback lines (0 = none)", nil];
  CGFloat positions[] = { 410, 340, 300, 260, 220, 180 };
  NSUInteger i;
  for (i = 0; i < [labels count]; i++)
    {
      NSTextField *label = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (20, positions[i], 240, 22)]);
      [label setStringValue: [labels objectAtIndex: i]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_terminalPreferencesView addSubview: label];
    }
  _terminalFontChoice = AUTORELEASE ([[YCodeTerminalFontButton alloc]
      initWithFrame: NSMakeRect (20, 375, 350, 28)]);
  [_terminalFontChoice setBezelStyle: NSRoundedBezelStyle];
  [_terminalFontChoice
      setToolTip:
          @"Choose a fixed-pitch font, 6–72 points, in the Fonts panel."];
  _terminalCursorWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (300, 258, 70, 28)]);
  _terminalCursorShapeChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (195, 218, 175, 28)
          pullsDown: NO]);
  [_terminalCursorShapeChoice
      addItemsWithTitles: [NSArray arrayWithObjects: @"Program controlled",
                                                   @"Block", @"Outline",
                                                   @"Vertical line",
                                                   @"Underline", nil]];
  _terminalScrollbackChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (265, 178, 105, 28)
          pullsDown: NO]);
  [_terminalScrollbackChoice
      addItemsWithTitles: [NSArray arrayWithObjects: @"0", @"1000", @"5000",
                                                   @"10000", @"50000", nil]];
  _terminalForegroundWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (300, 338, 70, 28)]);
  _terminalBackgroundWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (300, 298, 70, 28)]);
  _terminalBellCheckbox = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 140, 350, 28)]);
  [_terminalBellCheckbox setButtonType: NSSwitchButton];
  [_terminalBellCheckbox setTitle: @"Audible terminal bell"];
  _terminalBlinkCheckbox = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 105, 350, 28)]);
  [_terminalBlinkCheckbox setButtonType: NSSwitchButton];
  [_terminalBlinkCheckbox setTitle: @"Allow programs to blink the cursor"];
  NSArray *controls = [NSArray
      arrayWithObjects: _terminalFontChoice, _terminalCursorWell,
                       _terminalCursorShapeChoice, _terminalScrollbackChoice,
                       _terminalForegroundWell, _terminalBackgroundWell,
                       _terminalBellCheckbox, _terminalBlinkCheckbox, nil];
  NSEnumerator *enumerator = [controls objectEnumerator];
  NSControl *control;
  while ((control = [enumerator nextObject]) != nil)
    {
      [control setTarget: self];
      [control setAction: @selector (changeTerminalPreferences:)];
      [_terminalPreferencesView addSubview: control];
    }
  [_terminalFontChoice setAction: @selector (chooseTerminalFont:)];
  [_terminalForegroundWell setContinuous: YES];
  [_terminalBackgroundWell setContinuous: YES];
  [_terminalCursorWell setContinuous: YES];
  NSTextField *hint = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 58, 350, 42)]);
  [hint
      setStringValue:
          @"Changes apply immediately to all terminals.\nReducing scrollback discards the oldest lines."];
  [hint setFont: [NSFont systemFontOfSize: 12]];
  [hint setEditable: NO];
  [hint setBezeled: NO];
  [hint setDrawsBackground: NO];
  [_terminalPreferencesView addSubview: hint];
  NSButton *reset = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
  [reset setTitle: @"Restore Defaults"];
  [reset setBezelStyle: NSRoundedBezelStyle];
  [reset setTarget: self];
  [reset setAction: @selector (resetTerminalPreferences:)];
  [_terminalPreferencesView addSubview: reset];
}

- (void) refreshIssueColors
{
  NSArray *severities =
      [NSArray arrayWithObjects: @"error", @"warning", @"note", nil];
  NSUInteger index;
  for (index = 0; index < [_issueColorWells count]; index++)
    [[_issueColorWells objectAtIndex: index]
        setColor: [YCodePreferences
                     issueColorForSeverity: [severities objectAtIndex: index]]];
}

- (void) changeIssueColor: (id)sender
{
  NSArray *severities =
      [NSArray arrayWithObjects: @"error", @"warning", @"note", nil];
  NSUInteger index = [_issueColorWells indexOfObjectIdenticalTo: sender];
  if (index != NSNotFound)
    [YCodePreferences setIssueColor: [sender color]
                        forSeverity: [severities objectAtIndex: index]];
}

- (void) resetIssueColors: (id)sender
{
  [YCodePreferences resetIssueColors];
  [self refreshIssueColors];
}

- (void) setupIssuePreferences
{
  _issuePreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _issuePreferencesView];
  _issueColorWells = [NSMutableArray new];
  NSArray *labels =
      [NSArray arrayWithObjects: @"Errors", @"Warnings", @"Notes", nil];
  NSUInteger index;
  for (index = 0; index < [labels count]; index++)
    {
      CGFloat y = 405 - index * 40;
      NSTextField *label = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, y, 250, 24)]);
      [label setStringValue: [labels objectAtIndex: index]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_issuePreferencesView addSubview: label];
      NSColorWell *well = AUTORELEASE (
          [[NSColorWell alloc] initWithFrame: NSMakeRect (290, y, 80, 26)]);
      [well setContinuous: YES];
      [well setTarget: self];
      [well setAction: @selector (changeIssueColor:)];
      [_issueColorWells addObject: well];
      [_issuePreferencesView addSubview: well];
    }
  NSButton *reset = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
  [reset setTitle: @"Restore Defaults"];
  [reset setBezelStyle: NSRoundedBezelStyle];
  [reset setTarget: self];
  [reset setAction: @selector (resetIssueColors:)];
  [_issuePreferencesView addSubview: reset];
}

- (void) changeConnectionPreferences: (id)sender
{
  if (sender == _connectionColorWell)
    [YCodePreferences setConnectionLineColor: [_connectionColorWell color]];
  else
    [YCodePreferences
        setConnectionLineWidth: [_connectionWidthChoice indexOfSelectedItem]
                               + 1];
}

- (void) setupConnectionPreferences
{
  _connectionPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _connectionPreferencesView];
  NSArray *labels = [NSArray
      arrayWithObjects: @"Connection line color", @"Line width (points)",
                       @"Select a connection in the model viewer to",
                       @"show its path. Changes apply immediately.", nil];
  NSUInteger index;
  for (index = 0; index < [labels count]; index++)
    {
      NSTextField *label = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (20,
                                    index < 2 ? 405 - index * 40
                                              : 310 - (index - 2) * 22,
                                    350, 24)]);
      [label setStringValue: [labels objectAtIndex: index]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_connectionPreferencesView addSubview: label];
    }
  _connectionColorWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (290, 405, 80, 26)]);
  [_connectionColorWell setContinuous: YES];
  [_connectionColorWell setTarget: self];
  [_connectionColorWell setAction: @selector (changeConnectionPreferences:)];
  [_connectionPreferencesView addSubview: _connectionColorWell];
  _connectionWidthChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (290, 365, 80, 26)
          pullsDown: NO]);
  for (index = 1; index <= 10; index++)
    [_connectionWidthChoice
        addItemWithTitle: [NSString
                             stringWithFormat: @"%lu", (unsigned long)index]];
  [_connectionWidthChoice setTarget: self];
  [_connectionWidthChoice setAction: @selector (changeConnectionPreferences:)];
  [_connectionPreferencesView addSubview: _connectionWidthChoice];
}

- (void) changeSystemBrowser: (id)sender
{
  [YCodePreferences
      setUseSystemBrowser: [_systemBrowserCheckbox state] == NSOnState];
}

- (void) selectPreferenceGroup: (id)sender
{
  if ([_fontChoices containsObject: [_preferencesPanel firstResponder]] ||
      [_preferencesPanel firstResponder] == _terminalFontChoice)
    [_preferencesPanel makeFirstResponder: _preferencesGroup];
  BOOL colors = [_preferencesGroup indexOfSelectedItem] == 0;
  [_colorPreferencesView setHidden: !colors];
  [_editorPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 1];
  [_fontPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 2];
  [_tabPreferencesView setHidden: [_preferencesGroup indexOfSelectedItem] != 3];
  [_terminalPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 4];
  [_connectionPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 5];
  [_issuePreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 6];
  [_runPreferencesView setHidden: [_preferencesGroup indexOfSelectedItem] != 7];
  if ([_editorPreferencesView isHidden])
    [_columnGuideColorWell deactivate];
  if ([_issuePreferencesView isHidden])
    [_issueColorWells makeObjectsPerformSelector: @selector (deactivate)];
  if ([_connectionPreferencesView isHidden])
    [_connectionColorWell deactivate];
  if ([_terminalPreferencesView isHidden])
    {
      [_terminalForegroundWell deactivate];
      [_terminalBackgroundWell deactivate];
      [_terminalCursorWell deactivate];
    }
  if (!colors)
    {
      NSEnumerator *enumerator = [_editorColorWells objectEnumerator];
      NSColorWell *well;
      while ((well = [enumerator nextObject]) != nil)
        [well deactivate];
    }
}

- (void) showProjectCompilerSettings: (id)sender
{
  if (![_owner currentProject])
    return;
  DESTROY (_compilerSettingsPanel);
  _compilerSettingsPanel =
      [[YCodeCompilerSettings alloc] initWithProject: [_owner currentProject]];
  [_compilerSettingsPanel show];
}

- (void) showCompilerDefaults: (id)sender
{
  DESTROY (_compilerSettingsPanel);
  _compilerSettingsPanel = [[YCodeCompilerSettings alloc] initWithProject: nil];
  [_compilerSettingsPanel show];
}

- (void) refreshLanguageServerPreferences
{
  NSArray *modes =
      [NSArray arrayWithObjects: @"automatic", @"disabled", @"custom", nil];
  [_languageServerMode
      selectItemAtIndex: [modes indexOfObject: [YCodePreferences
                                                 languageServerMode]]];
  [_languageServerPath setStringValue: [YCodePreferences languageServerPath]];
  [_languageServerPath
      setEnabled: [[YCodePreferences languageServerMode] isEqual: @"custom"]];
  NSString *path = [YCodeLanguageServer executablePath];
  NSString *status
      = path ? [NSString stringWithFormat: @"Available: %@", path]
        : [[YCodePreferences languageServerMode] isEqual: @"disabled"]
            ? @"Code intelligence is disabled."
            : @"clangd not found. Basic editing remains available.";
  [_languageServerStatus setStringValue: status];
  [_languageServerStatus setToolTip: status];
}

- (void) changeLanguageServerPreferences: (id)sender
{
  NSArray *modes =
      [NSArray arrayWithObjects: @"automatic", @"disabled", @"custom", nil];
  [YCodePreferences
      setLanguageServerMode: [modes objectAtIndex: [_languageServerMode
                                                     indexOfSelectedItem]]
                       path: [_languageServerPath stringValue]];
  [self refreshLanguageServerPreferences];
}

- (void) changeBuildtoolSource: (NSButton *)sender
{
  [YCodePreferences setBuildtoolSourceEnabled: [sender state] == NSOnState];
}

- (void) changeWordCompletion: (NSButton *)sender
{
  [YCodePreferences setWordCompletionEnabled: [sender state] == NSOnState];
}

- (void) changeMatchingDelimiters: (NSButton *)sender
{
  [YCodePreferences
      setHighlightMatchingDelimiters: [sender state] == NSOnState];
}

- (void) changeColumnGuideColor: (NSColorWell *)sender
{
  [YCodePreferences setColumnGuideColor: [sender color]];
}

- (void) changeColumnGuide: (id)sender
{
  [YCodePreferences setColumnGuideColumn: [_columnGuideField integerValue]];
  [_columnGuideField setIntegerValue: [YCodePreferences columnGuideColumn]];
  [YCodePreferences
      setColumnGuideEnabled: [_columnGuideCheckbox state] == NSOnState];
  [_columnGuideField setEnabled: [YCodePreferences columnGuideEnabled]];
}

- (void) changeEditorRulers: (NSButton *)sender
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  [defaults setBool: [sender state] != NSOnState
             forKey: @"YCodeHideEditorRulers"];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorRulersDidChange"
                    object: nil];
}

- (void) refreshFontPreferences
{
  NSUInteger i;
  NSArray *panes = [YCodePreferences fontPanes];
  for (i = 0; i < [_fontChoices count]; i++)
    {
      NSFont *font = [YCodePreferences fontForPane: [panes objectAtIndex: i]];
      NSButton *choice = [_fontChoices objectAtIndex: i];
      NSString *name = [font displayName];
      if (![name length])
        name = [font fontName];
      [choice setTitle: [NSString stringWithFormat: @"%@ — %g pt", name,
                                                  (double)[font pointSize]]];
      /* Preview the chosen face while keeping the preference row readable. */
      [choice setFont: [[NSFontManager sharedFontManager]
                          convertFont: font
                               toSize: MIN (18, MAX (12, [font pointSize]))]];
      [choice setNeedsDisplay: YES];
    }
}

- (void) chooseTerminalFont: (NSButton *)sender
{
  [[sender window] makeKeyAndOrderFront: nil];
  [[sender window] makeMainWindow];
  [[sender window] makeFirstResponder: sender];
  NSFontManager *manager = [NSFontManager sharedFontManager];
  [manager setSelectedFont: [YCodePreferences terminalFont] isMultiple: NO];
  [manager orderFrontFontPanel: sender];
}

- (void) choosePreferenceFont: (NSButton *)sender
{
  [[sender window] makeKeyAndOrderFront: nil];
  [[sender window] makeMainWindow];
  [[sender window] makeFirstResponder: sender];
  NSFontManager *manager = [NSFontManager sharedFontManager];
  [manager setSelectedFont: [YCodePreferences
                               fontForPane: [[YCodePreferences fontPanes]
                                               objectAtIndex: [sender tag]]]
                isMultiple: NO];
  [manager orderFrontFontPanel: sender];
}

- (void) resetPreferenceFonts: (id)sender
{
  [YCodePreferences resetFonts];
  [_matchingDelimitersCheckbox
      setState: [YCodePreferences highlightMatchingDelimiters] ? NSOnState
                                                              : NSOffState];
  [self refreshFontPreferences];
  id responder = [_preferencesPanel firstResponder];
  if ([_fontChoices containsObject: responder])
    [[NSFontManager sharedFontManager]
        setSelectedFont: [YCodePreferences
                            fontForPane: [[YCodePreferences fontPanes]
                                            objectAtIndex: [responder tag]]]
             isMultiple: NO];
}

- (void) setupFontPreferences
{
  _fontPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _fontPreferencesView];
  _fontChoices = [NSMutableArray new];
  NSArray *panes = [YCodePreferences fontPanes];
  NSUInteger i;
  for (i = 0; i < [panes count]; i++)
    {
      CGFloat y = 407 - i * 85;
      NSTextField *label = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, y, 350, 22)]);
      [label setStringValue: [panes objectAtIndex: i]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_fontPreferencesView addSubview: label];
      NSButton *font = AUTORELEASE ([[YCodePreferenceFontButton alloc]
          initWithFrame: NSMakeRect (20, y - 34, 350, 30)]);
      [font setBezelStyle: NSRoundedBezelStyle];
      [font setTag: i];
      [font setToolTip: @"Choose the font and size in the Fonts panel"];
      [font setTarget: self];
      [font setAction: @selector (choosePreferenceFont:)];
      [_fontPreferencesView addSubview: font];
      [_fontChoices addObject: font];
    }
  NSButton *reset = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
  [reset setTitle: @"Restore Defaults"];
  [reset setBezelStyle: NSRoundedBezelStyle];
  [reset setTarget: self];
  [reset setAction: @selector (resetPreferenceFonts:)];
  [_fontPreferencesView addSubview: reset];
}

- (void) showPrefPanel: (id)sender
{
  if (!_preferencesPanel)
    {
      _preferencesPanel = [[YCodePreferencesPanel alloc]
          initWithContentRect: NSMakeRect (0, 0, 390, 540)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_preferencesPanel setTitle: @"Preferences"];
      [_preferencesPanel setReleasedWhenClosed: NO];
      [_preferencesPanel center];
      NSView *content = [_preferencesPanel contentView];
      _preferencesGroup = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (20, 498, 350, 28)
              pullsDown: NO]);
      [_preferencesGroup
          addItemsWithTitles: [NSArray
                                 arrayWithObjects: @"Editor Colors", @"Editor",
                                                  @"Fonts", @"Indentation",
                                                  @"Terminal",
                                                  @"Connection Line",
                                                  @"Issues", @"Run", nil]];
      [_preferencesGroup setTarget: self];
      [_preferencesGroup setAction: @selector (selectPreferenceGroup:)];
      [content addSubview: _preferencesGroup];
      _runPreferencesView = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 490)]);
      [content addSubview: _runPreferencesView];
      _systemBrowserCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 441, 350, 28)]);
      [_systemBrowserCheckbox setButtonType: NSSwitchButton];
      [_systemBrowserCheckbox setTitle: @"Use OS default browser for GSWeb"];
      [_systemBrowserCheckbox setTarget: self];
      [_systemBrowserCheckbox setAction: @selector (changeSystemBrowser:)];
      [_systemBrowserCheckbox
          setToolTip:
              @"Enabled by default. Turn off to prefer a registered GNUstep browser, with the OS default as fallback."];
      [_runPreferencesView addSubview: _systemBrowserCheckbox];
      _colorPreferencesView = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
      [content addSubview: _colorPreferencesView];
      _editorPreferencesView = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 490)]);
      [content addSubview: _editorPreferencesView];
      _buildtoolSourceCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 441, 350, 28)]);
      [_buildtoolSourceCheckbox setButtonType: NSSwitchButton];
      [_buildtoolSourceCheckbox setTitle: @"Open buildtool.plist as source"];
      [_buildtoolSourceCheckbox setTarget: self];
      [_buildtoolSourceCheckbox setAction: @selector (changeBuildtoolSource:)];
      [_buildtoolSourceCheckbox
          setToolTip:
              @"Applies when opening a buildtool.plist editor. Form remains available from its view selector."];
      [_editorPreferencesView addSubview: _buildtoolSourceCheckbox];
      _showEditorRulers = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 401, 350, 28)]);
      [_showEditorRulers setButtonType: NSSwitchButton];
      [_showEditorRulers setTitle: @"Show editor rulers (lines and columns)"];
      [_showEditorRulers setTarget: self];
      [_showEditorRulers setAction: @selector (changeEditorRulers:)];
      [_editorPreferencesView addSubview: _showEditorRulers];
      _matchingDelimitersCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 361, 350, 28)]);
      [_matchingDelimitersCheckbox setButtonType: NSSwitchButton];
      [_matchingDelimitersCheckbox setTitle: @"Highlight matching delimiters"];
      [_matchingDelimitersCheckbox setTarget: self];
      [_matchingDelimitersCheckbox
          setAction: @selector (changeMatchingDelimiters:)];
      [_editorPreferencesView addSubview: _matchingDelimitersCheckbox];
      _fileWatchingCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 321, 350, 28)]);
      [_fileWatchingCheckbox setButtonType: NSSwitchButton];
      [_fileWatchingCheckbox setTitle: @"Watch files for external changes"];
      [_fileWatchingCheckbox setTarget: self];
      [_fileWatchingCheckbox setAction: @selector (changeFileWatching:)];
      [_fileWatchingCheckbox
          setToolTip:
              @"Automatically update project folders and detect changes to open files."];
      [_editorPreferencesView addSubview: _fileWatchingCheckbox];
      _wordCompletionCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 281, 350, 28)]);
      [_wordCompletionCheckbox setButtonType: NSSwitchButton];
      [_wordCompletionCheckbox setTitle: @"Enable word and keyword completion"];
      [_wordCompletionCheckbox setTarget: self];
      [_wordCompletionCheckbox setAction: @selector (changeWordCompletion:)];
      [_wordCompletionCheckbox
          setToolTip:
              @"Suggest words and keywords after a short typing pause, or use Edit > Complete Word."];
      [_editorPreferencesView addSubview: _wordCompletionCheckbox];
      _columnGuideCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 241, 240, 28)]);
      [_columnGuideCheckbox setButtonType: NSSwitchButton];
      [_columnGuideCheckbox setTitle: @"Show column guide at column:"];
      [_columnGuideCheckbox setTarget: self];
      [_columnGuideCheckbox setAction: @selector (changeColumnGuide:)];
      [_editorPreferencesView addSubview: _columnGuideCheckbox];
      _columnGuideField = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (285, 243, 70, 24)]);
      [_columnGuideField setTarget: self];
      [_columnGuideField setAction: @selector (changeColumnGuide:)];
      [_columnGuideField
          setToolTip:
              @"Draw a guide after this many character columns. Enter a positive number (default 80)."];
      [_editorPreferencesView addSubview: _columnGuideField];
      NSTextField *guideColorLabel = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 201, 250, 24)]);
      [guideColorLabel setStringValue: @"Column guide color"];
      [guideColorLabel setEditable: NO];
      [guideColorLabel setSelectable: NO];
      [guideColorLabel setBezeled: NO];
      [guideColorLabel setDrawsBackground: NO];
      [_editorPreferencesView addSubview: guideColorLabel];
      _columnGuideColorWell = AUTORELEASE (
          [[NSColorWell alloc] initWithFrame: NSMakeRect (285, 201, 70, 26)]);
      [_columnGuideColorWell setContinuous: YES];
      [_columnGuideColorWell setTarget: self];
      [_columnGuideColorWell setAction: @selector (changeColumnGuideColor:)];
      [_editorPreferencesView addSubview: _columnGuideColorWell];
      NSTextField *serverLabel = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 154, 140, 24)]);
      [serverLabel setStringValue: @"Code intelligence"];
      [serverLabel setEditable: NO];
      [serverLabel setSelectable: NO];
      [serverLabel setBezeled: NO];
      [serverLabel setDrawsBackground: NO];
      [_editorPreferencesView addSubview: serverLabel];
      _languageServerMode = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (170, 152, 185, 28)
              pullsDown: NO]);
      [_languageServerMode
          addItemsWithTitles: [NSArray
                                 arrayWithObjects: @"Automatic", @"Disabled",
                                                  @"Custom executable", nil]];
      [_languageServerMode setTarget: self];
      [_languageServerMode
          setAction: @selector (changeLanguageServerPreferences:)];
      [_editorPreferencesView addSubview: _languageServerMode];
      NSTextField *pathLabel = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 119, 140, 24)]);
      [pathLabel setStringValue: @"clangd executable"];
      [pathLabel setEditable: NO];
      [pathLabel setSelectable: NO];
      [pathLabel setBezeled: NO];
      [pathLabel setDrawsBackground: NO];
      [_editorPreferencesView addSubview: pathLabel];
      _languageServerPath = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (170, 119, 185, 24)]);
      [_languageServerPath setTarget: self];
      [_languageServerPath
          setAction: @selector (changeLanguageServerPreferences:)];
      [_languageServerPath
          setToolTip:
              @"Overrides clangd only. Other servers use their language bundle settings. Press Return to apply."];
      [_editorPreferencesView addSubview: _languageServerPath];
      _languageServerStatus = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 53, 335, 54)]);
      [_languageServerStatus setEditable: NO];
      [_languageServerStatus setSelectable: YES];
      [_languageServerStatus setBezeled: NO];
      [_languageServerStatus setDrawsBackground: NO];
      [_languageServerStatus setFont: [NSFont systemFontOfSize: 11]];
      [_editorPreferencesView addSubview: _languageServerStatus];
      NSButton *compilerDefaults = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (170, 12, 185, 30)]);
      [compilerDefaults setTitle: @"Compiler defaults…"];
      [compilerDefaults setTarget: self];
      [compilerDefaults setAction: @selector (showCompilerDefaults:)];
      [_editorPreferencesView addSubview: compilerDefaults];
      [self setupFontPreferences];
      [self setupTabPreferences];
      [self setupTerminalPreferences];
      [self setupConnectionPreferences];
      [self setupIssuePreferences];
      _editorColorWells = [NSMutableArray new];
      NSArray *labels = [NSArray
          arrayWithObjects: @"Editor background", @"Plain text", @"Keywords",
                           @"Strings", @"Comments", @"Numbers",
                           @"Preprocessor directives", @"Types", @"Symbols",
                           @"Constants", @"Insertion cursor", nil];
      NSUInteger i;
      for (i = 0; i < [labels count]; i++)
        {
          CGFloat y = 405 - i * 30;
          NSTextField *label = AUTORELEASE (
              [[NSTextField alloc] initWithFrame: NSMakeRect (20, y, 250, 24)]);
          [label setStringValue: [labels objectAtIndex: i]];
          [label setEditable: NO];
          [label setSelectable: NO];
          [label setBezeled: NO];
          [label setDrawsBackground: NO];
          [_colorPreferencesView addSubview: label];
          NSColorWell *well = AUTORELEASE (
              [[NSColorWell alloc] initWithFrame: NSMakeRect (290, y, 80, 26)]);
          [well setTag: i];
          [well setTarget: self];
          [well setAction: @selector (changeEditorColor:)];
          [well setContinuous: YES];
          [_colorPreferencesView addSubview: well];
          [_editorColorWells addObject: well];
        }
      NSTextField *hint = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 58, 350, 22)]);
      [hint setStringValue: @"Changes are saved and applied immediately."];
      [hint setEditable: NO];
      [hint setBezeled: NO];
      [hint setDrawsBackground: NO];
      [hint setFont: [NSFont systemFontOfSize: 12]];
      [_colorPreferencesView addSubview: hint];
      NSButton *reset = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
      [reset setTitle: @"Restore Defaults"];
      [reset setBezelStyle: NSRoundedBezelStyle];
      [reset setTarget: self];
      [reset setAction: @selector (resetEditorColors:)];
      [_colorPreferencesView addSubview: reset];
    }
  [self refreshEditorColorWells];
  [_buildtoolSourceCheckbox setState: [YCodePreferences buildtoolSourceEnabled]
                                         ? NSOnState
                                         : NSOffState];
  [_wordCompletionCheckbox setState: [YCodePreferences wordCompletionEnabled]
                                        ? NSOnState
                                        : NSOffState];
  [_matchingDelimitersCheckbox
      setState: [YCodePreferences highlightMatchingDelimiters] ? NSOnState
                                                              : NSOffState];
  [self refreshFontPreferences];
  [self refreshTerminalPreferences];
  [self refreshIssueColors];
  [_systemBrowserCheckbox
      setState: [YCodePreferences useSystemBrowser] ? NSOnState : NSOffState];
  [_fileWatchingCheckbox setState: [YCodePreferences fileWatchingEnabled]
                                      ? NSOnState
                                      : NSOffState];
  [_connectionColorWell setColor: [YCodePreferences connectionLineColor]];
  [_connectionWidthChoice
      selectItemAtIndex: [YCodePreferences connectionLineWidth] - 1];
  [_tabWidthChoice selectItemAtIndex: [YCodePreferences tabWidth] - 1];
  [_controlIndentChoice
      selectItemAtIndex: [YCodePreferences controlIndentWidth] - 1];
  [_spacesForTabs
      setState: [YCodePreferences useSpacesForTabs] ? NSOnState : NSOffState];
  [_projectIndentation setState: [YCodePreferences useProjectIndentation]
                                    ? NSOnState
                                    : NSOffState];
  [self refreshLanguageServerPreferences];
  [_columnGuideColorWell
      setColor: [YCodePreferences columnGuideColor]
                   ?: [[YCodeSyntaxHighlighter preferredColorForKey: @"text"]
                          colorWithAlphaComponent: 0.25]];
  [_columnGuideCheckbox
      setState: [YCodePreferences columnGuideEnabled] ? NSOnState : NSOffState];
  [_columnGuideField setIntegerValue: [YCodePreferences columnGuideColumn]];
  [_columnGuideField setEnabled: [YCodePreferences columnGuideEnabled]];
  [_showEditorRulers setState: [[NSUserDefaults standardUserDefaults]
                                  boolForKey: @"YCodeHideEditorRulers"]
                                  ? NSOffState
                                  : NSOnState];
  [self selectPreferenceGroup: nil];
  [_preferencesPanel makeKeyAndOrderFront: sender];
}

@end
