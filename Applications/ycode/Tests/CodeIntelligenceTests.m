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

#import "TestSupport.h"

void
testCodeUnderstanding (NSString *directory)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id mode = [[defaults objectForKey: @"YCodeLanguageServerMode"] retain];
  id serverPath = [[defaults objectForKey: @"YCodeLanguageServerPath"] retain];
  NSString *fixture = [[[NSFileManager defaultManager] currentDirectoryPath]
      stringByAppendingPathComponent: @"Fixtures/clangd-test-server.py"];
  [YCodePreferences setLanguageServerMode: @"custom" path: fixture];
  NSString *path =
      [directory stringByAppendingPathComponent: @"understanding.c"];
  [@"val" writeToFile: path
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  YCodeEditorController *editor = [YCodeEditorController new];
  [editor openFile: path];
  YCodeEditorDocument *document = [editor currentDocument];
  [document setSelectedRange: NSMakeRange (3, 0)];
  [editor completeCode: nil];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
  while (![editor valueForKeyPath: @"_intelligence._codeBrowser"] &&
         [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  YCodeCodeBrowser *browser =
      [editor valueForKeyPath: @"_intelligence._codeBrowser"];
  NSArray *items = [browser valueForKey: @"_items"];
  testAssert ([items count] == 1,
              @"Semantic completion appears in searchable results");
  testAssert (
      [[[editor valueForKeyPath: @"_intelligence._codeDiagnostics"]
          objectForKey: path] count]
              == 1
          && ![document isModified],
      @"Live diagnostics reach the editor without marking the file modified");
  if ([items count])
    {
      NSDictionary *item = [[items objectAtIndex: 0] retain];
      [editor activateCodeItem: item];
      testAssert ([[document content] isEqual: @"value"] &&
                      [document isModified],
                  @"Completion applies the server text edit");
      [[[document textView] undoManager] undo];
      testAssert ([[document content] isEqual: @"val"],
                  @"Semantic completion is undoable");
      [document setSelectedRange: NSMakeRange (0, 0)];
      [editor activateCodeItem: item];
      testAssert ([[document content] isEqual: @"val"],
                  @"Moved cursor rejects a stale completion");
      [item release];
    }
  [editor showDocumentSymbols: nil];
  deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
  while (![browser isShowingTitle: @"Document Symbols"] &&
         [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert (
      [browser isShowingTitle: @"Document Symbols"] &&
          [[browser valueForKey: @"_items"] count] == 1,
      @"Document symbols use a positionless request and display locations");
  [browser close];
  [editor release];
  if (mode)
    [defaults setObject: mode forKey: @"YCodeLanguageServerMode"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerMode"];
  if (serverPath)
    [defaults setObject: serverPath forKey: @"YCodeLanguageServerPath"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerPath"];
  [mode release];
  [serverPath release];
}

static NSDictionary *
semanticEdit (NSUInteger start, NSUInteger end, NSString *replacement)
{
  return [NSDictionary
      dictionaryWithObjectsAndKeys:
          replacement, @"newText",
          [NSDictionary
              dictionaryWithObjectsAndKeys:
                  [NSDictionary dictionaryWithObjectsAndKeys:
                                    [NSNumber numberWithInt: 0], @"line",
                                    [NSNumber numberWithUnsignedInteger: start],
                                    @"character", nil],
                  @"start",
                  [NSDictionary dictionaryWithObjectsAndKeys:
                                    [NSNumber numberWithInt: 0], @"line",
                                    [NSNumber numberWithUnsignedInteger: end],
                                    @"character", nil],
                  @"end", nil],
          @"range", nil];
}

void
testSemanticEdits (NSString *directory)
{
  NSRange selection;
  NSString *expanded =
      [YCodeLanguageServer textForSnippet: @"call(${1:argument}, $1)$0"
                                selection: &selection];
  testAssert (
      [expanded isEqual: @"call(argument, argument)"] && selection.location == 5
          && selection.length == 8,
      @"Snippet defaults and mirrors expand with the first argument selected");
  testAssert (
      [YCodeLanguageServer textForSnippet: @"${1/value/replacement/}"
                                selection: NULL]
          == nil,
      @"Unsupported snippet transforms are rejected without corrupting source");
  NSString *path = [directory stringByAppendingPathComponent: @"Semantic.m"];
  NSString *second = [directory stringByAppendingPathComponent: @"Semantic.h"];
  NSDictionary *snapshots = [NSDictionary
      dictionaryWithObjectsAndKeys: @"int value;", path, @"extern int value;",
                                   second, nil];
  NSDictionary *changes = [NSDictionary
      dictionaryWithObjectsAndKeys:
          [NSArray arrayWithObject: semanticEdit (4, 9, @"count")],
          [[NSURL fileURLWithPath: path] absoluteString],
          [NSArray arrayWithObject: semanticEdit (11, 16, @"count")],
          [[NSURL fileURLWithPath: second] absoluteString], nil];
  NSArray *parsed = [YCodeProjectReplace
      changesForWorkspaceEdit: [NSDictionary dictionaryWithObject: changes
                                                          forKey: @"changes"]
                    snapshots: snapshots
                     versions: nil
                        error: NULL];
  testAssert (
      [parsed count] == 2,
      @"Semantic rename validates edits in multiple files before applying any");
  NSDictionary *overlap = [NSDictionary
      dictionaryWithObject: [NSArray arrayWithObjects: semanticEdit (4, 9, @"a"),
                                                     semanticEdit (5, 8, @"b"),
                                                     nil]
                    forKey: [[NSURL fileURLWithPath: path] absoluteString]];
  testAssert ([YCodeProjectReplace
                  changesForWorkspaceEdit: [NSDictionary
                                              dictionaryWithObject: overlap
                                                            forKey: @"changes"]
                                snapshots: snapshots
                                 versions: nil
                                    error: NULL]
                  == nil,
              @"Overlapping server edits reject the entire rename");
  NSDictionary *outside = [NSDictionary
      dictionaryWithObject: [NSArray arrayWithObject: semanticEdit (4, 99, @"a")]
                    forKey: [[NSURL fileURLWithPath: path] absoluteString]];
  testAssert ([YCodeProjectReplace
                  changesForWorkspaceEdit: [NSDictionary
                                              dictionaryWithObject: outside
                                                            forKey: @"changes"]
                                snapshots: snapshots
                                 versions: nil
                                    error: NULL]
                  == nil,
              @"Out-of-range server edits are rejected rather than clamped");
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id mode = [[defaults objectForKey: @"YCodeLanguageServerMode"] retain];
  id executable = [[defaults objectForKey: @"YCodeLanguageServerPath"] retain];
  NSString *fixture = [[[NSFileManager defaultManager] currentDirectoryPath]
      stringByAppendingPathComponent: @"Fixtures/clangd-test-server.py"];
  [YCodePreferences setLanguageServerMode: @"custom" path: fixture];
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  [@"all:\n\t@true\n"
      writeToFile: [directory stringByAppendingPathComponent: @"Makefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [@"int val;" writeToFile: path
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project readFromURL: [NSURL fileURLWithPath: directory]
                ofType: @"YCodeMakeProjectType"
                 error: NULL];
  YCodeWindowController *window = [YCodeWindowController new];
  [project addWindowController: window];
  [window setProject: project];
  [[window window] setContentSize: NSMakeSize (1000, 700)];
  [[window window] makeKeyAndOrderFront: nil];
  YCodeEditorController *editor = [project editorController];
  [editor openFile: path];
  YCodeEditorDocument *document = [editor currentDocument];
  [document setSelectedRange: NSMakeRange (5, 0)];
  [editor renameSymbol: nil];
  YCodeProjectReplace *preview =
      [editor valueForKeyPath: @"_intelligence._renamePreview"];
  [[preview valueForKey: @"_replacement"] setStringValue: @"total"];
  [preview preview: nil];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
  while (![[preview valueForKey: @"_apply"] isEnabled] &&
         [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert (
      [[preview valueForKey: @"_apply"] isEnabled] &&
          [[document content] isEqual: @"int val;"],
      @"Rename request opens a reviewable preview without modifying source");
  [[preview valueForKey: @"_apply"] performClick: nil];
  testAssert (
      [[document content] isEqual: @"int total;"] && [document isModified] &&
          [[NSString stringWithContentsOfFile: path
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"int val;"],
      @"Applying rename changes only unsaved editor buffers");
  [[[document textView] undoManager] undo];
  testAssert ([[document content] isEqual: @"int val;"],
              @"Semantic rename is undoable");
  NSDictionary *before = [NSDictionary dictionaryWithObject: @"int val;"
                                                     forKey: path];
  NSDictionary *edit = [NSDictionary
      dictionaryWithObject:
          [NSDictionary
              dictionaryWithObject: [NSArray
                                       arrayWithObject: semanticEdit (
                                                           4, 7, @"changed")]
                            forKey: [[NSURL fileURLWithPath: path]
                                       absoluteString]]
                    forKey: @"changes"];
  [preview showWorkspaceEdit: edit snapshots: before versions: nil];
  [[document textView] insertText: @"x"];
  NSString *modified = [[document content] copy];
  [[preview valueForKey: @"_apply"] performClick: nil];
  testAssert (
      [[document content] isEqual: modified],
      @"Edits after preview invalidate rename instead of overwriting changes");
  [modified release];
  [preview close];
  [[document textView] setString: @"// test\ncal"];
  [document setSelectedRange: NSMakeRange (11, 0)];
  NSDictionary *completionContext = [NSDictionary
      dictionaryWithObjectsAndKeys: path, @"path", @"// test\ncal", @"text",
                                   [NSNumber numberWithInt: 11], @"offset",
                                   nil];
  NSDictionary *completion = [NSDictionary
      dictionaryWithObjectsAndKeys:
          @"call", @"label", @"call(${1:argument})$0", @"insertText",
          [NSNumber numberWithInt: 2], @"insertTextFormat",
          [NSArray
              arrayWithObject: semanticEdit (0, 0, @"#include <test.h>\n")],
          @"additionalTextEdits", nil];
  [editor activateCodeItem: [NSDictionary
                               dictionaryWithObjectsAndKeys: completion,
                                                            @"completion",
                                                            completionContext,
                                                            @"context", nil]];
  testAssert (
      [[document content]
          isEqual: @"#include <test.h>\n// test\ncall(argument)"]
          && [[[document content] substringWithRange: [document selectedRange]]
              isEqual: @"argument"],
      @"Completion applies required imports and selects the snippet argument together");
  [[[document textView] undoManager] undo];
  testAssert ([[document content] isEqual: @"// test\ncal"],
              @"Undo restores both the completion and its import edit");

  [document setModified: NO];
  [window setProject: nil];
  [window close];
  [project removeWindowController: window];
  [window release];
  [project release];
  if (mode)
    [defaults setObject: mode forKey: @"YCodeLanguageServerMode"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerMode"];
  if (executable)
    [defaults setObject: executable forKey: @"YCodeLanguageServerPath"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerPath"];
  [mode release];
  [executable release];
}

void
testCompilationCapture (NSString *temporaryDirectory)
{
  NSString *directory = [temporaryDirectory
      stringByAppendingPathComponent: @"Compiler Capture With Spaces"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"int value = VALUE;\n"
      writeToFile: [directory stringByAppendingPathComponent: @"source file.c"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [@"all:\n\tcc -DVALUE=42 -c 'source file.c' -o 'source file.o'\n"
      writeToFile: [directory stringByAppendingPathComponent: @"Makefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  YCodeProject *project = [YCodeProject new];
  testAssert ([project readFromURL: [NSURL fileURLWithPath: directory]
                            ofType: @"YCodeMakeProjectType"
                             error: NULL],
              @"Open compiler capture fixture");
  YCodeBuildSystem *build = [project buildSystem];
  NSString *databaseDirectory = [[build compilationDatabaseDirectory] copy];
  testAssert ([build build], @"Build with compiler interception");
  waitForBuild (build, NO);
  NSData *data = [NSData
      dataWithContentsOfFile: [databaseDirectory stringByAppendingPathComponent:
                                                    @"compile_commands.json"]];
  NSArray *commands = data ? [NSJSONSerialization JSONObjectWithData: data
                                                             options: 0
                                                               error: NULL]
                           : nil;
  testAssert (
      [build status] == YCodeBuildStatusSuccess && [commands count] == 1,
      @"Actual Make compiler invocation produces a compilation database");
  NSDictionary *command = [commands lastObject];
  testAssert (
      [[command objectForKey: @"arguments"] containsObject: @"-DVALUE=42"] &&
          [[command objectForKey: @"arguments"] containsObject: @"source file.c"]
          && [[command objectForKey: @"directory"] isEqual: directory],
      @"Capture preserves defines, working directory and arguments containing spaces");
  YCodeEditorController *editor = [YCodeEditorController new];
  [editor setProject: project];
  [editor quickOpenFile: nil];
  YCodeCodeBrowser *browser =
      [editor valueForKeyPath: @"_intelligence._codeBrowser"];
  NSTextField *filter = [browser valueForKey: @"_filter"];
  [filter setStringValue: @"source file.c"];
  [browser controlTextDidChange: nil];
  NSArray *matches = [browser valueForKey: @"_visibleItems"];
  testAssert ([matches count] == 1, @"Quick Open filters project paths");
  if ([matches count])
    [editor activateCodeItem: [matches objectAtIndex: 0]];
  testAssert (
      [[[editor currentDocument] filePath]
          isEqual: [directory stringByAppendingPathComponent: @"source file.c"]],
      @"Quick Open activates the selected file");
  [editor setProject: nil];
  [editor stopWatchingFiles];
  [editor release];
  [@"all:\n\tcc -DVALUE=99 -c 'source file.c' -o 'source file.o'\n"
      writeToFile: [directory stringByAppendingPathComponent: @"Makefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert ([build build], @"Repeat a build after flags change");
  waitForBuild (build, NO);
  data = [NSData
      dataWithContentsOfFile: [databaseDirectory stringByAppendingPathComponent:
                                                    @"compile_commands.json"]];
  commands = data ? [NSJSONSerialization JSONObjectWithData: data
                                                    options: 0
                                                      error: NULL]
                  : nil;
  testAssert (
      [commands count] == 1 &&
          [[[commands lastObject] objectForKey: @"arguments"]
              containsObject: @"-DVALUE=99"],
      @"Repeated builds replace captured flags without duplicate entries");
  [@"not valid C"
      writeToFile: [directory stringByAppendingPathComponent: @"source file.c"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert ([build build], @"Start a failing compiler invocation");
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusFailed,
              @"Compiler interception preserves failure exit status");
  [build setBuildConfiguration: @"Other"];
  testAssert (
      ![[build compilationDatabaseDirectory] isEqual: databaseDirectory],
      @"Configurations use separate compilation databases");
  NSString *other = [[build compilationDatabaseDirectory] copy];
  [build setTargetName: @"different"];
  testAssert (![[build compilationDatabaseDirectory] isEqual: other],
              @"Targets use separate compilation databases");
  [manager removeItemAtPath: databaseDirectory error: NULL];
  [other release];
  [databaseDirectory release];
  [project release];
}

void
testCompilerSettings (NSString *temporaryDirectory)
{
  NSUserDefaults *windowDefaults = [NSUserDefaults standardUserDefaults];
  id savedWindowFrame =
      [[windowDefaults objectForKey: @"NSWindow Frame YCodeMainWindow"] retain];
  YCodeWindowController *closingController = [YCodeWindowController new];
  NSArray *survivingViews = [[NSArray alloc]
      initWithObjects: [closingController valueForKey: @"_mainSplitView"],
                      [closingController valueForKey: @"_contentSplitView"],
                      [closingController valueForKey: @"_editorSplitView"],
                      [closingController valueForKey: @"_bottomTabView"], nil];
  [closingController close];
  [closingController release];
  NSEnumerator *viewsEnumerator = [survivingViews objectEnumerator];
  id survivingView;
  while ((survivingView = [viewsEnumerator nextObject]))
    testAssert (
        [survivingView delegate] == nil,
        @"Closed windows detach delegates before queued view events run");
  [survivingViews release];
  if (savedWindowFrame)
    [windowDefaults setObject: savedWindowFrame
                       forKey: @"NSWindow Frame YCodeMainWindow"];
  else
    [windowDefaults removeObjectForKey: @"NSWindow Frame YCodeMainWindow"];
  [savedWindowFrame release];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedDefaults = [[defaults objectForKey: @"YCodeCompilerDefaults"] retain];
  id savedMode = [[defaults objectForKey: @"YCodeLanguageServerMode"] retain];
  id savedServer = [[defaults objectForKey: @"YCodeLanguageServerPath"] retain];
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Compiler Settings"];
  NSString *external =
      [root stringByAppendingPathComponent: @"External Database"];
  [manager createDirectoryAtPath: external
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project setProjectPath:
               [root stringByAppendingPathComponent: @"Settings.xcodeproj"]];
  NSString *key = [YCodeCompilerSettings defaultsKeyForProject: project];
  NSString *source = [root stringByAppendingPathComponent: @"source file.c"];
  NSString *text
      = @"#ifdef EXTRA_SETTING\nint configured_symbol = 1;\n#endif\nint use(void) { return configured_symbol; }\n";
  [text writeToFile: source
         atomically: YES
           encoding: NSUTF8StringEncoding
              error: NULL];
  NSArray *baseArguments =
      [NSArray arrayWithObjects: @"clang", @"-c", @"--", source, nil];
  NSDictionary *entry = [NSDictionary
      dictionaryWithObjectsAndKeys: root, @"directory", source, @"file",
                                   baseArguments, @"arguments", nil];
  NSDictionary *commandEntry = [NSDictionary
      dictionaryWithObjectsAndKeys:
          root, @"directory", @"relative file.c", @"file",
          @"clang '-DNAME=two words' -c 'relative file.c'", @"command", nil];
  NSString *database =
      [external stringByAppendingPathComponent: @"compile_commands.json"];
  NSData *original = [NSJSONSerialization
      dataWithJSONObject: [NSArray arrayWithObjects: entry, commandEntry, nil]
                 options: 0
                   error: NULL];
  [original writeToFile: database atomically: YES];
  NSDictionary *global = [NSDictionary
      dictionaryWithObjectsAndKeys: external, @"DatabasePath",
                                   [NSArray arrayWithObject: @"-DGLOBAL=1"],
                                   @"ExtraFlags", nil];
  [YCodeCompilerSettings saveSettings: global forProject: nil];
  testAssert (
      [[YCodeCompilerSettings settingsForProject: project] isEqual: global],
      @"Projects initially inherit global compiler defaults");
  NSArray *flags = [YCodeCompilerSettings
      flagsFromText:
          @"-DEXTRA_SETTING=1\n-Iinclude with spaces\n\n-DTEXT=hello world\n"];
  testAssert (
      [flags count] == 3 &&
          [[flags objectAtIndex: 1] isEqual: @"-Iinclude with spaces"],
      @"One-argument-per-line flags preserve spaces without shell quoting");
  NSDictionary *custom = [NSDictionary
      dictionaryWithObjectsAndKeys: @"External Database/compile_commands.json",
                                   @"DatabasePath", flags, @"ExtraFlags", nil];
  [YCodeCompilerSettings saveSettings: custom forProject: project];
  NSDictionary *configuration =
      [YCodeCompilerSettings configurationForProject: project
                                          sourcePath: source];
  testAssert ([[configuration objectForKey: @"source"] isEqual: database] &&
                  [[configuration objectForKey: @"flags"] isEqual: flags],
              @"Project-relative database overrides replace global defaults");
  NSDictionary *prepared =
      [YCodeCompilerSettings prepareConfiguration: configuration];
  NSString *privateDirectory = [prepared objectForKey: @"directory"];
  NSData *data = [NSData
      dataWithContentsOfFile: [privateDirectory stringByAppendingPathComponent:
                                                   @"compile_commands.json"]];
  NSArray *commands = data ? [NSJSONSerialization JSONObjectWithData: data
                                                             options: 0
                                                               error: NULL]
                           : nil;
  NSArray *arguments = [[commands firstObject] objectForKey: @"arguments"];
  testAssert (
      ![prepared objectForKey: @"error"] && [commands count] == 2 &&
          [arguments indexOfObject: @"-DEXTRA_SETTING=1"] < [arguments
              indexOfObject: @"--"],
      @"Extra flags are inserted before the compiler's end-of-options delimiter");
  testAssert ([[[commands lastObject] objectForKey: @"arguments"]
                  containsObject: @"-DNAME=two words"]
                  && [[[commands lastObject] objectForKey: @"arguments"]
                      containsObject: @"relative file.c"],
              @"Command-form databases preserve quoted argument boundaries");
  testAssert ([original isEqual: [NSData dataWithContentsOfFile: database]],
              @"Compiler overrides leave the original database unchanged");
  NSString *message =
      [YCodeCompilerSettings noDefinitionMessageForConfiguration: prepared];
  testAssert (
      [message rangeOfString: @"returned no definition"].location != NSNotFound
          && [message rangeOfString: database].location != NSNotFound &&
          [message rangeOfString: @"No compilation database"].location
              == NSNotFound,
      @"An empty definition result reports the selected database without claiming settings are missing");
  YCodeProject *reopened = [YCodeProject new];
  [reopened setProjectPath: [project projectPath]];
  testAssert (
      [[YCodeCompilerSettings settingsForProject: reopened] isEqual: custom],
      @"Project overrides persist when the project is reopened");
  [reopened release];
  [YCodePreferences setLanguageServerMode: @"automatic" path: @""];
  if ([YCodeLanguageServer executablePath])
    {
      YCodeLanguageServerProbe *probe = [YCodeLanguageServerProbe new];
      YCodeLanguageServer *server =
          [[YCodeLanguageServer alloc] initWithDelegate: probe];
      [server setCompilationDatabaseDirectory: privateDirectory];
      testAssert ([server startInDirectory: root],
                  @"Start real clangd with compiler overrides");
      [server synchronizePath: source text: text];
      NSUInteger offset = [text rangeOfString: @"configured_symbol"
                                      options: NSBackwardsSearch]
                              .location;
      [server definitionForPath: source offset: offset context: @"extra flag"];
      waitForLanguageServer (probe);
      testAssert (
          !probe->error && [probe->result isKindOfClass: [NSArray class]] &&
              [probe->result count] > 0,
          @"Real clangd resolves a symbol enabled only by the extra compiler flag");
      [server stop];
      [server release];
      [probe release];
      NSString *fallbackDirectory =
          [root stringByAppendingPathComponent: @"No Database"];
      [manager createDirectoryAtPath: fallbackDirectory
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
      probe = [YCodeLanguageServerProbe new];
      server = [[YCodeLanguageServer alloc] initWithDelegate: probe];
      [server setCompilationDatabaseDirectory: fallbackDirectory];
      [server setFallbackFlags: [NSArray arrayWithObject: @"-DEXTRA_SETTING=1"]];
      [server startInDirectory: root];
      [server synchronizePath: source text: text];
      [server definitionForPath: source offset: offset context: @"fallback flag"];
      waitForLanguageServer (probe);
      testAssert (
          !probe->error && [probe->result isKindOfClass: [NSArray class]] &&
              [probe->result count] > 0,
          @"Real clangd receives fallback flags when there is no compilation database");
      [server stop];
      [server release];
      [probe release];
    }
  [YCodeCompilerSettings removePreparedConfiguration: prepared];
  testAssert (![manager fileExistsAtPath: privateDirectory],
              @"Private databases can be removed after the server stops");
  NSString *flagsPath =
      [root stringByAppendingPathComponent: @"compile_flags.txt"];
  [@"-Iinclude\n" writeToFile: flagsPath
                   atomically: YES
                     encoding: NSUTF8StringEncoding
                        error: NULL];
  [YCodeCompilerSettings
      saveSettings: [NSDictionary
                       dictionaryWithObjectsAndKeys: @"", @"DatabasePath",
                                                    flags, @"ExtraFlags", nil]
        forProject: project];
  configuration = [YCodeCompilerSettings configurationForProject: project
                                                      sourcePath: source];
  testAssert ([[configuration objectForKey: @"source"] isEqual: flagsPath],
              @"Automatic selection honors the project's compile_flags.txt");
  prepared = [YCodeCompilerSettings prepareConfiguration: configuration];
  NSString *copiedFlags =
      [NSString stringWithContentsOfFile:
                    [[prepared objectForKey: @"directory"]
                        stringByAppendingPathComponent: @"compile_flags.txt"]
                                encoding: NSUTF8StringEncoding
                                   error: NULL];
  testAssert (
      [copiedFlags
          rangeOfString: [@"-working-directory=" stringByAppendingString: root]]
                  .location
              != NSNotFound
          && [copiedFlags rangeOfString: @"-Iinclude\n"].location != NSNotFound,
      @"Private compile_flags preserves the original working directory and flags");
  if ([YCodeLanguageServer executablePath])
    {
      NSString *includes = [root stringByAppendingPathComponent: @"include"];
      [manager createDirectoryAtPath: includes
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
      NSString *header = [includes stringByAppendingPathComponent: @"defs.h"];
      [@"int from_header;\n" writeToFile: header
                              atomically: YES
                                encoding: NSUTF8StringEncoding
                                   error: NULL];
      NSString *headerText
          = @"#include \"defs.h\"\nint use(void) { return from_header; }\n";
      YCodeLanguageServerProbe *probe = [YCodeLanguageServerProbe new];
      YCodeLanguageServer *server =
          [[YCodeLanguageServer alloc] initWithDelegate: probe];
      [server setCompilationDatabaseDirectory: [prepared
                                                  objectForKey: @"directory"]];
      [server startInDirectory: root];
      [server synchronizePath: source text: headerText];
      [server
          definitionForPath: source
                     offset: [headerText rangeOfString: @"from_header"].location
                    context: @"relative include"];
      waitForLanguageServer (probe);
      testAssert (
          !probe->error && [probe->result isKindOfClass: [NSArray class]] &&
              [probe->result count] > 0,
          @"Real clangd preserves relative include paths when compile_flags.txt is copied");
      [server stop];
      [server release];
      [probe release];
    }
  [YCodeCompilerSettings removePreparedConfiguration: prepared];
  NSString *explicitFlags =
      [external stringByAppendingPathComponent: @"compile_flags.txt"];
  [@"-DEXPLICIT_FLAGS=1\n" writeToFile: explicitFlags
                            atomically: YES
                              encoding: NSUTF8StringEncoding
                                 error: NULL];
  [YCodeCompilerSettings
      saveSettings: [NSDictionary dictionaryWithObject: explicitFlags
                                               forKey: @"DatabasePath"]
        forProject: project];
  prepared = [YCodeCompilerSettings
      prepareConfiguration: [YCodeCompilerSettings
                               configurationForProject: project
                                            sourcePath: source]];
  testAssert (
      [prepared objectForKey: @"temporary"] != nil
          && ![manager fileExistsAtPath: [[prepared objectForKey: @"directory"]
                                            stringByAppendingPathComponent:
                                                @"compile_commands.json"]],
      @"Selecting compile_flags.txt explicitly overrides a neighboring JSON database");
  [YCodeCompilerSettings removePreparedConfiguration: prepared];
  YCodeCompilerSettings *panel =
      [[YCodeCompilerSettings alloc] initWithProject: project];
  [[panel valueForKey: @"_inherit"] setState: NSOffState];
  [[panel valueForKey: @"_database"] setStringValue: @"External Database"];
  [[panel valueForKey: @"_flags"] setString: @"-DUI_SETTING=1\n"];
  [panel apply: nil];
  testAssert (
      [[[YCodeCompilerSettings settingsForProject: project]
          objectForKey: @"ExtraFlags"]
          isEqual: [NSArray arrayWithObject: @"-DUI_SETTING=1"]],
      @"Project settings controls apply the entered compiler arguments");
  [[panel valueForKey: @"_inherit"] setState: NSOnState];
  [panel changeInheritance: nil];
  [panel apply: nil];
  testAssert (
      ![defaults objectForKey: key] &&
          [[YCodeCompilerSettings settingsForProject: project] isEqual: global],
      @"Use global defaults removes the project override");
  [panel release];
  panel = [[YCodeCompilerSettings alloc] initWithProject: nil];
  [[panel valueForKey: @"_database"] setStringValue: @"relative/database"];
  [panel apply: nil];
  testAssert (
      [[defaults dictionaryForKey: @"YCodeCompilerDefaults"] isEqual: global],
      @"Global controls reject ambiguous relative database paths");
  [panel release];
  [YCodeCompilerSettings
      saveSettings: [NSDictionary dictionaryWithObject: @"missing"
                                               forKey: @"DatabasePath"]
        forProject: project];
  configuration = [YCodeCompilerSettings configurationForProject: project
                                                      sourcePath: source];
  testAssert (
      [configuration objectForKey: @"error"] != nil &&
          [configuration objectForKey: @"source"] == nil,
      @"A missing explicit database is reported instead of silently using another database");
  [YCodeCompilerSettings saveSettings: custom forProject: project];
  NSString *fixture = [[[NSFileManager defaultManager] currentDirectoryPath]
      stringByAppendingPathComponent: @"Fixtures/clangd-test-server.py"];
  [YCodePreferences setLanguageServerMode: @"custom" path: fixture];
  YCodeEditorController *editor = [YCodeEditorController new];
  [editor setProject: project];
  [editor openFile: source];
  [editor showCodeInformation: nil];
  NSString *temporary = [(NSString *)[[editor
      valueForKeyPath: @"_intelligence._compilerConfiguration"]
      objectForKey: @"temporary"] copy];
  testAssert ([temporary length] > 0 && [manager fileExistsAtPath: temporary],
              @"Editor starts with the private overridden database");
  [YCodeCompilerSettings saveSettings: nil forProject: project];
  testAssert (
      [editor valueForKeyPath: @"_intelligence._languageServer"] == nil
          && ![manager fileExistsAtPath: temporary],
      @"Applying settings stops the previous server and removes its private database");
  [editor stopWatchingFiles];
  [editor setProject: nil];
  [editor release];
  [temporary release];
  [@"not json" writeToFile: database
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  [YCodeCompilerSettings saveSettings: custom forProject: project];
  prepared = [YCodeCompilerSettings
      prepareConfiguration: [YCodeCompilerSettings
                               configurationForProject: project
                                            sourcePath: source]];
  testAssert ([prepared objectForKey: @"error"] != nil,
              @"Malformed compilation databases produce a settings error");
  [defaults removeObjectForKey: key];
  if (savedDefaults)
    [defaults setObject: savedDefaults forKey: @"YCodeCompilerDefaults"];
  else
    [defaults removeObjectForKey: @"YCodeCompilerDefaults"];
  if (savedMode)
    [defaults setObject: savedMode forKey: @"YCodeLanguageServerMode"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerMode"];
  if (savedServer)
    [defaults setObject: savedServer forKey: @"YCodeLanguageServerPath"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerPath"];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeCompilerSettingsDidChangeNotification
                    object: nil];
  [savedDefaults release];
  [savedMode release];
  [savedServer release];
  [project release];
}
