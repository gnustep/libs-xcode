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

#ifndef _YCodeCodeIntelligenceController_h_
#define _YCodeCodeIntelligenceController_h_

#import "YCodeEditorController.h"

@interface YCodeCodeIntelligenceController
    : NSObject <YCodeLanguageServerDelegate>
{
  YCodeEditorController *_owner; /* Non-retained back reference. */
  YCodeLanguageServer *_languageServer;
  YCodeProjectReplace *_renamePreview;
  NSDictionary *_compilerConfiguration;
  YCodeCodeBrowser *_codeBrowser;
  NSMutableDictionary *_codeDiagnostics;
  NSMutableArray *_definitionHistory;
  NSUInteger _definitionRequest;
}

- (id) initWithOwner: (YCodeEditorController *)owner;
- (BOOL) canGoToDefinition;
- (BOOL) canGoBack;
- (IBAction) restartCodeIntelligence: (id)sender;
- (void) synchronizeLanguageServer;
- (void) languageServerTextChanged: (NSNotification *)notification;
- (void) compilationDatabaseChanged: (NSNotification *)notification;
- (void) compilerSettingsChanged: (NSNotification *)notification;
- (BOOL) ensureLanguageServer;
- (void) startCodeIntelligence;
- (void) requestCodeMethod: (NSString *)method;
- (void) requestCodeMethod: (NSString *)method
             extraContext: (NSDictionary *)extra;
- (IBAction) goToDefinition: (id)sender;
- (void) showCodeInformation: (id)sender;
- (void) showDocumentSymbols: (id)sender;
- (void) findReferences: (id)sender;
- (void) renameSymbol: (id)sender;
- (void) requestSemanticRename: (NSString *)name
                    snapshots: (NSDictionary *)snapshots;
- (void) showCodeIntelligenceStatus: (id)sender;
- (void) completeCode: (id)sender;
- (void) languageServer: (YCodeLanguageServer *)server
    receivedDefinition: (id)result
               context: (id)context
                 error: (NSString *)error;
- (IBAction) goBack: (id)sender;
- (YCodeCodeBrowser *) codeBrowser;
- (void) quickOpenFile: (id)sender;
- (void) appendSymbols: (NSArray *)symbols
                 path: (NSString *)path
               prefix: (NSString *)prefix
              toItems: (NSMutableArray *)items;
- (void) showSemanticResult: (id)result context: (NSDictionary *)context;
- (void) activateCodeItem: (NSDictionary *)item;
- (void) clearCodeDiagnosticsForDocument: (YCodeEditorDocument *)document;
- (void) languageServer: (YCodeLanguageServer *)server
           diagnostics: (NSArray *)diagnostics
               forPath: (NSString *)path
                  text: (NSString *)text;
- (void) refreshCodeDiagnostics;
- (void) showCodeDiagnostics: (id)sender;
- (void) resetHistory;
- (void) invalidateDefinition;
- (void) savedPath: (NSString *)path;
- (void) closePath: (NSString *)path;
- (void) scheduleForDocument: (YCodeEditorDocument *)document;
- (void) stop;
@end
#endif
