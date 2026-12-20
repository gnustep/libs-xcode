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

@implementation YCodeLanguageServerProbe
- (void) languageServer: (YCodeLanguageServer *)server
           diagnostics: (NSArray *)diagnostics
               forPath: (NSString *)path
                  text: (NSString *)text
{
  diagnosticUpdates++;
}

- (void) languageServer: (YCodeLanguageServer *)server
    receivedDefinition: (id)value
               context: (id)context
                 error: (NSString *)message
{
  ASSIGN (result, value);
  ASSIGN (error, message);
  completed = YES;
}

- (void) dealloc
{
  RELEASE (result);
  RELEASE (error);
  [super dealloc];
}

@end

void
waitForLanguageServer (YCodeLanguageServerProbe *probe)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 10];
  while (!probe->completed && [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert (probe->completed,
              @"Language server replies without blocking the UI run loop");
}

void
testLanguageServer (NSString *directory)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedMode = [[defaults objectForKey: @"YCodeLanguageServerMode"] retain];
  id savedPath = [[defaults objectForKey: @"YCodeLanguageServerPath"] retain];
  [defaults removeObjectForKey: @"YCodeLanguageServerMode"];
  testAssert ([[YCodePreferences languageServerMode] isEqual: @"automatic"],
              @"Code intelligence defaults to optional automatic discovery");
  [YCodePreferences setLanguageServerMode: @"disabled" path: @""];
  testAssert ([YCodeLanguageServer executablePath] == nil,
              @"Disabled mode never discovers clangd");
  [YCodePreferences setLanguageServerMode: @"custom" path: @"/missing/clangd"];
  testAssert ([YCodeLanguageServer executablePath] == nil,
              @"Missing custom clangd is unavailable without launching");
  NSString *text = @"a😀b\r\ncafé\n";
  NSDictionary *position = [YCodeLanguageServer positionForOffset: 7
                                                           inText: text];
  testAssert ([[position objectForKey: @"line"] integerValue] == 1 &&
                  [[position objectForKey: @"character"] integerValue] == 1 &&
                  [YCodeLanguageServer offsetForPosition: position inText: text]
                      == 7,
              @"LSP positions round-trip UTF-16 characters and CRLF lines");
  testAssert ([[[YCodeLanguageServer positionForOffset: 3 inText: text]
                  objectForKey: @"character"] integerValue]
                  == 3,
              @"Supplementary Unicode characters occupy two UTF-16 units");
  testAssert (
      [[YCodeLanguageServer languageIDForPath: @"test.mm"]
          isEqual: @"objective-cpp"]
          && [YCodeLanguageServer languageIDForPath: @"test.py"] == nil,
      @"Language bundles limit clangd to configured C-family documents");
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *fixture = [[[NSFileManager defaultManager] currentDirectoryPath]
      stringByAppendingPathComponent: @"Fixtures/clangd-test-server.py"];
  [YCodePreferences setLanguageServerMode: @"custom" path: fixture];
  NSString *genericPath =
      [directory stringByAppendingPathComponent: @"example.yclsp"];
  NSDictionary *genericConfiguration = [NSDictionary
      dictionaryWithObjectsAndKeys:
          fixture, @"Command", @"fixture-language", @"LanguageID",
          [NSArray
              arrayWithObjects: @"--generic", @"argument with spaces", nil],
          @"Arguments",
          [NSDictionary dictionaryWithObject: @"configured" forKey: @"fixture"],
          @"InitializationOptions", nil];
  YCodeLanguage *genericLanguage = [[YCodeLanguage alloc]
      initWithDefinition: [NSDictionary dictionaryWithObjectsAndKeys:
                                           @"generic-fixture", @"Identifier",
                                           [NSArray arrayWithObject: @"yclsp"],
                                           @"Extensions",
                                           [NSDictionary dictionary],
                                           @"Patterns", genericConfiguration,
                                           @"LanguageServer", nil]];
  NSMutableDictionary *extensions =
      [[YCodeLanguageRegistry sharedRegistry] valueForKey: @"extensions"];
  id previousLanguage = [[extensions objectForKey: @"yclsp"] retain];
  [extensions setObject: genericLanguage forKey: @"yclsp"];
  testAssert (
      [[YCodeLanguageServer executablePathForPath: genericPath] isEqual: fixture]
          && [[YCodeLanguageServer languageIDForPath: genericPath]
              isEqual: @"fixture-language"],
      @"Non-clangd bundles supply executable paths and language identifiers");
  [YCodePreferences setLanguageServerMode: @"disabled" path: @""];
  testAssert (![YCodeLanguageServer executablePathForPath: genericPath],
              @"Disabled preference applies to every language server");
  [YCodePreferences setLanguageServerMode: @"custom" path: @"/missing/clangd"];
  testAssert (
      [[YCodeLanguageServer executablePathForPath: genericPath]
          isEqual: fixture],
      @"Custom clangd preference does not replace other language servers");
  YCodeLanguageServerProbe *genericProbe = [YCodeLanguageServerProbe new];
  YCodeLanguageServer *genericServer =
      [[YCodeLanguageServer alloc] initWithDelegate: genericProbe];
  [genericServer setServerConfiguration: genericConfiguration];
  testAssert ([genericServer startInDirectory: directory],
              @"Configured stdio language server launches");
  testAssert (![genericServer acceptsPath: @"other.m"],
              @"Unrelated languages are isolated from the active server");
  [genericServer synchronizePath: genericPath text: @"first😀\r\nline"];
  [genericServer definitionForPath: genericPath offset: 0 context: @"generic"];
  waitForLanguageServer (genericProbe);
  testAssert (
      !genericProbe->error &&
          [[[genericProbe->result lastObject] objectForKey: @"observedText"]
              isEqual: @"first😀\r\nline"],
      @"Generic server receives initialization options, arguments, and documents");
  genericProbe->completed = NO;
  [genericServer synchronizePath: genericPath text: @"updated"];
  [genericServer savedPath: genericPath];
  [genericServer definitionForPath: genericPath
                            offset: 0
                           context: @"generic-change"];
  waitForLanguageServer (genericProbe);
  testAssert (
      !genericProbe->error &&
          [[[genericProbe->result lastObject] objectForKey: @"observedText"]
              isEqual: @"updated"],
      @"Incremental sync carries a UTF-16 replacement range and save includes requested text");
  [genericServer
      setServerConfiguration: [[[YCodeLanguageRegistry sharedRegistry]
                                 languageForFile: @"other.m"]
                                 languageServerConfiguration]];
  testAssert (
      ![genericServer isRunning] && [genericServer acceptsPath: @"other.m"]
          && ![genericServer acceptsPath: genericPath],
      @"Switching server configuration stops the old process and resets document ownership");
  [genericServer release];
  [genericProbe release];
  if (previousLanguage)
    [extensions setObject: previousLanguage forKey: @"yclsp"];
  else
    [extensions removeObjectForKey: @"yclsp"];
  [previousLanguage release];
  [genericLanguage release];
  [YCodePreferences setLanguageServerMode: @"custom" path: fixture];
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPopUpButton *mode =
      [app valueForKeyPath: @"_preferencesController._languageServerMode"];
  NSTextField *field =
      [app valueForKeyPath: @"_preferencesController._languageServerPath"];
  testAssert ([mode indexOfSelectedItem] == 2 &&
                  [[field stringValue] isEqual: fixture] && [field isEnabled],
              @"Preferences display a saved custom language server");
  [mode selectItemAtIndex: 1];
  [NSApp sendAction: [mode action] to: [mode target] from: mode];
  testAssert ([[YCodePreferences languageServerMode] isEqual: @"disabled"]
                  && ![field isEnabled],
              @"Preferences can disable code intelligence");
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"]
      orderOut: nil];
  [app release];
  [YCodePreferences setLanguageServerMode: @"custom" path: fixture];
  NSString *path =
      [directory stringByAppendingPathComponent: @"unsaved file.m"];
  YCodeLanguageServerProbe *probe = [YCodeLanguageServerProbe new];
  YCodeLanguageServer *server =
      [[YCodeLanguageServer alloc] initWithDelegate: probe];
  testAssert ([server startInDirectory: directory],
              @"Launch custom LSP server without a shell");
  [server synchronizePath: path text: text];
  [server definitionForPath: path offset: 8 context: @"first"];
  waitForLanguageServer (probe);
  testAssert (
      !probe->error &&
          [[[probe->result lastObject] objectForKey: @"observedText"]
              isEqual: text],
      @"Initialization queues requests and reads fragmented UTF-8 frames");
  probe->completed = NO;
  [server synchronizePath: path text: @"unsaved change"];
  [server definitionForPath: path offset: 3 context: @"changed"];
  waitForLanguageServer (probe);
  testAssert (!probe->error &&
                  [[[probe->result lastObject] objectForKey: @"observedText"]
                      isEqual: @"unsaved change"],
              @"Definition lookup sees unsaved edits after didChange");
  NSArray *methods = [NSArray
      arrayWithObjects: @"textDocument/hover", @"textDocument/documentSymbol",
                       @"textDocument/references", @"textDocument/completion",
                       nil];
  NSEnumerator *methodsEnumerator = [methods objectEnumerator];
  NSString *method;
  while ((method = [methodsEnumerator nextObject]))
    {
      probe->completed = NO;
      NSUInteger before = probe->diagnosticUpdates;
      [server requestMethod: method path: path offset: 3 context: method];
      waitForLanguageServer (probe);
      testAssert (
          !probe->error && probe->result
              && probe->diagnosticUpdates == before + 1,
          [NSString
              stringWithFormat:
                  @"%@ round-trips and rejects stale/unversioned diagnostics",
                  method]);
    }
  NSMutableString *largeText =
      [NSMutableString stringWithCapacity: 1024 * 1024];
  NSUInteger iteration;
  for (iteration = 0; iteration < 65536; iteration++)
    [largeText appendString: @"int value = 42;\n"];
  for (iteration = 0; iteration < 8; iteration++)
    {
      [server closePath: path];
      [server synchronizePath: path text: largeText];
      probe->completed = NO;
      [server requestMethod: @"textDocument/hover"
                       path: path
                     offset: iteration
                    context: @"large document"];
      waitForLanguageServer (probe);
      testAssert (
          !probe->error && [server isRunning],
          @"Repeated large-document reopen and analysis keep the connection responsive");
    }
  [server closePath: path];
  probe->completed = NO;
  [server synchronizePath: path text: @"reopened"];
  [server definitionForPath: path offset: 0 context: @"reopened"];
  waitForLanguageServer (probe);
  testAssert (!probe->error &&
                  [[[probe->result lastObject] objectForKey: @"observedText"]
                      isEqual: @"reopened"],
              @"Closed documents can be reopened in the same server");
  probe->completed = NO;
  [server synchronizePath: path text: @"MALFORMED"];
  [server definitionForPath: path offset: 0 context: @"malformed"];
  waitForLanguageServer (probe);
  testAssert (probe->error && ![server isRunning],
              @"Malformed framing stops only the language server");
  testAssert ([server startInDirectory: directory],
              @"The server can restart after a protocol failure");
  probe->completed = NO;
  [server synchronizePath: path text: @"CRASH"];
  [server definitionForPath: path offset: 0 context: @"crash"];
  waitForLanguageServer (probe);
  testAssert (probe->error && ![server isRunning],
              @"Server exit completes pending requests with an error");
  [server stop];
  [server release];
  [probe release];

  [YCodePreferences setLanguageServerMode: @"automatic" path: @""];
  if ([YCodeLanguageServer executablePath])
    {
      NSString *source =
          [directory stringByAppendingPathComponent: @"semantic source.m"];
      NSString *header =
          [directory stringByAppendingPathComponent: @"semantic header.h"];
      NSString *headerContents
          = @"#ifdef SEMANTIC_TEST\n@interface SemanticThing\n+ (int) answer;\n@end\n#endif\n";
      [headerContents writeToFile: header
                       atomically: YES
                         encoding: NSUTF8StringEncoding
                            error: NULL];
      NSString *contents
          = @"#include \"semantic header.h\"\nint use(void) { return [SemanticThing answer]; }\n";
      [contents writeToFile: source
                 atomically: YES
                   encoding: NSUTF8StringEncoding
                      error: NULL];
      NSDictionary *command = [NSDictionary
          dictionaryWithObjectsAndKeys:
              directory, @"directory", source, @"file",
              [NSArray arrayWithObjects: @"clang", @"-x", @"objective-c",
                                        @"-DSEMANTIC_TEST=1", @"-c", source,
                                        nil],
              @"arguments", nil];
      [[NSJSONSerialization
          dataWithJSONObject: [NSArray arrayWithObject: command]
                     options: 0
                       error: NULL]
          writeToFile: [directory stringByAppendingPathComponent:
                                     @"compile_commands.json"]
           atomically: YES];
      NSString *external = [directory
          stringByAppendingPathComponent: @"External Compiler Settings"];
      NSFileManager *files = [NSFileManager defaultManager];
      [files createDirectoryAtPath: external
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
      NSString *databasePath =
          [directory stringByAppendingPathComponent: @"compile_commands.json"];
      NSString *externalPath =
          [external stringByAppendingPathComponent: @"compile_commands.json"];
      [files moveItemAtPath: databasePath toPath: externalPath error: NULL];
      YCodeLanguageServerProbe *externalProbe = [YCodeLanguageServerProbe new];
      YCodeLanguageServer *externalServer =
          [[YCodeLanguageServer alloc] initWithDelegate: externalProbe];
      [externalServer setCompilationDatabaseDirectory: external];
      testAssert (
          [externalServer startInDirectory: directory],
          @"Start clangd with an explicitly selected compilation database");
      [externalServer synchronizePath: source text: contents];
      [externalServer
          definitionForPath: source
                     offset: [contents rangeOfString: @"answer"].location
                    context: @"external database"];
      waitForLanguageServer (externalProbe);
      testAssert (
          !externalProbe->error &&
              [externalProbe->result isKindOfClass: [NSArray class]] &&
              [externalProbe->result count] > 0,
          @"Real clangd reads compiler defines from the selected external cache directory");
      [externalServer stop];
      [externalServer release];
      [externalProbe release];
      [files moveItemAtPath: externalPath toPath: databasePath error: NULL];
      YCodeEditorController *editor = [YCodeEditorController new];
      [editor openFile: header];
      NSString *unsavedHeader =
          [@"\n\n" stringByAppendingString: headerContents];
      [[editor currentDocument] setContent: unsavedHeader];
      [editor openFile: source];
      YCodeEditorDocument *sourceDocument = [editor currentDocument];
      NSUInteger offset = [contents rangeOfString: @"answer"].location;
      [sourceDocument setSelectedRange: NSMakeRange (offset, 0)];
      testAssert ([editor canGoToDefinition],
                  @"Real clangd navigation is enabled for Objective-C");
      [editor goToDefinition: nil];
      NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 10];
      while (![editor canGoBack] && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop]
            runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
      testAssert (
          [editor canGoBack] &&
              [[[[editor currentDocument] filePath] lastPathComponent]
                  isEqual: @"semantic header.h"]
              && [[editor currentDocument] selectedRange].location ==
                     [unsavedHeader rangeOfString: @"answer"].location,
          @"Real clangd resolves an Objective-C method using build flags and unsaved headers across paths with spaces");
      [editor goBack: nil];
      testAssert ([editor currentDocument] == sourceDocument &&
                      [sourceDocument selectedRange].location == offset,
                  @"Go Back restores the source file and cursor");
      /* Force a late reply after a cursor move without timing-dependent sleeps. */
      NSDictionary *context = [NSDictionary
          dictionaryWithObjectsAndKeys:
              source, @"path", [NSNumber numberWithUnsignedInteger: offset],
              @"offset", contents, @"text",
              [editor valueForKeyPath: @"_intelligence._definitionRequest"],
              @"request", nil];
      [sourceDocument setSelectedRange: NSMakeRange (0, 0)];
      NSDictionary *location = [NSDictionary
          dictionaryWithObjectsAndKeys:
              [[NSURL fileURLWithPath: header] absoluteString], @"uri",
              [NSDictionary
                  dictionaryWithObject: [YCodeLanguageServer
                                           positionForOffset: 0
                                                      inText: unsavedHeader]
                                forKey: @"start"],
              @"range", nil];
      [editor languageServer:
                  [editor valueForKeyPath: @"_intelligence._languageServer"]
          receivedDefinition: location
                     context: context
                       error: nil];
      testAssert ([editor currentDocument] == sourceDocument &&
                      [sourceDocument selectedRange].location == 0
                      && ![editor canGoBack],
                  @"Late definition responses cannot move a changed cursor");
      [YCodePreferences setLanguageServerMode: @"disabled" path: @""];
      testAssert (
          ![editor canGoToDefinition] &&
              [editor valueForKeyPath: @"_intelligence._languageServer"] == nil,
          @"Disabling code intelligence stops an active project server immediately");
      [YCodePreferences setLanguageServerMode: @"automatic" path: @""];
      [editor goToDefinition: nil];
      NSTask *task =
          [[[editor valueForKeyPath: @"_intelligence._languageServer"]
              valueForKey: @"_task"] retain];
      [editor release];
      deadline = [NSDate dateWithTimeIntervalSinceNow: 2];
      while ([task isRunning] && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop]
            runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
      testAssert (
          ![task isRunning],
          @"Releasing an editor stops an initializing language server safely");
      [task release];
    }
  else
    NSLog (
        @"SKIP: real clangd integration (clangd is not installed); protocol checks still ran");
  if (savedMode)
    [defaults setObject: savedMode forKey: @"YCodeLanguageServerMode"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerMode"];
  if (savedPath)
    [defaults setObject: savedPath forKey: @"YCodeLanguageServerPath"];
  else
    [defaults removeObjectForKey: @"YCodeLanguageServerPath"];
  NSArray *keys = [[defaults dictionaryRepresentation] allKeys];
  NSEnumerator *keyEnumerator = [keys objectEnumerator];
  NSString *key;
  NSString *prefix = [@"YCodeCursorPosition:"
      stringByAppendingString: [directory stringByAppendingString: @"/"]];
  while ((key = [keyEnumerator nextObject]))
    if ([key hasPrefix: prefix])
      [defaults removeObjectForKey: key];
  [savedMode release];
  [savedPath release];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeLanguageServerPreferencesDidChangeNotification
                    object: nil];
}
