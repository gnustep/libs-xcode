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
testInstalledPluginSDK (NSString *workspace)
{
  YCodeLanguageRegistry *languages = [[YCodeLanguageRegistry alloc]
      initWithSearchPaths:
          [NSArray arrayWithObject: [workspace stringByAppendingPathComponent:
                                                  @"Language"]]];
  YCodeLanguage *language = [languages languageForFile: @"example.sdk-source"];
  testAssert ([[language identifier] isEqual: @"sdk-example"],
              @"Installed SDK language bundle loads its executable provider");
  id provider = [language editingProvider];
  NSDictionary *edit = [provider language: language
                               formatText: @"  note  "
                                selection: NSMakeRange (0, 0)];
  testAssert ([[edit objectForKey: @"Text"] isEqual: @"note\n"],
              @"External provider formatting callback is callable");
  edit = [provider language: language
             performCommand: @"uppercase"
                       text: @"note"
                  selection: NSMakeRange (0, 4)];
  testAssert ([[edit objectForKey: @"Text"] isEqual: @"NOTE"],
              @"External provider command callback is callable");
  testAssert (
      [[provider language: language
          indentationForText: @"note"
                   selection: NSMakeRange (4, 0)
                 indentWidth: 3
                    tabWidth: 8
                    usesTabs: NO] isEqual: @"   "],
      @"External provider indentation uses the installed callback contract");
  [languages release];

  YCodeEditorRegistry *editors = [[YCodeEditorRegistry alloc]
      initWithSearchPaths:
          [NSArray
              arrayWithObject: [workspace
                                  stringByAppendingPathComponent: @"Editor"]]];
  NSString *path =
      [workspace stringByAppendingPathComponent: @"example.sdk-note"];
  [@"original" writeToFile: path
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  Class editor = [editors editorClassForFilePath: path];
  testAssert (editor != Nil &&
                  [editor isSubclassOfClass: [YCodeEditorDocument class]],
              @"External editor resolves its superclass from the Ycode host");
  YCodeEditorDocument *document = [[editor alloc] initWithFilePath: path];
  testAssert ([document loadFromFile] &&
                  [[document content] isEqual: @"original"] &&
                  [document editorView] != nil && [document isEditable],
              @"External editor loads a document and supplies its view");
  [document setContent: @"saved from external bundle"];
  testAssert ([document isModified] && [document saveToFile]
                  && ![document isModified] &&
                  [[NSString stringWithContentsOfFile: path
                                             encoding: NSUTF8StringEncoding
                                                error: NULL]
                      isEqual: @"saved from external bundle"],
              @"External editor uses host modification and save handling");
  [document release];
  [editors release];

  YCodeDebuggerRegistry *debuggers = [[YCodeDebuggerRegistry alloc]
      initWithSearchPaths:
          [NSArray arrayWithObject: [workspace stringByAppendingPathComponent:
                                                  @"Debugger"]]];
  id<YCodeDebuggerBackend> backend =
      [debuggers newBackendWithIdentifier: @"org.gnustep.ycode.sdk.debugger"];
  testAssert (
      backend != nil && ![backend isReady]
          && ![backend canPerformAction: YCodeDebuggerRun] &&
          [backend launchCommandForExecutable: @"unused"] == nil,
      @"External debugger skeleton registers without pretending to implement a debugger");
  [backend release];
  [debuggers release];
}

void
testLanguageBundles (NSString *directory)
{
  NSString *resources = [[NSBundle mainBundle] pathForResource: @"Languages"
                                                        ofType: nil];
  YCodeLanguageRegistry *registry = [[YCodeLanguageRegistry alloc]
      initWithSearchPaths: [NSArray arrayWithObject: resources]];
  testAssert (
      [[[registry languageForFile: @"Example.m"] identifier] isEqual: @"objc"],
      @"Load Objective-C from bundled definitions");
  testAssert (
      [[[registry languageForFile: @"Prefix.pch"] identifier] isEqual: @"objc"],
      @"Prefix headers use the Objective-C header language");
  testAssert (
      [[[registry languageForFile: @"Manual.gsdoc"] identifier] isEqual: @"xml"],
      @"GNUstep documentation uses XML highlighting");
  testAssert (
      [[[registry languageForFile: @"Example.C"] identifier] isEqual: @"cpp"] &&
          [[[registry languageForFile: @"Example.c"] identifier] isEqual: @"c"],
      @"Preserve uppercase C distinction");
  testAssert ([[[registry languageForFile: @"GNUmakefile.postamble"] identifier]
                  isEqual: @"make"]
                  && [[[registry languageForFile: @"CMakeLists.txt"] identifier]
                      isEqual: @"cmake"],
              @"Match language filename rules");
  testAssert ([registry languageForFile: @"Unknown.unrecognized"] == nil,
              @"Unknown extension has plain-text fallback");
  testAssert (
      [[[registry languageForFile: @"Example.java"] identifier] isEqual: @"java"]
          && [[[registry languageForFile: @"Example.rb"] identifier]
              isEqual: @"ruby"]
          &&
          [[[registry languageForFile: @"Gemfile"] identifier] isEqual: @"ruby"],
      @"Discover Java and Ruby bundles including Ruby build files");
  YCodeLanguage *python = [registry languageForFile: @"example.py"];
  YCodeLanguage *rust = [registry languageForFile: @"example.rs"];
  testAssert ([[rust identifier] isEqual: @"rust"] &&
                  [[rust indentationStyle] isEqual: @"braces"] &&
                  [[rust lineComment] isEqual: @"//"] &&
                  [[rust completionKeywords] containsObject: @"impl"],
              @"Discover Rust with indentation, commenting, and completion");
  NSString *rustSource
      = @"fn borrow<'a>(value: &'a str) {\n"
         "  let raw = r##\"text \"# // }\n more\"##;\n"
         "  let bytes = br#\"/* } */\"#;\n"
         "  let ch = '}'; let byte = b'}'; let escaped = '\\u{7d}';\n"
         "  let text = b\"} //\"; /* } */ // }\n"
         "  value\n}";
  NSString *rustCode = [rust codeByMaskingLiterals: rustSource];
  testAssert (
      [rustCode length] == [rustSource length] &&
          [rustCode hasPrefix: @"fn borrow<'a>(value: &'a str) {"] &&
          [rustCode hasSuffix: @"  value\n}"] &&
          [[rustCode componentsSeparatedByString: @"}"] count] == 2 &&
          [[rustCode componentsSeparatedByString: @"\n"] count] ==
              [[rustSource componentsSeparatedByString: @"\n"] count],
      @"Rust masks raw strings, characters, and comments but preserves lifetimes");
  NSString *rustNumbers = @"0xffu8 0o77 0b10_01 42usize 1.5f32 1..2";
  testAssert (
      [[rust patternForToken: @"number"]
          numberOfMatchesInString: rustNumbers
                          options: 0
                            range: NSMakeRange (0, [rustNumbers length])]
          == 7,
      @"Rust recognizes numeric bases and suffixes without consuming range dots");
  NSString *source = @"if ready: # }\n  value = \"\"\"[\n)\"\"\"\n  call()";
  NSString *code = [python codeByMaskingLiterals: source];
  testAssert (
      [code length] == [source length] &&
          [code rangeOfString: @"}"].location == NSNotFound &&
          [code rangeOfString: @"["].location == NSNotFound &&
          [code hasSuffix: @"call()"],
      @"Python comments and multiline strings share offset-preserving masking");

  NSString *bundle =
      [directory stringByAppendingPathComponent: @"Custom.ycode-language"];
  NSString *bundleResources =
      [bundle stringByAppendingPathComponent: @"Resources"];
  [[NSFileManager defaultManager] createDirectoryAtPath: bundleResources
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *manifest =
      [bundleResources stringByAppendingPathComponent: @"Language.plist"];
  NSMutableDictionary *definition = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: @"custom", @"Identifier",
                                   [NSArray
                                       arrayWithObjects: @"demo", @"m", nil],
                                   @"Extensions",
                                   [NSDictionary
                                       dictionaryWithObject: @"\\bhello\\b"
                                                     forKey: @"keyword"],
                                   @"Patterns", @"preserve", @"Indentation",
                                   nil];
  NSMutableDictionary *info = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: [NSNumber numberWithInt: 1], @"APIVersion",
                                   [NSArray arrayWithObject: definition],
                                   @"Languages", nil];
  [[NSPropertyListSerialization
      dataWithPropertyList: info
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: NULL] writeToFile: manifest atomically: YES];
  testAssert (
      [registry loadBundleAtPath: bundle] &&
          [[[registry languageForFile: @"file.demo"] identifier]
              isEqual: @"custom"]
          && [[[registry languageForFile: @"file.m"] identifier]
              isEqual: @"custom"],
      @"Install a new language and override an existing extension without editor changes");
  [info setObject: [NSNumber numberWithInt: 99] forKey: @"APIVersion"];
  [[NSPropertyListSerialization
      dataWithPropertyList: info
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: NULL] writeToFile: manifest atomically: YES];
  testAssert (![registry loadBundleAtPath: bundle],
              @"Reject unsupported bundle API version");
  [info setObject: [NSNumber numberWithInt: 1] forKey: @"APIVersion"];
  [definition setObject: [NSDictionary dictionaryWithObject: @"("
                                                    forKey: @"keyword"]
                 forKey: @"Patterns"];
  [[NSPropertyListSerialization
      dataWithPropertyList: info
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: NULL] writeToFile: manifest atomically: YES];
  testAssert (![registry loadBundleAtPath: bundle] &&
                  [[[registry languageForFile: @"file.demo"] identifier]
                      isEqual: @"custom"],
              @"Reject malformed patterns without replacing working language");
  [registry release];

  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: [directory stringByAppendingPathComponent: @"example.py"]
               content: @"if ready: # comment"];
  YCodeTextView *view = (YCodeTextView *)[document textView];
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 400, 300)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setContentView: [document editorView]];
  [window makeFirstResponder: view];
  NSUInteger width = [YCodePreferences controlIndentWidth];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  NSString *spaces = [@"" stringByPaddingToLength: width
                                       withString: @" "
                                  startingAtIndex: 0];
  testAssert ([[view string] hasSuffix: [@"\n" stringByAppendingString: spaces]],
              @"Python suite indentation uses configured spaces after colon");
  [document setContent: @"value = 'if ready:'"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert ([[view string] hasSuffix: @"'\n"],
              @"A colon inside a Python string does not indent");
  [document setContent: @"  first()\r\n\r\n  second()\r\nthird()"];
  [view setSelectedRange: NSMakeRange (
                             0,
                             [[view string] rangeOfString: @"third"].location)];
  NSString *original = [[view string] copy];
  NSUndoManager *undo = [view undoManager];
  [undo removeAllActions];
  [undo beginUndoGrouping];
  [view toggleLineComment: nil];
  [undo endUndoGrouping];
  testAssert (
      [[view string] isEqual: @"  # first()\r\n\r\n  # second()\r\nthird()"] &&
          [document isModified],
      @"Comment selection uses provider marker, preserves CRLF and marks document modified");
  [undo undo];
  testAssert ([[view string] isEqual: original],
              @"Commenting lines is one undoable edit");
  [undo redo];
  [view setSelectedRange: NSMakeRange (
                             0,
                             [[view string] rangeOfString: @"third"].location)];
  [view toggleLineComment: nil];
  testAssert ([[view string] isEqual: original],
              @"Uncomment restores selected lines");
  [original release];
  [view setFilePath: @"Example.java"];
  [document setContent: @"if (ready)"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert ([[view string] hasSuffix: [@"\n" stringByAppendingString: spaces]],
              @"Java control statements use configured indentation");
  [document setContent: @"class Example {"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  [view insertText: @"}"];
  testAssert ([[view string] isEqual: @"class Example {\n}"],
              @"Java closing brace aligns with its opening line");
  [view setFilePath: @"Example.rb"];
  [document setContent: @"class Example"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  [view insertText: @"def work"];
  [view insertNewline: nil];
  testAssert (
      [[view string] hasSuffix: [spaces stringByAppendingString: spaces]],
      @"Ruby nested blocks indent by configured spaces");
  [view insertText: @"end"];
  testAssert (
      [[view string] hasSuffix: [spaces stringByAppendingString: @"end"]],
      @"Ruby end aligns with def");
  [view insertNewline: nil];
  [view insertText: @"end"];
  testAssert ([[view string] hasSuffix: @"\nend"],
              @"Ruby outer end aligns with class");
  [view insertNewline: nil];
  testAssert ([[view string] hasSuffix: @"end\n"],
              @"Ruby does not indent after end");
  [document setContent: @"if ready"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  [view insertText: @"else"];
  testAssert ([[view string] isEqual: @"if ready\nelse"],
              @"Ruby else aligns with if");
  [view insertNewline: nil];
  testAssert ([[view string] hasSuffix: [@"\n" stringByAppendingString: spaces]],
              @"Ruby else body indents again");
  [document setContent: @"items.each do |item|"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert ([[view string] hasSuffix: spaces], @"Ruby do block indents");
  [view setFilePath: @"notes.unknown"];
  [document setContent: @"  if (ready)"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"  if (ready)\n  "],
      @"Plain text preserves indentation without applying C control rules");
  [window close];
  [window release];
  [document release];
}
