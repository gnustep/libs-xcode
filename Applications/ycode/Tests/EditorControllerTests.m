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
testProjectBuildSettings (NSString *directory)
{
  NSString *root =
      [directory stringByAppendingPathComponent: @"Project Settings Fixture"];
  YCodeProject *project =
      [YCodeProject createNewProjectAtPath: root
                                      name: @"SettingsFixture"
                                      type: @"Xcode"
                               productType: @"Tool"];
  testAssert (project != nil, @"Create an Xcode project for settings editing");
  if (!project)
    return;
  NSString *path = [[project projectPath]
      stringByAppendingPathComponent: @"project.pbxproj"];
  NSMutableDictionary *raw = [NSPropertyListSerialization
      propertyListWithData: [NSData dataWithContentsOfFile: path]
                   options: NSPropertyListMutableContainersAndLeaves
                    format: NULL
                     error: NULL];
  NSMutableDictionary *objects = [raw objectForKey: @"objects"];
  NSDictionary *future =
      [NSDictionary dictionaryWithObjectsAndKeys: @"PBXFutureObject", @"isa",
                                                 @"keep me", @"value", nil];
  [objects setObject: future forKey: @"FUTURE_OBJECT"];
  [raw writeToFile: path atomically: YES];
  YCodeProjectSettings *settings =
      [[YCodeProjectSettings alloc] initWithProject: project];
  testAssert ([settings reload],
              @"Settings loads project and target configurations");
  NSPopUpButton *scope = [settings valueForKey: @"_scope"];
  NSPopUpButton *configuration = [settings valueForKey: @"_configuration"];
  NSPopUpButton *mode = [settings valueForKey: @"_mode"];
  testAssert ([scope numberOfItems] == 2 &&
                  [configuration itemWithTitle: @"Debug"] != nil &&
                  [configuration indexOfSelectedItem] >= 0,
              @"Settings offers project/target and the saved configurations");
  [configuration selectItemWithTitle: @"Debug"];
  [configuration sendAction: [configuration action] to: [configuration target]];
  testAssert ([settings setSetting: @"CLANG_ENABLE_OBJC_ARC" value: @"YES"],
              @"Project ARC override can be set");
  NSArray *paths =
      [NSArray arrayWithObjects: @"$(inherited)", @"Directory With Spaces",
                                @"a\"b\\c", nil];
  [settings setSetting: @"HEADER_SEARCH_PATHS" value: paths];
  [settings setSetting: @"CUSTOM_FLAGS"
                 value: @"$(inherited) -DTEST=\"two words\""];
  [scope selectItemAtIndex: 1];
  [scope sendAction: [scope action] to: [scope target]];
  testAssert (
      [configuration itemWithTitle: @"Release"] != nil,
      @"Target Release configuration is available independently of project configurations");
  [settings setSetting: @"CLANG_ENABLE_OBJC_ARC" value: @"NO"];
  [settings setSetting: @"CLANG_ENABLE_OBJC_ARC" value: nil];
  NSString *targetID = [[configuration selectedItem] representedObject];
  id releaseBefore = [[[[[project project] targets] objectAtIndex: 0]
      buildConfigurationList] configurationWithName: @"Release"];
  NSDictionary *releaseSettings = [[releaseBefore buildSettings] copy];
  testAssert ([settings save], @"Settings saves the project atomically");
  NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile: path];
  testAssert (
      [[[saved objectForKey: @"objects"] objectForKey: @"FUTURE_OBJECT"]
          isEqual: future]
          &&
          [[[saved objectForKey: @"objects"] allKeys] count] == [objects count],
      @"Settings preserves unknown objects and all project identifiers");
  XCBuildConfiguration *projectDebug = [[[project project]
      buildConfigurationList] configurationWithName: @"Debug"];
  XCBuildConfiguration *targetDebug =
      [[[[[project project] targets] objectAtIndex: 0] buildConfigurationList]
          configurationWithName: @"Debug"];
  testAssert (
      [[[projectDebug buildSettings] objectForKey: @"HEADER_SEARCH_PATHS"]
          isEqual: paths]
          && [[[targetDebug
              buildSettingsInheritingFrom: [projectDebug buildSettings]]
              objectForKey: @"CLANG_ENABLE_OBJC_ARC"] isEqual: @"YES"]
          && [[releaseBefore buildSettings] isEqual: releaseSettings],
      @"Save updates the live build model, preserves lists and inheritance, and isolates configurations");
  [releaseSettings release];
  [mode selectItemAtIndex: 1];
  [mode sendAction: [mode action] to: [mode target]];
  testAssert ([[settings valueForKey: @"_keys"] containsObject: @"CUSTOM_FLAGS"],
              @"Advanced mode includes inherited custom keys");
  [settings setSetting: @"PRODUCT_NAME" value: @"ChangedProduct"];
  [mode selectItemAtIndex: 2];
  [mode sendAction: [mode action] to: [mode target]];
  NSTextView *source = [settings valueForKey: @"_source"];
  testAssert ([[source string] rangeOfString: @"ChangedProduct"].location
                  != NSNotFound,
              @"Switching to Source includes unsaved form edits");
  NSString *valid = [[settings sourceText] copy];
  [source setString: @"{ malformed"];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSTextDidChangeNotification
                    object: source];
  [mode selectItemAtIndex: 0];
  [mode sendAction: [mode action] to: [mode target]];
  testAssert (
      [mode indexOfSelectedItem] == 2 && ![settings save] &&
          [[source string] isEqual: @"{ malformed"],
      @"Invalid Source remains editable and cannot replace the project");
  [source
      setString: [valid stringByReplacingOccurrencesOfString: @"ChangedProduct"
                                                 withString: @"SourceProduct"]];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSTextDidChangeNotification
                    object: source];
  testAssert (
      [settings save] &&
          [[[targetDebug buildSettings] objectForKey: @"PRODUCT_NAME"]
              isEqual: @"SourceProduct"],
      @"Validated Source changes update the selected target in the live model");
  testAssert (
      ![settings
          acceptSource:
              [valid
                  stringByReplacingOccurrencesOfString: @"FUTURE_OBJECT"
                                            withString: @"BROKEN_REFERENCE"]],
      @"Source cannot alter the project object graph");
  [valid release];
  [mode selectItemAtIndex: 0];
  [mode sendAction: [mode action] to: [mode target]];
  [settings setSetting: @"OTHER_LDFLAGS" value: @"$(inherited) -lExample"];
  NSData *before = [NSData dataWithContentsOfFile: path];
  NSMutableData *external = [NSMutableData dataWithData: before];
  [external appendData: [@"\n// external change\n"
                           dataUsingEncoding: NSUTF8StringEncoding]];
  [external writeToFile: path atomically: YES];
  testAssert (
      ![settings save] &&
          [[NSData dataWithContentsOfFile: path] isEqual: external],
      @"External project edits are never overwritten by a settings draft");
  [before writeToFile: path atomically: YES];
  [project updateChangeCount: NSChangeDone];
  testAssert (![settings save],
              @"Unsaved project structure cannot be overwritten by settings");
  [project updateChangeCount: NSChangeCleared];
  answerCloseAlert (NSAlertThirdButtonReturn);
  testAssert (![settings canClose], @"Cancel preserves unsaved settings");
  answerCloseAlert (NSAlertFirstButtonReturn);
  testAssert ([settings canClose], @"Save on close persists valid settings");
  NSDictionary *targetSaved =
      [[[NSDictionary dictionaryWithContentsOfFile: path]
          objectForKey: @"objects"] objectForKey: targetID];
  testAssert (
      [[[targetSaved objectForKey: @"buildSettings"]
          objectForKey: @"OTHER_LDFLAGS"] isEqual: @"$(inherited) -lExample"],
      @"Link flags retain inherited expressions on disk");
  NSTextField *keyField = [settings valueForKey: @"_key"];
  NSTextView *valueField = [settings valueForKey: @"_value"];
  [valueField setString: @"value without a key"];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSTextDidChangeNotification
                    object: valueField];
  [configuration selectItemWithTitle: @"Release"];
  [configuration sendAction: [configuration action] to: [configuration target]];
  testAssert (
      [[configuration titleOfSelectedItem] isEqual: @"Debug"],
      @"An incomplete setting keeps the original configuration selected");
  [keyField setStringValue: @"UI_TYPED_VALUE"];
  [valueField setString: @"value with spaces and $(inherited)"];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSControlTextDidChangeNotification
                    object: keyField];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSTextDidChangeNotification
                    object: valueField];
  [configuration selectItemWithTitle: @"Release"];
  [configuration sendAction: [configuration action] to: [configuration target]];
  testAssert (
      [settings save] &&
          [[[targetDebug buildSettings] objectForKey: @"UI_TYPED_VALUE"]
              isEqual: @"value with spaces and $(inherited)"]
          && [[releaseBefore buildSettings] objectForKey: @"UI_TYPED_VALUE"]
                 == nil,
      @"Changing configuration retains typed values in their original configuration");
  [configuration selectItemWithTitle: @"Debug"];
  [configuration sendAction: [configuration action] to: [configuration target]];
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--project-settings-screenshot"])
    {
      [settings show];
      NSView *view = [[settings valueForKey: @"_panel"] contentView];
      [[view window] display];
      NSBitmapImageRep *bitmap =
          [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
      [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: @"/tmp/ycode-project-settings.png"
           atomically: YES];
    }
  [project showBuildSettings];
  YCodeProjectSettings *ownedSettings =
      [project valueForKey: @"_buildSettingsEditor"];
  [ownedSettings setSetting: @"CUSTOM_CLOSE_CHECK" value: @"YES"];
  answerCloseAlert (NSAlertThirdButtonReturn);
  testAssert (![project canCloseDocument],
              @"Project closure reviews its settings draft");
  answerCloseAlert (NSAlertSecondButtonReturn);
  testAssert ([project canCloseDocument],
              @"Discarding the settings draft permits project closure");
  [ownedSettings close];
  [settings close];
  [settings release];
  [project stopWatchingFiles];
}

void
testCloseModifiedFiles (NSString *directory)
{
  [NSApp finishLaunching];
  [NSApp activateIgnoringOtherApps: YES];
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *path = [directory stringByAppendingPathComponent: @"Closing.m"];
  [@"saved" writeToFile: path
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project makeWindowControllers];
  [[[project windowControllers] objectAtIndex: 0] showWindow: nil];
  YCodeEditorController *editor = [project editorController];
  [editor openFile: path];
  YCodeEditorDocument *file = [editor currentDocument];
  [file insertText: @"edit " atLocation: 0];
  answerCloseAlert (NSAlertThirdButtonReturn);
  testAssert (
      ![project canCloseDocument] && [file isModified],
      @"Cancel blocks project closure when a source file has unsaved edits");
  answerCloseAlert (NSAlertSecondButtonReturn);
  testAssert (
      [project canCloseDocument] && [file isModified] &&
          [[NSString stringWithContentsOfFile: path
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"saved"],
      @"Don't Save permits closure without writing the file or discarding edits prematurely");
  answerCloseAlert (NSAlertFirstButtonReturn);
  testAssert (
      [project canCloseDocument] && ![file isModified] &&
          [[NSString stringWithContentsOfFile: path
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"edit saved"],
      @"Save writes the edited source before permitting project closure");
  [file insertText: @"more " atLocation: 0];
  NSDocumentController *documents =
      [NSDocumentController sharedDocumentController];
  [documents addDocument: project];
  AppController *app = [AppController new];
  answerCloseAlert (NSAlertThirdButtonReturn);
  testAssert (
      [app applicationShouldTerminate: NSApp] == NSTerminateCancel,
      @"Quit reviews source edits even when project metadata is unchanged");
  answerCloseAlert (NSAlertFirstButtonReturn);
  testAssert ([app applicationShouldTerminate: NSApp] == NSTerminateNow
                  && ![file isModified],
              @"Quit saves modified files before allowing termination");
  [documents removeDocument: project];
  [app release];
  [project close];
  [project release];
}

void
testQuitRunningProjects (NSString *directory)
{
#ifndef _WIN32
  NSDocumentController *documents =
      [NSDocumentController sharedDocumentController];
  YCodeProject *first = [YCodeProject new];
  YCodeProject *second = [YCodeProject new];
  [first
      setProjectPath: [directory
                         stringByAppendingPathComponent: @"First.xcodeproj"]];
  [second
      setProjectPath: [directory
                         stringByAppendingPathComponent: @"Second.xcodeproj"]];
  [documents addDocument: first];
  [documents addDocument: second];
  YCodeBuildSystem *firstBuild = [first buildSystem];
  YCodeBuildSystem *secondBuild = [second buildSystem];
  [firstBuild setValue: [NSNumber numberWithInt: YCodeBuildStatusRunning]
                forKey: @"_status"];
  [secondBuild setValue: [NSNumber numberWithInt: YCodeBuildStatusBuilding]
                 forKey: @"_status"];
  testAssert ([firstBuild runCommand: @"/bin/sleep"
                       withArguments: [NSArray arrayWithObject: @"30"]]
                  && [secondBuild runCommand: @"/bin/sleep"
                               withArguments: [NSArray arrayWithObject: @"30"]],
              @"Quit fixtures launch live project subprocesses");
  NSTask *firstTask =
      [[firstBuild valueForKeyPath: @"_command._currentTask"] retain];
  NSTask *secondTask =
      [[secondBuild valueForKeyPath: @"_command._currentTask"] retain];
  AppController *app = [AppController new];
  answerCloseAlert (NSAlertFirstButtonReturn);
  testAssert (
      [app applicationShouldTerminate: NSApp] == NSTerminateCancel &&
          [firstTask isRunning] && [secondTask isRunning],
      @"Cancel Quit leaves running programs and builds alive across projects");
  answerCloseAlert (NSAlertSecondButtonReturn);
  testAssert ([app applicationShouldTerminate: NSApp] == NSTerminateNow,
              @"Terminate and Quit permits application termination");
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
  while (([firstBuild isBusy] || [secondBuild isBusy]) &&
         [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert (![firstTask isRunning] && ![secondTask isRunning],
              @"Terminate and Quit stops subprocesses in every project");
  testAssert ([app applicationShouldTerminate: NSApp] == NSTerminateNow,
              @"Completed processes do not trigger another quit prompt");
  [firstBuild stop];
  [secondBuild stop];
  [firstTask release];
  [secondTask release];
  [documents removeDocument: first];
  [documents removeDocument: second];
  [first close];
  [second close];
  [first release];
  [second release];
  [app release];
#endif
}

void
testFindReplace (NSString *directory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *path = [directory stringByAppendingPathComponent: @"Find.m"];
  [@"One one ONE\n[one] café café" writeToFile: path
                                    atomically: YES
                                      encoding: NSUTF8StringEncoding
                                         error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project makeWindowControllers];
  YCodeEditorController *editor = [project editorController];
  [editor openFile: path];
  YCodeEditorDocument *document = [editor currentDocument];
  NSTextView *view = [document textView];
  [view setSelectedRange: NSMakeRange (0, 3)];
  [editor findInFile: nil];
  NSPanel *panel = [editor valueForKeyPath: @"_findController._findPanel"];
  NSTextField *find = [editor valueForKeyPath: @"_findController._findField"];
  NSTextField *replace =
      [editor valueForKeyPath: @"_findController._replaceField"];
  NSButton *caseSensitive =
      [editor valueForKeyPath: @"_findController._findCaseSensitive"];
  NSButton *wrap = [editor valueForKeyPath: @"_findController._findWrap"];
  testAssert ([panel isVisible] && [[find stringValue] isEqual: @"One"],
              @"Find opens a modeless panel seeded with selected text");
  NSString *screenshot = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_FIND_PANEL_IMAGE"];
  if ([screenshot length])
    {
      [[panel contentView] lockFocus];
      NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
          initWithFocusedViewRect: [[panel contentView] bounds]];
      [[panel contentView] unlockFocus];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: screenshot
           atomically: YES];
      [bitmap release];
    }
  [[[editor valueForKeyPath: @"_findController._findButtons"] objectAtIndex: 1]
      performClick: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (4, 3)),
              @"Find next ignores case by default");
  [editor findPrevious: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (0, 3)),
              @"Find previous selects preceding match");
  [editor findPrevious: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (13, 3)),
              @"Find previous wraps to last match");
  [editor findNext: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (0, 3)),
              @"Find next wraps to first match");
  [caseSensitive setState: NSOnState];
  [find setStringValue: @"ONE"];
  [editor findNext: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (8, 3)),
              @"Case-sensitive search selects exact case");
  [wrap setState: NSOffState];
  [editor findNext: nil];
  testAssert (
      NSEqualRanges ([view selectedRange], NSMakeRange (8, 3)) &&
          [[[editor valueForKeyPath: @"_findController._findStatus"]
              stringValue] isEqual: @"No match found."],
      @"No-wrap search preserves selection when no following match exists");
  testAssert (![document isModified] && ![project isDocumentEdited],
              @"Searching does not modify files or project");
  [replace setStringValue: @"two"];
  [editor replaceMatch: nil];
  testAssert ([[view string] hasPrefix: @"One one two"] &&
                  [document isModified],
              @"Replace edits selected match");
  [[view undoManager] undo];
  testAssert ([[view string] hasPrefix: @"One one ONE"]
                  && ![document isModified],
              @"Replace can be undone to saved text");
  [[view undoManager] redo];
  testAssert ([[view string] hasPrefix: @"One one two"],
              @"Replacement supports redo");
  [find setStringValue: @"one"];
  [caseSensitive setState: NSOffState];
  [replace setStringValue: @"oneone"];
  [wrap setState: NSOnState];
  [editor replaceAll: nil];
  testAssert (
      [[view string] isEqual: @"oneone oneone two\n[oneone] café café"],
      @"Replace All handles replacement containing the search term without looping");
  [[view undoManager] undo];
  testAssert ([[view string] isEqual: @"One one two\n[one] café café"],
              @"Replace All is one undo operation");
  [find setStringValue: @"[one]"];
  [replace setStringValue: @""];
  [editor replaceAll: nil];
  testAssert ([[view string] isEqual: @"One one two\n café café"],
              @"Search is literal and empty replacement deletes matches");
  [find setStringValue: @"café"];
  [replace setStringValue: @"茶"];
  [editor replaceAll: nil];
  testAssert ([[view string] hasSuffix: @"茶 茶"],
              @"Replace All handles Unicode text");
  NSString *before = [[view string] copy];
  [find setStringValue: @""];
  [editor replaceAll: nil];
  testAssert ([[view string] isEqual: before],
              @"Empty search never changes text");
  [before release];
  [find setStringValue: @"one"];
  [replace setStringValue: @"new"];
  [view setSelectedRange: NSMakeRange (0, 3)];
  [editor replaceAndFind: nil];
  testAssert ([[view string] hasPrefix: @"new one"]
                  && NSEqualRanges ([view selectedRange], NSMakeRange (4, 3)),
              @"Replace and Find advances to the next match");
  NSString *other = [directory stringByAppendingPathComponent: @"Other.md"];
  [@"one" writeToFile: other
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  [editor openFile: other];
  [editor replaceAll: nil];
  testAssert (
      [[[editor currentDocument] content] isEqual: @"new"] &&
          [[document content] hasPrefix: @"new one"],
      @"The panel follows the active tab without changing the previous file");
  [editor setCurrentDocument: nil];
  [editor replaceAll: nil];
  testAssert (![[[editor valueForKeyPath: @"_findController._findButtons"]
                  objectAtIndex: 0] isEnabled],
              @"Find controls are disabled when no text document is active");
  [project close];
  testAssert (![panel isVisible], @"Closing the project hides its find panel");
  [project release];
}

void
testFileModificationTracking (NSString *directory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project makeWindowControllers];
  YCodeWindowController *controller =
      [[project windowControllers] objectAtIndex: 0];
  NSWindow *window = [controller window];
  YCodeEditorController *editor = [project editorController];
  NSUndoManager *uiUndo = [window undoManager];
  [uiUndo beginUndoGrouping];
  [[uiUndo prepareWithInvocationTarget: window] setTitle: [window title]];
  [uiUndo endUndoGrouping];
  testAssert (![project isDocumentEdited] && ![window isDocumentEdited],
              @"UI undo groups do not mark the project changed");
  [uiUndo removeAllActions];
  NSArray *names = [NSArray arrayWithObjects: @"main.m", @"README.md", nil];
  NSEnumerator *enumerator = [names objectEnumerator];
  NSString *name;
  while ((name = [enumerator nextObject]) != nil)
    {
      NSString *path = [directory stringByAppendingPathComponent: name];
      [@"original\n" writeToFile: path
                      atomically: YES
                        encoding: NSUTF8StringEncoding
                           error: NULL];
      testAssert ([editor openFile: path], @"Open modification fixture");
      YCodeEditorDocument *file = [editor currentDocument];
      NSTextView *text = [file textView];
      NSTabViewItem *fileTab = [[editor tabView] selectedTabViewItem];
      testAssert ([[fileTab label] isEqual: name],
                  @"Unmodified file tab has no marker");
      [file applySyntaxHighlighting];
      [text didChangeText];
      [controller buildSystem: [project buildSystem]
             didReceiveOutput: @"Build output\n"];
      [controller buildSystem: nil
          didReceiveDebuggerOutput: @"Debugger output\n"];
      testAssert (
          ![file isModified] && ![window isDocumentEdited],
          @"Opening, highlighting, and output leave unchanged files clean");
      NSUndoManager *undo = [text undoManager];
      testAssert (undo != uiUndo,
                  @"File undo history is isolated from UI fields");
      [undo beginUndoGrouping];
      [text setSelectedRange: NSMakeRange (0, 0)];
      [text insertText: @"edit "];
      [undo endUndoGrouping];
      testAssert (
          [file isModified] && [window isDocumentEdited]
              && ![project isDocumentEdited],
          @"Source and supporting file edits mark the window without dirtying project metadata");
      testAssert (
          [[fileTab label] isEqual: [@"* " stringByAppendingString: name]],
          @"Modified file tab prefixes its name with an asterisk");
      [undo undo];
      testAssert (![file isModified] && ![window isDocumentEdited],
                  @"Undoing to saved text clears the edited indicator");
      testAssert ([[fileTab label] isEqual: name],
                  @"Undo to saved content clears the tab marker");
      [undo redo];
      testAssert ([file isModified] && [window isDocumentEdited],
                  @"Redo marks the file changed again");
      testAssert ([[fileTab label] hasPrefix: @"* "],
                  @"Redo restores the tab marker");
      testAssert ([file saveToFile] && ![file isModified]
                      && ![window isDocumentEdited],
                  @"Saving clears file and window modification state");
      testAssert ([[fileTab label] isEqual: name],
                  @"Saving clears the tab marker");
      [text didChangeText];
      testAssert (![file isModified], @"Saving updates the text baseline");
      [file setContent: @"replacement\n"];
      [file setModified: YES];
      testAssert ([file isModified],
                  @"Replacing content does not replace the saved baseline");
      [file saveToFile];
      [editor closeFile: path];
    }
  [project close];
  [project release];
}

void
testTranscriptCopy (void)
{
  [NSApp finishLaunching];
  [NSApp activateIgnoringOtherApps: YES];
  NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
  NSMutableDictionary *saved = [NSMutableDictionary dictionary];
  NSEnumerator *types = [[pasteboard types] objectEnumerator];
  NSString *type;
  while ((type = [types nextObject]) != nil)
    {
      NSData *data = [pasteboard dataForType: type];
      if (data)
        [saved setObject: data forKey: type];
    }
  YCodeWindowController *controller = [YCodeWindowController new];
  [controller setBottomPanelVisible: YES];
  [controller showWindow: nil];
  [[controller window] makeKeyAndOrderFront: nil];
  NSArray *keys =
      [NSArray arrayWithObjects: @"_consoleTextView",
                                @"_debuggerPane._debuggerTextView", nil];
  NSArray *tabs = [NSArray arrayWithObjects: @"console", @"debugger", nil];
  NSUInteger i;
  for (i = 0; i < [keys count]; i++)
    {
      [[controller valueForKey: @"_bottomTabView"]
          selectTabViewItemWithIdentifier: [tabs objectAtIndex: i]];
      NSTextView *view = [controller valueForKeyPath: [keys objectAtIndex: i]];
      [view setString: @"Copy this output\nsecond line\n"];
      testAssert (![view isEditable] && [view isSelectable],
                  @"Both output panes are selectable but read-only");
      [[controller window] makeFirstResponder: view];
      [view setSelectedRange: NSMakeRange (0, 4)];
      [NSApp sendAction: @selector (copy:) to: nil from: nil];
      testAssert (
          [[pasteboard stringForType: NSStringPboardType] isEqual: @"Copy"],
          @"Edit Copy routes to the selected output pane");
      [view setSelectedRange: NSMakeRange (5, 4)];
      [[view menu] update];
      [[view menu] performActionForItemAtIndex: 0];
      testAssert (
          [[pasteboard stringForType: NSStringPboardType] isEqual: @"this"],
          @"Output context menu copies the selected text");
      NSEvent *select =
          [NSEvent keyEventWithType: NSKeyDown
                                 location: NSZeroPoint
                            modifierFlags: NSControlKeyMask
                                timestamp: 0
                             windowNumber: [[controller window] windowNumber]
                                  context: nil
                               characters: @"a"
              charactersIgnoringModifiers: @"a"
                                isARepeat: NO
                                  keyCode: 0];
      [view keyDown: select];
      NSEvent *copy =
          [NSEvent keyEventWithType: NSKeyDown
                                 location: NSZeroPoint
                            modifierFlags: NSControlKeyMask
                                timestamp: 0
                             windowNumber: [[controller window] windowNumber]
                                  context: nil
                               characters: @"c"
              charactersIgnoringModifiers: @"c"
                                isARepeat: NO
                                  keyCode: 0];
      [view keyDown: copy];
      testAssert (
          [[pasteboard stringForType: NSStringPboardType]
              isEqual: [view string]],
          @"Ctrl+A and Ctrl+C copy the complete transcript without editing it");
    }
  [controller close];
  [controller release];
  [pasteboard declareTypes: [saved allKeys] owner: nil];
  types = [saved keyEnumerator];
  while ((type = [types nextObject]) != nil)
    [pasteboard setData: [saved objectForKey: type] forType: type];
}

void
testBreakpointFileTypes (void)
{
  YCodeProject *project = [YCodeProject new];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  YCodeDebugger *debugger = [[project buildSystem] debugger];
  [debugger receiveData: [@"(gdb)\n*running,thread-id=\"all\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  NSArray *files = [NSArray
      arrayWithObjects: @"Example.m", @"Example.mm", @"Example.cpp",
                       @"Example.h", @"Example.hpp", @"Example.hxx",
                       @"Info.plist", @"README.md", @"GNUmakefile", nil];
  NSUInteger index;
  for (index = 0; index < [files count]; index++)
    {
      NSString *file = [@"/tmp/YcodeBreakpointTypes"
          stringByAppendingPathComponent: [files objectAtIndex: index]];
      BOOL allowed = index < 3;
      YCodeEditorDocument *document =
          [[YCodeEditorDocument alloc] initWithFilePath: file
                                                content: @"first line\n"];
      [[project editorController] setCurrentDocument: document];
      [[document textView] setSelectedRange: NSMakeRange (0, 0)];
      testAssert (
          [window validateDebuggerAction: @selector (toggleBreakpoint:) tag: 0]
              == allowed,
          [NSString
              stringWithFormat: @"Breakpoint menu eligibility for %@", file]);
      [window toggleBreakpoint: nil];
      testAssert (
          [debugger breakpointStateAtFile: file line: 1]
              == (allowed ? YCodeBreakpointEnabled : YCodeBreakpointNone),
          @"Breakpoint menu action rejects headers and non-source files");
      [debugger toggleBreakpointAtFile: file line: 2];
      testAssert (
          [debugger breakpointStateAtFile: file line: 2]
              == (allowed ? YCodeBreakpointEnabled : YCodeBreakpointNone),
          @"Debugger also enforces source-only breakpoint creation");
      YCEditorRulerView *ruler
          = (YCEditorRulerView *)[[document scrollView] verticalRulerView];
      [ruler setDebugger: debugger file: file active: YES];
      testAssert (
          [ruler debugGutterVisible] == allowed,
          @"Breakpoint gutter is hidden for headers and non-source files even during debugging");
      [[project editorController] setCurrentDocument: nil];
      [document release];
    }
  NSString *storage = [[NSProcessInfo processInfo] globallyUniqueString];
  [[NSUserDefaults standardUserDefaults]
      setObject: [NSArray arrayWithObjects: @"/tmp/Example.m:1",
                                          @"/tmp/Example.h:1",
                                          @"/tmp/Info.plist:1", nil]
         forKey: storage];
  [debugger setBreakpointStorageKey: storage];
  testAssert (
      [debugger breakpointStateAtFile: @"/tmp/Example.m" line: 1]
              == YCodeBreakpointEnabled
          && [debugger breakpointStateAtFile: @"/tmp/Example.h" line: 1]
                 == YCodeBreakpointNone
          && [debugger breakpointStateAtFile: @"/tmp/Info.plist" line: 1]
                 == YCodeBreakpointNone,
      @"Restoring saved breakpoints skips headers and non-source files");
  [debugger setBreakpointStorageKey: nil];
  [[NSUserDefaults standardUserDefaults] removeObjectForKey: storage];
  [window setProject: nil];
  [window close];
  [window release];
  [project release];
}

void
testDebugSessionGutter (NSString *directory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *path =
      [directory stringByAppendingPathComponent: @"GormClassManager.m"];
  [@"int main(void) { return 0; }\n" writeToFile: path
                                      atomically: YES
                                        encoding: NSUTF8StringEncoding
                                           error: NULL];
  YCodeProject *project = [YCodeProject new];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  testAssert ([[project editorController] openFile: path],
              @"Open source before starting a debug session");
  YCodeBuildSystem *build = [project buildSystem];
  YCodeEditorDocument *document = [[project editorController] currentDocument];
  YCEditorRulerView *ruler = (id)[[document scrollView] verticalRulerView];
  testAssert (![[build debugger] isReady] && ![ruler debugGutterVisible],
              @"Source starts without a debugger gutter");
  [build setValue: [NSNumber numberWithBool: YES] forKey: @"_debugging"];
  [window buildSystemDidStartRun: build];
  testAssert (
      [ruler debugGutterVisible] && [[document scrollView] rulersVisible],
      @"Starting debugging reveals the gutter before the debugger is ready");
  [[build debugger] reset];
  testAssert ([ruler debugGutterVisible],
              @"Debugger initialization preserves the active session gutter");
  [build setValue: [NSNumber numberWithBool: NO] forKey: @"_debugging"];
  [window buildSystemDidFinishRun: build];
  testAssert (![ruler debugGutterVisible],
              @"A failed or finished debug launch hides the empty gutter");
  [window buildSystemDidStartRun: build];
  testAssert (![ruler debugGutterVisible],
              @"A normal Run does not enable the debugger gutter");
  [window setProject: nil];
  [window close];
  [window release];
  [project release];
}

void
testHiddenRulersDebugGutter (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved = [[defaults objectForKey: @"YCodeHideEditorRulers"] retain];
  [defaults setBool: YES forKey: @"YCodeHideEditorRulers"];
  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: @"Gutter.m"
               content: @"first line\nsecond line\n"];
  YCodeDebugger *debugger =
      [[YCodeDebugger alloc] initWithBackendIdentifier: @"gdb"];
  NSScrollView *scroll = [document scrollView];
  YCEditorRulerView *ruler = (YCEditorRulerView *)[scroll verticalRulerView];
  testAssert (![scroll rulersVisible],
              @"Hidden rulers stay hidden outside debugging");
  [ruler setDebugger: debugger file: @"Gutter.m" active: YES];
  testAssert (
      [scroll rulersVisible] && [scroll hasVerticalRuler]
          && ![scroll hasHorizontalRuler] && [ruler debugGutterVisible] &&
          [ruler ruleThickness] == 22,
      @"Debugging shows a breakpoint-only gutter while line and column rulers remain hidden");
  [defaults setBool: NO forKey: @"YCodeHideEditorRulers"];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorRulersDidChange"
                    object: nil];
  testAssert (
      [scroll hasHorizontalRuler] && [ruler ruleThickness] == 72,
      @"Enabling rulers adds line numbers alongside the debugger gutter");
  [defaults setBool: YES forKey: @"YCodeHideEditorRulers"];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorRulersDidChange"
                    object: nil];
  testAssert ([scroll rulersVisible] && ![scroll hasHorizontalRuler] &&
                  [ruler ruleThickness] == 22,
              @"Turning rulers off during debugging preserves the gutter");
  [ruler setDebugger: nil file: @"Gutter.m" active: NO];
  testAssert (![scroll rulersVisible],
              @"Stopping debugging restores the hidden-ruler layout");
  [document release];
  [debugger release];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeHideEditorRulers"];
  else
    [defaults removeObjectForKey: @"YCodeHideEditorRulers"];
  [saved release];
  [defaults synchronize];
}
