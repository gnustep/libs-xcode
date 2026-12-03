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

/**
 * Project association
 */
- (YCodeProject *) project;
- (void) setProject: (YCodeProject *)project;

/**
 * Tab view association
 */
- (NSTabView *) tabView;
- (void) startWatchingFiles;
- (void) stopWatchingFiles;
- (void) setTabView: (NSTabView *)tabView;

/**
 * Document management
 */
- (NSArray *) openDocuments;
- (YCodeEditorDocument *) currentDocument;
- (void) setCurrentDocument: (YCodeEditorDocument *)document;

/**
 * File operations
 */
- (BOOL) openFile: (NSString *)filePath;
- (BOOL) closeFile: (NSString *)filePath;
- (BOOL) canCloseFiles;
- (BOOL) saveCurrentFile;
- (BOOL) saveAllFiles;

/**
 * Document operations
 */
- (YCodeEditorDocument *) documentForFilePath: (NSString *)filePath;
- (NSTabViewItem *) tabForDocument: (YCodeEditorDocument *)document;

/**
 * Editor settings
 */
- (NSFont *) editorFont;
- (void) setEditorFont: (NSFont *)font;
- (NSColor *) backgroundColor;
- (void) setBackgroundColor: (NSColor *)color;
- (NSColor *) textColor;
- (void) setTextColor: (NSColor *)color;
- (BOOL) showLineNumbers;
- (void) setShowLineNumbers: (BOOL)show;
- (BOOL) syntaxHighlighting;
- (void) setSyntaxHighlighting: (BOOL)highlighting;

/**
 * Editor actions
 */
- (IBAction) newFile: (id)sender;
- (IBAction) saveFile: (id)sender;
- (IBAction) closeCurrentFile: (id)sender;
- (IBAction) findInFile: (id)sender;
- (IBAction) replaceInFile: (id)sender;
/** Optional semantic navigation; lexical editor features remain independent. */
- (void) showCodeInformation: (id)sender;
- (void) showDocumentSymbols: (id)sender;
- (void) findReferences: (id)sender;
- (void) completeCode: (id)sender;
- (void) renameSymbol: (id)sender;
- (void) requestSemanticRename: (NSString *)name
                    snapshots: (NSDictionary *)snapshots;
- (void) showCodeIntelligenceStatus: (id)sender;
- (void) showCodeDiagnostics: (id)sender;
- (void) quickOpenFile: (id)sender;
- (BOOL) canGoToDefinition;
- (BOOL) canGoBack;
- (IBAction) goToDefinition: (id)sender;
- (IBAction) goBack: (id)sender;
- (IBAction) restartCodeIntelligence: (id)sender;
- (IBAction) findNext: (id)sender;
- (IBAction) findPrevious: (id)sender;
- (IBAction) replaceMatch: (id)sender;
- (IBAction) replaceAndFind: (id)sender;
- (IBAction) replaceAll: (id)sender;
- (void) closeFindPanel;

@end

#endif // _YCODEEDITORCONTROLLER_H_
