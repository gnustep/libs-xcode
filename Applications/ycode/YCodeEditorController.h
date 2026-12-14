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

#ifndef _YCODEEDITORCONTROLLER_H_
#define _YCODEEDITORCONTROLLER_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "YCodeLanguageServer.h"
#import "YCodeCodeBrowser.h"

/**
 * Posted by an editor controller when its current document or displayed
 * document state changes.
 */
extern NSString *const YCodeCurrentDocumentDidChangeNotification;

@class YCodeProject;
@class YCodeProjectReplace;
@class YCodeEditorDocument;

/** Editor tabs with close buttons and arrows for navigating overflowing tabs. */
@interface YCodeEditorTabView : NSTabView
{
  NSButton *_previousTabsButton;
  NSButton *_nextTabsButton;
  NSMutableArray *_visibleTabRects;
  NSUInteger _firstVisibleTab;
  NSUInteger _visibleTabEnd;
  BOOL _revealSelectedTab;
}

@end

/**
 * Manages editor tabs, file watching, find and replace, and optional
 * language-server navigation for one project.
 */
@interface YCodeEditorController
    : NSObject <NSTabViewDelegate, YCodeLanguageServerDelegate>
{
  BOOL _fileWatchingStopped;
  YCodeLanguageServer *_languageServer;
  YCodeProjectReplace *_renamePreview;
  NSDictionary *_compilerConfiguration;
  YCodeCodeBrowser *_codeBrowser;
  NSMutableDictionary *_codeDiagnostics;
  NSMutableArray *_definitionHistory;
  NSUInteger _definitionRequest;
  YCodeProject *_project;

  NSTabView *_tabView;
  NSMutableArray *_openDocuments;
  NSMutableDictionary *_documentTabs;
  NSMutableDictionary *_fileWatchers;
  NSMutableSet *_changedDirectories;

  YCodeEditorDocument *_currentDocument;

  // Editor settings
  NSFont *_editorFont;
  NSColor *_backgroundColor;
  NSColor *_textColor;
  BOOL _showLineNumbers;
  BOOL _syntaxHighlighting;
  NSPanel *_findPanel;
  NSTextField *_findField;
  NSTextField *_replaceField;
  NSTextField *_findStatus;
  NSButton *_findCaseSensitive;
  NSButton *_findWrap;
  NSMutableArray *_findButtons;
}

/* Project association */
/**
 * Returns the project associated with this controller.
 */
- (YCodeProject *) project;

/**
 * Sets the project associated with this controller.
 */
- (void) setProject: (YCodeProject *)project;

/* Tab view association */
/**
 * Returns the tab view used to display open editor documents.
 */
- (NSTabView *) tabView;

/**
 * Starts monitoring project files for changes made outside the editor.
 */
- (void) startWatchingFiles;

/**
 * Stops file monitoring and pending refresh work.
 */
- (void) stopWatchingFiles;

/**
 * Sets the tab view used to display open editor documents.
 */
- (void) setTabView: (NSTabView *)tabView;

/* Document management */
/**
 * Returns the currently open editor documents.
 */
- (NSArray *) openDocuments;

/**
 * Returns the active editor document, or nil when no tab is selected.
 */
- (YCodeEditorDocument *) currentDocument;

/**
 * Sets the active editor document.
 */
- (void) setCurrentDocument: (YCodeEditorDocument *)document;

/* File operations */
/**
 * Opens the requested file in an editor tab, returning whether it could be
 * opened.
 */
- (BOOL) openFile: (NSString *)filePath;

/**
 * Closes the file's editor tab after resolving unsaved changes; returns NO if
 * closing is cancelled.
 */
- (BOOL) closeFile: (NSString *)filePath;

/**
 * Prompts for modified editor documents and returns whether all tabs may be
 * closed.
 */
- (BOOL) canCloseFiles;

/**
 * Saves the active editor document and returns whether saving succeeded.
 */
- (BOOL) saveCurrentFile;

/**
 * Saves modified editor documents, returning NO if a save fails or is
 * cancelled.
 */
- (BOOL) saveAllFiles;

/* Document operations */
/**
 * Returns the open editor document for <var>filePath</var>, or nil if it is
 * not open.
 */
- (YCodeEditorDocument *) documentForFilePath: (NSString *)filePath;

/**
 * Returns the tab displaying <var>document</var>, or nil if it has no tab.
 */
- (NSTabViewItem *) tabForDocument: (YCodeEditorDocument *)document;

/* Editor settings */
/**
 * Returns the font applied to source editors.
 */
- (NSFont *) editorFont;

/**
 * Sets the font applied to source editors.
 */
- (void) setEditorFont: (NSFont *)font;

/**
 * Returns the background color of the editor.
 */
- (NSColor *) backgroundColor;

/**
 * Sets the background color of the editor.
 */
- (void) setBackgroundColor: (NSColor *)color;

/**
 * Returns the foreground color used for plain editor text.
 */
- (NSColor *) textColor;

/**
 * Sets the foreground color used for plain editor text.
 */
- (void) setTextColor: (NSColor *)color;

/**
 * Returns whether line-number rulers are enabled.
 */
- (BOOL) showLineNumbers;

/**
 * Sets whether line-number rulers are enabled.
 */
- (void) setShowLineNumbers: (BOOL)show;

/**
 * Returns whether syntax coloring is enabled.
 */
- (BOOL) syntaxHighlighting;

/**
 * Sets whether syntax coloring is enabled.
 */
- (void) setSyntaxHighlighting: (BOOL)highlighting;

/* Editor actions */
/**
 * Prompts for a source-file location and opens the new file in an editor.
 */
- (IBAction) newFile: (id)sender;

/**
 * Saves the active editor document.
 */
- (IBAction) saveFile: (id)sender;

/**
 * Closes the active editor tab after checking for unsaved changes.
 */
- (IBAction) closeCurrentFile: (id)sender;

/**
 * Shows the find controls for the current editor document.
 */
- (IBAction) findInFile: (id)sender;

/**
 * Shows the find-and-replace controls for the current editor document.
 */
- (IBAction) replaceInFile: (id)sender;

/** Optional semantic navigation; lexical editor features remain independent. */
- (void) showCodeInformation: (id)sender;

/**
 * Requests and displays symbols in the current source document.
 */
- (void) showDocumentSymbols: (id)sender;

/**
 * Requests and displays references to the symbol at the current selection.
 */
- (void) findReferences: (id)sender;

/**
 * Requests semantic completion candidates at the insertion point.
 */
- (void) completeCode: (id)sender;

/**
 * Opens a preview workflow for renaming the selected symbol.
 */
- (void) renameSymbol: (id)sender;

/**
 * Requests a semantic rename to <var>name</var>, retaining document snapshots
 * for validating the returned edits.
 */
- (void) requestSemanticRename: (NSString *)name
                    snapshots: (NSDictionary *)snapshots;

/**
 * Displays the language-server status for the current document.
 */
- (void) showCodeIntelligenceStatus: (id)sender;

/**
 * Displays language-server diagnostics for the current document.
 */
- (void) showCodeDiagnostics: (id)sender;

/**
 * Shows a searchable list of project files.
 */
- (void) quickOpenFile: (id)sender;

/**
 * Returns whether definition lookup is available for the current editor
 * selection.
 */
- (BOOL) canGoToDefinition;

/**
 * Returns whether a previous definition-navigation location is available.
 */
- (BOOL) canGoBack;

/**
 * Requests the definition at the selection and opens its source location.
 */
- (IBAction) goToDefinition: (id)sender;

/**
 * Restores the previous definition-navigation location.
 */
- (IBAction) goBack: (id)sender;

/**
 * Restarts the language server and synchronizes open documents.
 */
- (IBAction) restartCodeIntelligence: (id)sender;

/**
 * Selects the next occurrence using the current find-panel options.
 */
- (IBAction) findNext: (id)sender;

/**
 * Selects the previous occurrence using the current find-panel options.
 */
- (IBAction) findPrevious: (id)sender;

/**
 * Replaces the current match using the find panel's replacement text.
 */
- (IBAction) replaceMatch: (id)sender;

/**
 * Replaces the current match and selects the next match.
 */
- (IBAction) replaceAndFind: (id)sender;

/**
 * Replaces all matches in the current document using the find-panel options.
 */
- (IBAction) replaceAll: (id)sender;

/**
 * Closes the find panel.
 */
- (void) closeFindPanel;

@end

#endif // _YCODEEDITORCONTROLLER_H_
