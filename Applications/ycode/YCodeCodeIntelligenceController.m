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

#import "YCodeCodeIntelligenceController.h"
#import "YCodeLanguage.h"
#import "YCodeProjectReplace.h"
#import "YCodeCompilerSettings.h"
#import "YCodeBuildSystem.h"
#import "YCodeProject.h"
#import "YCodePreferences.h"

@interface YCodeEditorController (Monitoring)
- (BOOL) fileWatchingStopped;
@end

@implementation YCodeCodeIntelligenceController

- (id) initWithOwner: (YCodeEditorController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
      _definitionHistory = [NSMutableArray new];
      _codeDiagnostics = [NSMutableDictionary new];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (languageServerTextChanged:)
                 name: NSTextStorageDidProcessEditingNotification
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (restartCodeIntelligence:)
                 name: YCodeLanguageServerPreferencesDidChangeNotification
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (compilationDatabaseChanged:)
                 name: @"YCodeCompilationDatabaseChanged"
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (compilerSettingsChanged:)
                 name: YCodeCompilerSettingsDidChangeNotification
               object: nil];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [_renamePreview close];
  RELEASE (_renamePreview);
  [_languageServer stop];
  DESTROY (_languageServer);
  [YCodeCompilerSettings removePreparedConfiguration: _compilerConfiguration];
  DESTROY (_compilerConfiguration);
  DESTROY (_codeBrowser);
  RELEASE (_codeDiagnostics);
  RELEASE (_definitionHistory);
  [super dealloc];
}

- (BOOL) canGoToDefinition
{
  return [[_owner currentDocument] textView] &&
         [YCodeLanguageServer
             executablePathForPath: [[_owner currentDocument] filePath]]
         && [YCodeLanguageServer
             languageIDForPath: [[_owner currentDocument] filePath]];
}

- (BOOL) canGoBack
{
  return [_definitionHistory count] > 0;
}

- (IBAction) restartCodeIntelligence: (id)sender
{
  [_codeBrowser close];
  _definitionRequest++;
  [NSObject
      cancelPreviousPerformRequestsWithTarget: self
                                     selector: @selector (startCodeIntelligence)
                                       object: nil];
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (synchronizeLanguageServer)
                                             object: nil];
  [_languageServer stop];
  DESTROY (_languageServer);
  [YCodeCompilerSettings removePreparedConfiguration: _compilerConfiguration];
  DESTROY (_compilerConfiguration);
  NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]))
    [self clearCodeDiagnosticsForDocument: document];
  if ([_owner project])
    [self performSelector: @selector (startCodeIntelligence)
               withObject: nil
               afterDelay: 0.4];
}

- (void) synchronizeLanguageServer
{
  if (![_languageServer isRunning])
    return;
  NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]))
    if ([document textView])
      [_languageServer synchronizePath: [document filePath]
                                  text: [document content]];
}

- (void) languageServerTextChanged: (NSNotification *)notification
{
  if (![_languageServer isRunning]
      || !([[notification object] editedMask] & NSTextStorageEditedCharacters))
    return;
  NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]))
    if ([[document textView] textStorage] == [notification object])
      {
        /* Layout managers have not adjusted temporary ranges until this
           text-storage notification returns. Clear them on the next turn. */
        if ([document filePath])
          [_codeDiagnostics removeObjectForKey: [document filePath]];
        [NSObject
            cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (clearCodeDiagnosticsForDocument:)
                                             object: document];
        [self performSelector: @selector (clearCodeDiagnosticsForDocument:)
                   withObject: document
                   afterDelay: 0];
        [NSObject cancelPreviousPerformRequestsWithTarget: self
                                                 selector: @selector
                                                 (synchronizeLanguageServer)
                                                   object: nil];
        [self performSelector: @selector (synchronizeLanguageServer)
                   withObject: nil
                   afterDelay: 0.15];
        return;
      }
}

- (void) compilationDatabaseChanged: (NSNotification *)notification
{
  if ([notification object] == [[_owner project] buildSystem])
    [self restartCodeIntelligence: nil];
}

- (void) compilerSettingsChanged: (NSNotification *)notification
{
  if (![notification object] ||
      [[YCodeCompilerSettings defaultsKeyForProject: [notification object]]
          isEqual: [YCodeCompilerSettings
                      defaultsKeyForProject: [_owner project]]])
    [self restartCodeIntelligence: nil];
}

- (BOOL) ensureLanguageServer
{
  if (![self canGoToDefinition])
    return NO;
  NSDictionary *configuration = [[[YCodeLanguageRegistry sharedRegistry]
      languageForFile: [[_owner currentDocument] filePath]]
      languageServerConfiguration];
  if (!_languageServer)
    _languageServer = [[YCodeLanguageServer alloc] initWithDelegate: self];
  if (![_languageServer acceptsPath: [[_owner currentDocument] filePath]])
    {
      NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
      YCodeEditorDocument *document;
      while ((document = [documents nextObject]))
        [self clearCodeDiagnosticsForDocument: document];
    }
  [_languageServer setServerConfiguration: configuration];
  if (![_languageServer isRunning])
    {
      [YCodeCompilerSettings
          removePreparedConfiguration: _compilerConfiguration];
      if ([[configuration objectForKey: @"Command"] isEqual: @"clangd"])
        {
          ASSIGN (_compilerConfiguration,
                  [YCodeCompilerSettings
                      prepareConfiguration:
                          [YCodeCompilerSettings
                              configurationForProject: [_owner project]
                                           sourcePath: [[_owner currentDocument]
                                                          filePath]]]);
          if ([_compilerConfiguration objectForKey: @"error"])
            return NO;
          [_languageServer
              setCompilationDatabaseDirectory: [_compilerConfiguration
                                                  objectForKey: @"directory"]];
          NSMutableArray *flags = [NSMutableArray
              arrayWithObject:
                  [@"-working-directory="
                      stringByAppendingString: [_compilerConfiguration
                                                  objectForKey: @"root"]]];
          [flags addObjectsFromArray: [_compilerConfiguration
                                         objectForKey: @"flags"]];
          [_languageServer setFallbackFlags: flags];
        }
      else
        {
          DESTROY (_compilerConfiguration);
          [_languageServer setCompilationDatabaseDirectory: nil];
          [_languageServer setFallbackFlags: nil];
        }
      NSString *directory = [_compilerConfiguration objectForKey: @"root"];
      if (![directory length])
        directory = [[_owner project] projectDirectoryPath];
      if (![directory length])
        directory = [[[_owner currentDocument] filePath]
            stringByDeletingLastPathComponent];
      if (![_languageServer startInDirectory: directory])
        return NO;
    }
  [self synchronizeLanguageServer];
  return YES;
}

- (void) startCodeIntelligence
{
  if ([_owner project] && ![_owner fileWatchingStopped])
    [self ensureLanguageServer];
}

- (void) requestCodeMethod: (NSString *)method
{
  [self requestCodeMethod: method extraContext: nil];
}

- (void) requestCodeMethod: (NSString *)method extraContext: (NSDictionary *)extra
{
  if (![self ensureLanguageServer])
    {
      if ([method isEqual: @"textDocument/rename"])
        {
          [_renamePreview
              showRenameError:
                  [_compilerConfiguration objectForKey: @"error"]
                      ?: @"The language server is unavailable. Check Code Intelligence Status or restart the server."];
          return;
        }
      if ([_compilerConfiguration objectForKey: @"error"])
        NSRunAlertPanel (@"Code Intelligence Settings", @"%@", @"OK", nil, nil,
                         [_compilerConfiguration objectForKey: @"error"]);
      else
        NSBeep ();
      return;
    }
  NSDictionary *context = [NSDictionary
      dictionaryWithObjectsAndKeys:
          [[_owner currentDocument] filePath], @"path", method, @"method",
          [NSNumber numberWithUnsignedInteger: [[_owner currentDocument]
                                                  selectedRange]
                                                  .location],
          @"offset", [[[[_owner currentDocument] content] copy] autorelease],
          @"text", [NSNumber numberWithUnsignedInteger: ++_definitionRequest],
          @"request", nil];
  NSMutableDictionary *requestContext =
      [NSMutableDictionary dictionaryWithDictionary: context];
  if (extra)
    [requestContext addEntriesFromDictionary: extra];
  [requestContext setObject: [_languageServer documentVersions]
                     forKey: @"versions"];
  [_languageServer
      requestMethod: method
               path: [[_owner currentDocument] filePath]
             offset: [[_owner currentDocument] selectedRange].location
            context: requestContext];
}

- (IBAction) goToDefinition: (id)sender
{
  [self requestCodeMethod: @"textDocument/definition"];
}

- (void) showCodeInformation: (id)sender
{
  [self requestCodeMethod: @"textDocument/hover"];
}

- (void) showDocumentSymbols: (id)sender
{
  [self requestCodeMethod: @"textDocument/documentSymbol"];
}

- (void) findReferences: (id)sender
{
  [self requestCodeMethod: @"textDocument/references"];
}

- (void) renameSymbol: (id)sender
{
  if (![self canGoToDefinition])
    return;
  if (!_renamePreview)
    {
      NSArray *windows = [[_owner project] windowControllers];
      if (![windows count])
        return;
      _renamePreview = [[YCodeProjectReplace alloc]
          initWithWindowController: [windows objectAtIndex: 0]];
    }
  [_renamePreview showRenameForEditor: _owner];
}

- (void) requestSemanticRename: (NSString *)name
                    snapshots: (NSDictionary *)snapshots
{
  [self requestCodeMethod: @"textDocument/rename"
             extraContext: [NSDictionary
                              dictionaryWithObjectsAndKeys: name, @"newName",
                                                           snapshots,
                                                           @"snapshots", nil]];
}

- (void) showCodeIntelligenceStatus: (id)sender
{
  [self ensureLanguageServer];
  NSString *detail = [NSString
      stringWithFormat:
          @"%@\nExecutable: %@\nCompilation database: %@\n%@\nExtra flags: %@",
          [_languageServer
              statusDescriptionForPath: [[_owner currentDocument] filePath]]
              ?: @"Code intelligence is unavailable for this file.",
          [YCodeLanguageServer
              executablePathForPath: [[_owner currentDocument] filePath]]
              ?: @"Not found or disabled",
          [_compilerConfiguration objectForKey: @"directory"]
              ?: @"Automatic / fallback flags",
          [_compilerConfiguration objectForKey: @"error"] ?: @"",
          [[_compilerConfiguration objectForKey: @"flags"]
              componentsJoinedByString: @" "]
              ?: @""];
  [[self codeBrowser]
      showItems: [NSArray
                    arrayWithObject: [NSDictionary
                                        dictionaryWithObjectsAndKeys:
                                            @"Code Intelligence Status",
                                            @"title", detail, @"detail", nil]]
          title: @"Code Intelligence Status"];
}

- (void) completeCode: (id)sender
{
  if ([self canGoToDefinition])
    [self requestCodeMethod: @"textDocument/completion"];
  else
    [[[_owner currentDocument] textView] complete: sender];
}

- (void) languageServer: (YCodeLanguageServer *)server
    receivedDefinition: (id)result
               context: (id)context
                 error: (NSString *)error
{
  /* Never let a delayed reply move a caret the user has since moved or edited. */
  if (server != _languageServer ||
      [[context objectForKey: @"request"] unsignedIntegerValue]
          != _definitionRequest
      || ![[[_owner currentDocument] filePath]
          isEqual: [context objectForKey: @"path"]]
      || [[_owner currentDocument] selectedRange].location !=
             [[context objectForKey: @"offset"] unsignedIntegerValue]
      || ![[[_owner currentDocument] content]
          isEqual: [context objectForKey: @"text"]])
    return;
  if ([[context objectForKey: @"method"] isEqual: @"textDocument/rename"])
    {
      if (![_renamePreview
              acceptsRenameNamed: [context objectForKey: @"newName"]])
        return;
      if (error)
        {
          [_renamePreview showRenameError: error];
          return;
        }
    }
  if (error)
    {
      NSRunAlertPanel (@"Code Intelligence", @"%@", @"OK", nil, nil, error);
      return;
    }
  NSString *method = [context objectForKey: @"method"];
  if ([method isEqual: @"textDocument/rename"])
    {
      if (![_renamePreview
              acceptsRenameNamed: [context objectForKey: @"newName"]])
        return;
      [_renamePreview showWorkspaceEdit: result
                              snapshots: [context objectForKey: @"snapshots"]
                               versions: [context objectForKey: @"versions"]];
      return;
    }
  if (method && ![method isEqual: @"textDocument/definition"])
    {
      [self showSemanticResult: result context: context];
      return;
    }
  if ([result isKindOfClass: [NSArray class]])
    result = [result count] ? [result objectAtIndex: 0] : nil;
  if (![result isKindOfClass: [NSDictionary class]])
    {
      NSRunAlertPanel (
          @"Go to Definition", @"%@", @"OK", nil, nil,
          [YCodeCompilerSettings
              noDefinitionMessageForConfiguration: _compilerConfiguration]);
      return;
    }
  id uri = [result objectForKey: @"uri"] ?: [result objectForKey: @"targetUri"];
  NSURL *url =
      [uri isKindOfClass: [NSString class]] ? [NSURL URLWithString: uri] : nil;
  id range = [result objectForKey: @"range"]
                 ?: [result objectForKey: @"targetSelectionRange"];
  if (![url isFileURL] || ![range isKindOfClass: [NSDictionary class]])
    return;
  NSString *path = [url path];
  YCodeEditorDocument *target = [_owner documentForFilePath: path];
  NSString *text
      = target ? [target content]
               : [NSString stringWithContentsOfFile: path
                                           encoding: NSUTF8StringEncoding
                                              error: NULL];
  NSUInteger offset = text
                          ? [YCodeLanguageServer
                                offsetForPosition: [range objectForKey: @"start"]
                                           inText: text]
                          : NSNotFound;
  if (offset == NSNotFound || ![_owner openFile: path])
    {
      NSRunAlertPanel (@"Go to Definition",
                       @"Unable to open the definition location.", @"OK", nil,
                       nil);
      return;
    }
  [_definitionHistory
      addObject: [NSDictionary
                    dictionaryWithObjectsAndKeys: [context
                                                     objectForKey: @"path"],
                                                 @"path",
                                                 [context
                                                     objectForKey: @"offset"],
                                                 @"offset", nil]];
  if ([_definitionHistory count] > 100)
    [_definitionHistory removeObjectAtIndex: 0];
  [[_owner currentDocument]
      setSelectedRange: NSMakeRange (MIN (offset, [[[_owner currentDocument]
                                                     content] length]),
                                    0)];
  [[[[_owner currentDocument] textView] window]
      makeFirstResponder: [[_owner currentDocument] textView]];
}

- (IBAction) goBack: (id)sender
{
  NSDictionary *location =
      [[[_definitionHistory lastObject] retain] autorelease];
  if (!location)
    return;
  _definitionRequest++;
  if ([_owner openFile: [location objectForKey: @"path"]])
    {
      NSUInteger offset
          = MIN ([[location objectForKey: @"offset"] unsignedIntegerValue],
                 [[[_owner currentDocument] content] length]);
      [[_owner currentDocument] setSelectedRange: NSMakeRange (offset, 0)];
      [[[[_owner currentDocument] textView] window]
          makeFirstResponder: [[_owner currentDocument] textView]];
      [_definitionHistory removeLastObject];
    }
  else
    NSRunAlertPanel (@"Go Back",
                     @"The previous source file is no longer available.",
                     @"OK", nil, nil);
}

- (YCodeCodeBrowser *) codeBrowser
{
  if (!_codeBrowser)
    _codeBrowser = [[YCodeCodeBrowser alloc] initWithTarget: self];
  return _codeBrowser;
}

- (void) quickOpenFile: (id)sender
{
  NSMutableArray *items = [NSMutableArray array];
  NSEnumerator *entries =
      [[[_owner project] projectFileEntries] objectEnumerator];
  NSDictionary *entry;
  while ((entry = [entries nextObject]))
    {
      NSString *path = [entry objectForKey: @"path"];
      if ([path length])
        [items addObject: [NSDictionary
                             dictionaryWithObjectsAndKeys: path, @"path", path,
                                                          @"title", nil]];
    }
  [[self codeBrowser] showItems: items title: @"Open File Quickly"];
}

- (void) appendSymbols: (NSArray *)symbols
                 path: (NSString *)path
               prefix: (NSString *)prefix
              toItems: (NSMutableArray *)items
{
  NSEnumerator *enumerator = [symbols objectEnumerator];
  NSDictionary *symbol;
  while ((symbol = [enumerator nextObject]))
    {
      if (![symbol isKindOfClass: [NSDictionary class]])
        continue;
      NSString *name = [symbol objectForKey: @"name"];
      if (![name isKindOfClass: [NSString class]])
        continue;
      NSString *title = [prefix stringByAppendingString: name];
      id location = [symbol objectForKey: @"location"];
      id range = [symbol objectForKey: @"selectionRange"]
                     ?: [symbol objectForKey: @"range"];
      NSString *target = path;
      if ([location isKindOfClass: [NSDictionary class]])
        {
          id uri = [location objectForKey: @"uri"];
          NSURL *url = [uri isKindOfClass: [NSString class]]
                           ? [NSURL URLWithString: uri]
                           : nil;
          if ([url isFileURL])
            target = [url path];
          range = [location objectForKey: @"range"];
        }
      if ([range isKindOfClass: [NSDictionary class]] &&
          [[range objectForKey: @"start"] isKindOfClass: [NSDictionary class]])
        [items addObject: [NSDictionary
                             dictionaryWithObjectsAndKeys:
                                 title, @"title", target, @"path",
                                 [range objectForKey: @"start"], @"position",
                                 [symbol objectForKey: @"detail"] ?: title,
                                 @"detail", nil]];
      if ([[symbol objectForKey: @"children"] isKindOfClass: [NSArray class]])
        [self appendSymbols: [symbol objectForKey: @"children"]
                       path: target
                     prefix: [title stringByAppendingString: @" › "]
                    toItems: items];
    }
}

- (void) showSemanticResult: (id)result context: (NSDictionary *)context
{
  NSString *method = [context objectForKey: @"method"];
  NSMutableArray *items = [NSMutableArray array];
  NSString *title = @"Code Information";
  if ([method isEqual: @"textDocument/hover"])
    {
      id contents = [result isKindOfClass: [NSDictionary class]]
                        ? [result objectForKey: @"contents"]
                        : nil;
      NSArray *parts = [contents isKindOfClass: [NSArray class]] ? contents
                       : contents && contents != [NSNull null]
                           ? [NSArray arrayWithObject: contents]
                           : [NSArray array];
      NSMutableArray *text = [NSMutableArray array];
      NSEnumerator *enumerator = [parts objectEnumerator];
      id part;
      while ((part = [enumerator nextObject]))
        {
          id value = [part isKindOfClass: [NSDictionary class]]
                         ? [part objectForKey: @"value"]
                         : part;
          if ([value isKindOfClass: [NSString class]])
            [text addObject: value];
        }
      NSString *detail = [text componentsJoinedByString: @"\n\n"];
      if ([detail length])
        [items addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                                           @"Type and documentation", @"title",
                                           detail, @"detail", nil]];
    }
  else if ([method isEqual: @"textDocument/documentSymbol"])
    {
      title = @"Document Symbols";
      if ([result isKindOfClass: [NSArray class]])
        [self appendSymbols: result
                       path: [context objectForKey: @"path"]
                     prefix: @""
                    toItems: items];
    }
  else if ([method isEqual: @"textDocument/references"])
    {
      title = @"References";
      NSEnumerator *enumerator = [result isKindOfClass: [NSArray class]]
                                     ? [result objectEnumerator]
                                     : nil;
      NSDictionary *location;
      while ((location = [enumerator nextObject]))
        {
          if (![location isKindOfClass: [NSDictionary class]])
            continue;
          id uri = [location objectForKey: @"uri"],
             range = [location objectForKey: @"range"];
          NSURL *url = [uri isKindOfClass: [NSString class]]
                           ? [NSURL URLWithString: uri]
                           : nil;
          id position = [range isKindOfClass: [NSDictionary class]]
                            ? [range objectForKey: @"start"]
                            : nil;
          if ([url isFileURL] && [position isKindOfClass: [NSDictionary class]])
            [items
                addObject: [NSDictionary
                              dictionaryWithObjectsAndKeys:
                                  [url path], @"path", position, @"position",
                                  [NSString stringWithFormat:
                                                @"%@:%lu", [url path],
                                                (unsigned long)[[position
                                                    objectForKey: @"line"]
                                                    unsignedIntegerValue]
                                                    + 1],
                                  @"title", nil]];
        }
    }
  else if ([method isEqual: @"textDocument/completion"])
    {
      title = @"Code Completion";
      id candidates = [result isKindOfClass: [NSDictionary class]]
                          ? [result objectForKey: @"items"]
                          : result;
      NSEnumerator *enumerator = [candidates isKindOfClass: [NSArray class]]
                                     ? [candidates objectEnumerator]
                                     : nil;
      NSDictionary *candidate;
      while ((candidate = [enumerator nextObject]))
        {
          if (![candidate isKindOfClass: [NSDictionary class]])
            continue;
          if ([[candidate objectForKey: @"insertTextFormat"] integerValue] == 2)
            {
              id edit = [candidate objectForKey: @"textEdit"];
              NSString *snippet = [edit isKindOfClass: [NSDictionary class]]
                                      ? [edit objectForKey: @"newText"]
                                      : [candidate objectForKey: @"insertText"];
              if (![YCodeLanguageServer textForSnippet: snippet selection: NULL])
                continue;
            }
          NSString *label = [candidate objectForKey: @"label"];
          if (![label isKindOfClass: [NSString class]])
            continue;
          [items addObject: [NSDictionary
                               dictionaryWithObjectsAndKeys:
                                   label, @"title",
                                   [candidate objectForKey: @"detail"] ?: label,
                                   @"detail", candidate, @"completion",
                                   context, @"context", nil]];
        }
      if (![items count])
        {
          [[[_owner currentDocument] textView] complete: nil];
          return;
        }
    }
  [[self codeBrowser] showItems: items title: title];
}

- (void) activateCodeItem: (NSDictionary *)item
{
  NSDictionary *completion = [item objectForKey: @"completion"];
  if (completion)
    {
      NSDictionary *context = [item objectForKey: @"context"];
      NSTextView *view = [[_owner currentDocument] textView];
      if (![[[_owner currentDocument] filePath]
              isEqual: [context objectForKey: @"path"]]
          || ![[view string] isEqual: [context objectForKey: @"text"]] ||
          [view selectedRange].location !=
              [[context objectForKey: @"offset"] unsignedIntegerValue])
        {
          [_codeBrowser close];
          return;
        }
      NSRange replacement = [view rangeForUserCompletion];
      if (replacement.location == NSNotFound)
        replacement = [view selectedRange];
      id edit = [completion objectForKey: @"textEdit"];
      NSString *text = [completion objectForKey: @"insertText"]
                           ?: [completion objectForKey: @"label"];
      if ([edit isKindOfClass: [NSDictionary class]])
        {
          id range =
              [edit objectForKey: @"range"] ?: [edit objectForKey: @"replace"];
          if (![range isKindOfClass: [NSDictionary class]])
            return;
          NSUInteger start = [YCodeLanguageServer
              offsetForPosition: [range objectForKey: @"start"]
                         inText: [view string]];
          NSUInteger end = [YCodeLanguageServer
              offsetForPosition: [range objectForKey: @"end"]
                         inText: [view string]];
          if (start == NSNotFound || end == NSNotFound || end < start)
            return;
          replacement = NSMakeRange (start, end - start);
          text = [edit objectForKey: @"newText"];
        }
      if (![text isKindOfClass: [NSString class]])
        return;
      NSRange selection = NSMakeRange ([text length], 0);
      if ([[completion objectForKey: @"insertTextFormat"] integerValue] == 2)
        {
          text = [YCodeLanguageServer textForSnippet: text
                                           selection: &selection];
          if (!text)
            return;
        }
      selection.location += replacement.location;
      id additional = [completion objectForKey: @"additionalTextEdits"];
      if (additional && ![additional isKindOfClass: [NSArray class]])
        return;
      if ([additional count])
        {
          NSString *path = [[_owner currentDocument] filePath];
          NSMutableArray *edits = [NSMutableArray arrayWithArray: additional];
          [edits
              addObject: [NSDictionary
                            dictionaryWithObjectsAndKeys:
                                text, @"newText",
                                [NSDictionary
                                    dictionaryWithObjectsAndKeys:
                                        [YCodeLanguageServer
                                            positionForOffset: replacement
                                                                  .location
                                                       inText: [view string]],
                                        @"start",
                                        [YCodeLanguageServer
                                            positionForOffset: NSMaxRange (
                                                                  replacement)
                                                       inText: [view string]],
                                        @"end", nil],
                                @"range", nil]];
          NSArray *changes = [YCodeProjectReplace
              changesForWorkspaceEdit:
                  [NSDictionary
                      dictionaryWithObject:
                          [NSDictionary
                              dictionaryWithObject: edits
                                            forKey: [[NSURL
                                                       fileURLWithPath: path]
                                                       absoluteString]]
                                    forKey: @"changes"]
                            snapshots: [NSDictionary
                                          dictionaryWithObject: [view string]
                                                        forKey: path]
                             versions: nil
                                error: NULL];
          if ([changes count] != 1)
            return;
          NSEnumerator *e = [additional objectEnumerator];
          NSDictionary *change;
          NSInteger delta = 0;
          while ((change = [e nextObject]))
            {
              NSDictionary *range = [change objectForKey: @"range"];
              NSUInteger start = [YCodeLanguageServer
                  offsetForPosition: [range objectForKey: @"start"]
                             inText: [view string]];
              NSUInteger end = [YCodeLanguageServer
                  offsetForPosition: [range objectForKey: @"end"]
                             inText: [view string]];
              if (start < replacement.location)
                delta += (NSInteger)[[change objectForKey: @"newText"] length]
                         - (NSInteger)(end - start);
            }
          selection.location
              = (NSUInteger)((NSInteger)selection.location + delta);
          text = [[changes objectAtIndex: 0] objectForKey: @"after"];
          replacement = NSMakeRange (0, [[view string] length]);
        }
      [_codeBrowser close];
      if ([view shouldChangeTextInRange: replacement replacementString: text])
        {
          [[view textStorage] replaceCharactersInRange: replacement
                                            withString: text];
          [view didChangeText];
          [view setSelectedRange: selection];
        }
      [[view window] makeKeyAndOrderFront: nil];
      [[view window] makeFirstResponder: view];
      return;
    }
  NSString *path = [item objectForKey: @"path"];
  if (!path)
    return;
  NSString *oldPath = [[[_owner currentDocument] filePath] copy];
  NSUInteger oldOffset =
      [_owner currentDocument]
          ? [[_owner currentDocument] selectedRange].location
          : NSNotFound;
  if ([_owner openFile: path])
    {
      if (oldPath && oldOffset != NSNotFound)
        [_definitionHistory
            addObject: [NSDictionary
                          dictionaryWithObjectsAndKeys:
                              oldPath, @"path",
                              [NSNumber numberWithUnsignedInteger: oldOffset],
                              @"offset", nil]];
      id position = [item objectForKey: @"position"];
      if (position)
        {
          NSUInteger offset = [YCodeLanguageServer
              offsetForPosition: position
                         inText: [[_owner currentDocument] content]];
          if (offset != NSNotFound)
            [[_owner currentDocument]
                setSelectedRange: NSMakeRange (offset, 0)];
        }
      [_codeBrowser close];
      [[[[_owner currentDocument] textView] window] makeKeyAndOrderFront: nil];
      [[[[_owner currentDocument] textView] window]
          makeFirstResponder: [[_owner currentDocument] textView]];
    }
  [oldPath release];
}

- (void) clearCodeDiagnosticsForDocument: (YCodeEditorDocument *)document
{
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (clearCodeDiagnosticsForDocument:)
                                             object: document];
  if (!document)
    return;
  NSLayoutManager *layout = [[document textView] layoutManager];
  NSRange range = NSMakeRange (0, [[document content] length]);
  [layout removeTemporaryAttribute: NSUnderlineStyleAttributeName
                 forCharacterRange: range];
  [layout removeTemporaryAttribute: NSUnderlineColorAttributeName
                 forCharacterRange: range];
  if ([document filePath])
    [_codeDiagnostics removeObjectForKey: [document filePath]];
  if ([_codeBrowser isShowingTitle: @"Live Diagnostics"])
    [self refreshCodeDiagnostics];
}

- (void) languageServer: (YCodeLanguageServer *)server
           diagnostics: (NSArray *)diagnostics
               forPath: (NSString *)path
                  text: (NSString *)text
{
  YCodeEditorDocument *document = [_owner documentForFilePath: path];
  if (server != _languageServer || !document
      || ![[document content] isEqual: text])
    return;
  [self clearCodeDiagnosticsForDocument: document];
  NSMutableArray *items = [NSMutableArray array];
  NSEnumerator *enumerator = [diagnostics objectEnumerator];
  NSDictionary *diagnostic;
  while ((diagnostic = [enumerator nextObject]))
    {
      if (![diagnostic isKindOfClass: [NSDictionary class]])
        continue;
      id range = [diagnostic objectForKey: @"range"],
         message = [diagnostic objectForKey: @"message"];
      if (![range isKindOfClass: [NSDictionary class]]
          || ![message isKindOfClass: [NSString class]])
        continue;
      NSUInteger start =
          [YCodeLanguageServer offsetForPosition: [range objectForKey: @"start"]
                                          inText: text];
      NSUInteger end =
          [YCodeLanguageServer offsetForPosition: [range objectForKey: @"end"]
                                          inText: text];
      if (start == NSNotFound || end == NSNotFound || end < start)
        continue;
      NSInteger severity =
          [[diagnostic objectForKey: @"severity"] integerValue];
      NSString *label = severity == 1   ? @"Error"
                        : severity == 2 ? @"Warning"
                                        : @"Note";
      [items addObject: [NSDictionary
                           dictionaryWithObjectsAndKeys:
                               path, @"path", [range objectForKey: @"start"],
                               @"position",
                               [NSString
                                   stringWithFormat: @"%@:%lu — %@: %@",
                                                    [path lastPathComponent],
                                                    (unsigned long)[[[range
                                                        objectForKey: @"start"]
                                                        objectForKey: @"line"]
                                                        unsignedIntegerValue]
                                                        + 1,
                                                    label, message],
                               @"title", message, @"detail", nil]];
      if (start < [text length])
        {
          NSRange underline
              = NSMakeRange (start, MIN (MAX ((NSUInteger)1, end - start),
                                         [text length] - start));
          [[[document textView] layoutManager]
              addTemporaryAttributes:
                  [NSDictionary
                      dictionaryWithObjectsAndKeys:
                          [NSNumber numberWithInt: NSUnderlineStyleSingle],
                          NSUnderlineStyleAttributeName,
                          severity == 1 ? [NSColor redColor]
                                        : [NSColor orangeColor],
                          NSUnderlineColorAttributeName, nil]
                   forCharacterRange: underline];
        }
    }
  [_codeDiagnostics setObject: items forKey: path];
  if ([_codeBrowser isShowingTitle: @"Live Diagnostics"])
    [self refreshCodeDiagnostics];
}

- (void) refreshCodeDiagnostics
{
  NSMutableArray *items = [NSMutableArray array];
  NSEnumerator *enumerator = [[[_codeDiagnostics allKeys]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  NSString *path;
  while ((path = [enumerator nextObject]))
    [items addObjectsFromArray: [_codeDiagnostics objectForKey: path]];
  [[self codeBrowser] updateItems: items];
}

- (void) showCodeDiagnostics: (id)sender
{
  [self ensureLanguageServer];
  [[self codeBrowser] showItems: [NSArray array] title: @"Live Diagnostics"];
  [self refreshCodeDiagnostics];
}

- (void) resetHistory
{
  [_definitionHistory removeAllObjects];
}

- (void) invalidateDefinition
{
  _definitionRequest++;
}

- (void) savedPath: (NSString *)path
{
  [_languageServer savedPath: path];
}

- (void) closePath: (NSString *)path
{
  [_languageServer closePath: path];
}

- (void) scheduleForDocument: (YCodeEditorDocument *)document
{
  [NSObject
      cancelPreviousPerformRequestsWithTarget: self
                                     selector: @selector (startCodeIntelligence)
                                       object: nil];
  if ([_owner project] && [document textView])
    [self performSelector: @selector (startCodeIntelligence)
               withObject: nil
               afterDelay: 0.4];
}

- (void) stop
{
  [_codeBrowser close];
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [_languageServer stop];
  [YCodeCompilerSettings removePreparedConfiguration: _compilerConfiguration];
  DESTROY (_compilerConfiguration);
}

@end
