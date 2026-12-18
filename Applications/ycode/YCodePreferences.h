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
/**
 * Posted after terminal appearance or behavior preferences change.
 */
extern NSString *YCodeTerminalPreferencesDidChangeNotification;

/**
 * Posted after model-viewer connection appearance preferences change.
 */
extern NSString *YCodeConnectionPreferencesDidChangeNotification;

/**
 * Posted when external file monitoring is enabled or disabled.
 */
extern NSString *YCodeFileWatchingPreferencesDidChangeNotification;

/**
 * Posted after diagnostic-severity colors change.
 */
extern NSString *YCodeIssueColorsDidChangeNotification;

/**
 * Posted after the editor column-guide preferences change.
 */
extern NSString *YCodeColumnGuideDidChangeNotification;

/**
 * Posted when the language-server mode or executable path changes.
 */
extern NSString *YCodeLanguageServerPreferencesDidChangeNotification;

/**
 * Central access to persistent editor, terminal, language-server, and
 * inspector preferences, including default values and change notifications.
 */
@interface YCodePreferences : NSObject
/** Use the operating system default browser for GSWeb runs; enabled by default. */
+ (BOOL) useSystemBrowser;

/** Saves whether GSWeb runs use the operating system default browser. */
+ (void) setUseSystemBrowser: (BOOL)enabled;

/** Open buildtool.plist in Source instead of Form; disabled by default. */
+ (BOOL) buildtoolSourceEnabled;

/**
 * Sets whether buildtool configurations open in Source mode.
 */
+ (void) setBuildtoolSourceEnabled: (BOOL)enabled;

/** Optional clangd mode: automatic (default), disabled, or custom. */
+ (NSString *) languageServerMode;

/**
 * Returns the saved custom language-server executable path.
 */
+ (NSString *) languageServerPath;

/**
 * Saves the automatic, disabled, or custom language-server mode and its
 * executable path, then notifies observers.
 */
+ (void) setLanguageServerMode: (NSString *)mode path: (NSString *)path;

/** Optional editor guide after the selected character column; defaults to off, 80. */
+ (BOOL) columnGuideEnabled;

/**
 * Sets whether the editor column guide is visible.
 */
+ (void) setColumnGuideEnabled: (BOOL)enabled;

/**
 * Returns the character column at which the editor guide is drawn.
 */
+ (NSInteger) columnGuideColumn;

/**
 * Sets the character column at which the editor guide is drawn.
 */
+ (void) setColumnGuideColumn: (NSInteger)column;

/** Custom guide color, or nil to use the editor text color at 25% opacity. */
+ (NSColor *) columnGuideColor;

/**
 * Sets the custom column-guide color; nil restores the automatic color.
 */
+ (void) setColumnGuideColor: (NSColor *)color;

/** Severity colors for the Issues pane, independent of compiler ANSI colors. */
+ (NSColor *) issueColorForSeverity: (NSString *)severity;

/**
 * Saves a color for the named diagnostic severity and notifies issue panes.
 */
+ (void) setIssueColor: (NSColor *)color forSeverity: (NSString *)severity;

/**
 * Restores the default diagnostic-severity colors and notifies observers.
 */
+ (void) resetIssueColors;

/** Watch project folders and open files for external changes; enabled by default. */
+ (BOOL) fileWatchingEnabled;

/**
 * Sets whether external file changes are monitored.
 */
+ (void) setFileWatchingEnabled: (BOOL)enabled;

/** Appearance of the model viewer's rectilinear connection overlay. */
+ (NSColor *) connectionLineColor;

/**
 * Returns the width of model-viewer connection lines.
 */
+ (NSUInteger) connectionLineWidth;

/**
 * Sets the color of model-viewer connection lines.
 */
+ (void) setConnectionLineColor: (NSColor *)color;

/**
 * Sets the width of model-viewer connection lines.
 */
+ (void) setConnectionLineWidth: (NSUInteger)width;

/**
 * Returns the names of panes with separately saved font names and point
 * sizes.
 */
+ (NSArray *) fontPanes;

/**
 * Returns the saved font for the named pane, falling back to its default.
 */
+ (NSFont *) fontForPane: (NSString *)pane;

/**
 * Saves the font name and size for the named pane and notifies font
 * observers.
 */
+ (void) setFont: (NSFont *)font forPane: (NSString *)pane;

/**
 * Restores the default fonts for all output and editor panes.
 */
+ (void) resetFonts;

/** Terminal preferences apply to all project terminals, independently of editor fonts. */
+ (NSFont *) terminalFont;

/**
 * Sets the font used by terminal views.
 */
+ (void) setTerminalFont: (NSFont *)font;

/**
 * Returns the default terminal text color.
 */
+ (NSColor *) terminalForegroundColor;

/**
 * Returns the default terminal background color.
 */
+ (NSColor *) terminalBackgroundColor;

/**
 * Saves the terminal foreground and background colors and notifies terminal
 * views.
 */
+ (void) setTerminalForegroundColor: (NSColor *)foreground
                   backgroundColor: (NSColor *)background;

/**
 * Returns the terminal cursor color.
 */
+ (NSColor *) terminalCursorColor;

/**
 * Sets the terminal cursor color.
 */
+ (void) setTerminalCursorColor: (NSColor *)color;

/** Cursor shape: 0 program controlled, 1 block, 2 outline, 3 line, 4 underline. */
+ (NSInteger) terminalCursorShape;

/**
 * Sets the cursor-shape preference described by +terminalCursorShape.
 */
+ (void) setTerminalCursorShape: (NSInteger)shape;

/**
 * Returns the maximum number of lines retained in terminal scrollback.
 */
+ (NSUInteger) terminalScrollbackLines;

/**
 * Sets the maximum number of lines retained in terminal scrollback.
 */
+ (void) setTerminalScrollbackLines: (NSUInteger)lines;

/**
 * Returns whether terminal bell requests produce a sound.
 */
+ (BOOL) terminalAudibleBell;

/**
 * Sets whether terminal bell requests produce a sound.
 */
+ (void) setTerminalAudibleBell: (BOOL)enabled;

/**
 * Returns whether terminal cursor blinking is enabled.
 */
+ (BOOL) terminalCursorBlink;

/**
 * Sets whether terminal cursor blinking is enabled.
 */
+ (void) setTerminalCursorBlink: (BOOL)enabled;

/**
 * Restores all terminal preferences to their defaults and notifies terminal
 * views.
 */
+ (void) resetTerminalPreferences;

/**
 * Returns whether lexical word completion is enabled.
 */
+ (BOOL) wordCompletionEnabled;

/**
 * Sets whether lexical word completion is enabled.
 */
+ (void) setWordCompletionEnabled: (BOOL)enabled;

/**
 * Returns whether matching source delimiters are highlighted.
 */
+ (BOOL) highlightMatchingDelimiters;

/**
 * Sets whether matching source delimiters are highlighted.
 */
+ (void) setHighlightMatchingDelimiters: (BOOL)enabled;

/**
 * Returns the tab width in character columns.
 */
+ (NSUInteger) tabWidth;

/**
 * Returns the default indentation width for control statements.
 */
+ (NSUInteger) controlIndentWidth;

/**
 * Sets the default indentation width for control statements.
 */
+ (void) setControlIndentWidth: (NSUInteger)width;

/**
 * Returns whether tab insertion uses spaces.
 */
+ (BOOL) useSpacesForTabs;

/**
 * Returns whether project-specific indentation takes precedence over user
 * defaults.
 */
+ (BOOL) useProjectIndentation;

/**
 * Saves the default tab width, space-versus-tab choice, and whether project
 * indentation settings take precedence.
 */
+ (void) setTabWidth: (NSUInteger)width
             useSpaces: (BOOL)spaces
    useProjectSettings: (BOOL)project;

/** Change the base font while retaining ANSI bold and italic traits. */
+ (void) applyFont: (NSFont *)font toText: (NSMutableAttributedString *)text;
@end
#endif
