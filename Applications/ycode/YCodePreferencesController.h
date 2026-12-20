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

#ifndef _YCodePreferencesController_h_
#define _YCodePreferencesController_h_

#import "AppController.h"

@interface YCodePreferencesController : NSObject
{
  AppController *_owner; /* Non-retained back reference. */
  NSPanel *_preferencesPanel;
  YCodeCompilerSettings *_compilerSettingsPanel;
  NSMutableArray *_editorColorWells;
  NSPopUpButton *_preferencesGroup;
  NSView *_colorPreferencesView;
  NSView *_editorPreferencesView;
  NSButton *_showEditorRulers;
  NSButton *_columnGuideCheckbox;
  NSTextField *_columnGuideField;
  NSColorWell *_columnGuideColorWell;
  NSButton *_matchingDelimitersCheckbox;
  NSButton *_wordCompletionCheckbox;
  NSButton *_buildtoolSourceCheckbox;
  NSPopUpButton *_languageServerMode;
  NSTextField *_languageServerPath;
  NSTextField *_languageServerStatus;
  NSButton *_fileWatchingCheckbox;
  NSView *_fontPreferencesView;
  NSView *_tabPreferencesView;
  NSView *_terminalPreferencesView;
  NSView *_connectionPreferencesView;
  NSView *_issuePreferencesView;
  NSView *_runPreferencesView;
  NSButton *_systemBrowserCheckbox;
  NSMutableArray *_issueColorWells;
  NSColorWell *_connectionColorWell;
  NSPopUpButton *_connectionWidthChoice;
  NSButton *_terminalFontChoice;
  NSPopUpButton *_terminalCursorShapeChoice;
  NSColorWell *_terminalCursorWell;
  NSPopUpButton *_terminalScrollbackChoice;
  NSColorWell *_terminalForegroundWell;
  NSColorWell *_terminalBackgroundWell;
  NSButton *_terminalBellCheckbox;
  NSButton *_terminalBlinkCheckbox;
  NSPopUpButton *_tabWidthChoice;
  NSPopUpButton *_controlIndentChoice;
  NSButton *_spacesForTabs;
  NSButton *_projectIndentation;
  NSMutableArray *_fontChoices;
}

- (id) initWithOwner: (AppController *)owner;
- (void) refreshEditorColorWells;
- (void) changeEditorColor: (NSColorWell *)sender;
- (void) resetEditorColors: (id)sender;
- (void) changeFileWatching: (id)sender;
- (void) changeTabPreferences: (id)sender;
- (void) setupTabPreferences;
- (void) refreshTerminalPreferences;
- (void) changeTerminalPreferences: (id)sender;
- (void) resetTerminalPreferences: (id)sender;
- (void) setupTerminalPreferences;
- (void) refreshIssueColors;
- (void) changeIssueColor: (id)sender;
- (void) resetIssueColors: (id)sender;
- (void) setupIssuePreferences;
- (void) changeConnectionPreferences: (id)sender;
- (void) setupConnectionPreferences;
- (void) changeSystemBrowser: (id)sender;
- (void) selectPreferenceGroup: (id)sender;
- (void) showProjectCompilerSettings: (id)sender;
- (void) showCompilerDefaults: (id)sender;
- (void) refreshLanguageServerPreferences;
- (void) changeLanguageServerPreferences: (id)sender;
- (void) changeBuildtoolSource: (NSButton *)sender;
- (void) changeWordCompletion: (NSButton *)sender;
- (void) changeMatchingDelimiters: (NSButton *)sender;
- (void) changeColumnGuideColor: (NSColorWell *)sender;
- (void) changeColumnGuide: (id)sender;
- (void) changeEditorRulers: (NSButton *)sender;
- (void) refreshFontPreferences;
- (void) chooseTerminalFont: (NSButton *)sender;
- (void) choosePreferenceFont: (NSButton *)sender;
- (void) resetPreferenceFonts: (id)sender;
- (void) setupFontPreferences;
- (void) showPrefPanel: (id)sender;
@end
#endif
