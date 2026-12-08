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

#ifndef _YCODEPREFERENCES_H_
#define _YCODEPREFERENCES_H_
#import <AppKit/AppKit.h>
extern NSString *YCodeTerminalPreferencesDidChangeNotification;
extern NSString *YCodeConnectionPreferencesDidChangeNotification;
extern NSString *YCodeFileWatchingPreferencesDidChangeNotification;
extern NSString *YCodeIssueColorsDidChangeNotification;
extern NSString *YCodeColumnGuideDidChangeNotification;
extern NSString *YCodeLanguageServerPreferencesDidChangeNotification;
@interface YCodePreferences : NSObject
/** Open buildtool.plist in Source instead of Form; disabled by default. */
+ (BOOL) buildtoolSourceEnabled;
+ (void) setBuildtoolSourceEnabled: (BOOL)enabled;
/** Optional clangd mode: automatic (default), disabled, or custom. */
+ (NSString *) languageServerMode;
+ (NSString *) languageServerPath;
+ (void) setLanguageServerMode: (NSString *)mode path: (NSString *)path;
/** Optional editor guide after the selected character column; defaults to off, 80. */
+ (BOOL) columnGuideEnabled;
+ (void) setColumnGuideEnabled: (BOOL)enabled;
+ (NSInteger) columnGuideColumn;
+ (void) setColumnGuideColumn: (NSInteger)column;
/** Custom guide color, or nil to use the editor text color at 25% opacity. */
+ (NSColor *) columnGuideColor;
+ (void) setColumnGuideColor: (NSColor *)color;
/** Severity colors for the Issues pane, independent of compiler ANSI colors. */
+ (NSColor *) issueColorForSeverity: (NSString *)severity;
+ (void) setIssueColor: (NSColor *)color forSeverity: (NSString *)severity;
+ (void) resetIssueColors;
/** Watch project folders and open files for external changes; enabled by default. */
+ (BOOL) fileWatchingEnabled;
+ (void) setFileWatchingEnabled: (BOOL)enabled;
/** Appearance of the model viewer's rectilinear connection overlay. */
+ (NSColor *) connectionLineColor;
+ (NSUInteger) connectionLineWidth;
+ (void) setConnectionLineColor: (NSColor *)color;
+ (void) setConnectionLineWidth: (NSUInteger)width;
/** Font names and point sizes are saved separately for each text pane. */
+ (NSArray *) fontPanes;
+ (NSFont *) fontForPane: (NSString *)pane;
+ (void) setFont: (NSFont *)font forPane: (NSString *)pane;
+ (void) resetFonts;
/** Terminal preferences apply to all project terminals, independently of editor fonts. */
+ (NSFont *) terminalFont;

+ (void) setTerminalFont: (NSFont *)font;
+ (NSColor *) terminalForegroundColor;
+ (NSColor *) terminalBackgroundColor;
+ (void) setTerminalForegroundColor: (NSColor *)foreground
                   backgroundColor: (NSColor *)background;
+ (NSColor *) terminalCursorColor;
+ (void) setTerminalCursorColor: (NSColor *)color;
/** Cursor shape: 0 program controlled, 1 block, 2 outline, 3 line, 4 underline. */
+ (NSInteger) terminalCursorShape;
+ (void) setTerminalCursorShape: (NSInteger)shape;
+ (NSUInteger) terminalScrollbackLines;
+ (void) setTerminalScrollbackLines: (NSUInteger)lines;
+ (BOOL) terminalAudibleBell;
+ (void) setTerminalAudibleBell: (BOOL)enabled;
+ (BOOL) terminalCursorBlink;
+ (void) setTerminalCursorBlink: (BOOL)enabled;
+ (void) resetTerminalPreferences;
/** Saved indentation defaults, used when project formatting does not override them. */
+ (BOOL) wordCompletionEnabled;
+ (void) setWordCompletionEnabled: (BOOL)enabled;
+ (BOOL) highlightMatchingDelimiters;
+ (void) setHighlightMatchingDelimiters: (BOOL)enabled;
+ (NSUInteger) tabWidth;
+ (NSUInteger) controlIndentWidth;
+ (void) setControlIndentWidth: (NSUInteger)width;
+ (BOOL) useSpacesForTabs;
+ (BOOL) useProjectIndentation;
+ (void) setTabWidth: (NSUInteger)width
             useSpaces: (BOOL)spaces
    useProjectSettings: (BOOL)project;

/** Change the base font while retaining ANSI bold and italic traits. */
+ (void) applyFont: (NSFont *)font toText: (NSMutableAttributedString *)text;
@end
#endif
