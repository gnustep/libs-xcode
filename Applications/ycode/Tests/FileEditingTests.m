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

static void
waitForExternalFile (YCodeEditorDocument *document, NSString *content,
                     BOOL conflict)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 3];
  while ([deadline timeIntervalSinceNow] > 0)
    {
      if ([[document content] isEqual: content] &&
          [document hasExternalChanges] == conflict)
        return;
      [[NSRunLoop currentRunLoop]
          runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }
}

void
testExternalFileChanges (NSString *temporaryDirectory)
{
  [NSApp finishLaunching];
  [NSApp activateIgnoringOtherApps: YES];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *directory =
      [temporaryDirectory stringByAppendingPathComponent: @"Watched Files"];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *path = [directory stringByAppendingPathComponent: @"Example.m"];
  [@"original\n" writeToFile: path
                  atomically: YES
                    encoding: NSUTF8StringEncoding
                       error: NULL];
  YCodeEditorController *editor = [YCodeEditorController new];
  [editor setTabView: AUTORELEASE ([[YCodeEditorTabView alloc]
                         initWithFrame: NSMakeRect (0, 0, 600, 400)])];
  testAssert ([editor openFile: path],
              @"Open text file for event-driven reload");
  YCodeEditorDocument *document = [editor currentDocument];
  [[document textView] setSelectedRange: NSMakeRange (2, 2)];
  [@"external in-place\n" writeToFile: path
                           atomically: NO
                             encoding: NSUTF8StringEncoding
                                error: NULL];
  waitForExternalFile (document, @"external in-place\n", NO);
  testAssert (
      [[document content] isEqual: @"external in-place\n"]
          && ![document isModified],
      @"OS notification reloads an in-place edit without dirtying the file");
  testAssert (
      NSEqualRanges ([[document textView] selectedRange], NSMakeRange (2, 2)),
      @"External reload preserves selection");
  [@"atomic replacement\n" writeToFile: path
                            atomically: YES
                              encoding: NSUTF8StringEncoding
                                 error: NULL];
  waitForExternalFile (document, @"atomic replacement\n", NO);
  testAssert ([[document content] isEqual: @"atomic replacement\n"],
              @"Watch survives atomic replacement");
  [@"another replacement\n" writeToFile: path
                             atomically: YES
                               encoding: NSUTF8StringEncoding
                                  error: NULL];
  waitForExternalFile (document, @"another replacement\n", NO);
  testAssert ([[document content] isEqual: @"another replacement\n"],
              @"Replacement remains watched for subsequent changes");
  [document setContent: @"local edit\n"];
  [document setModified: YES];
  [@"conflicting edit\n" writeToFile: path
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
  waitForExternalFile (document, @"local edit\n", YES);
  testAssert (
      [document hasExternalChanges] && [document isModified] &&
          [[document content] isEqual: @"local edit\n"],
      @"External changes preserve unsaved local edits and flag a conflict");
  testAssert (
      [[[[editor tabView] selectedTabViewItem] label] hasPrefix: @"! * "],
      @"Conflicted tab identifies both disk and local changes");
  answerCloseAlert (NSAlertThirdButtonReturn);
  testAssert (![document saveToFile] &&
                  [[NSString stringWithContentsOfFile: path
                                             encoding: NSUTF8StringEncoding
                                                error: NULL]
                      isEqual: @"conflicting edit\n"],
              @"Cancel saving does not overwrite an external change");
  answerCloseAlert (NSAlertSecondButtonReturn);
  testAssert ([document saveToFile] && ![document isModified] &&
                  [[document content] isEqual: @"conflicting edit\n"],
              @"Reload conflict resolution uses the disk version");
  [document setContent: @"keep local\n"];
  [document setModified: YES];
  [@"second conflict\n" writeToFile: path
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: NULL];
  // Save checks again even before an asynchronous notification has arrived.
  answerCloseAlert (NSAlertFirstButtonReturn);
  testAssert (
      [document saveToFile] &&
          [[NSString stringWithContentsOfFile: path
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"keep local\n"],
      @"Explicit overwrite resolves an external conflict");
  [manager removeItemAtPath: path error: NULL];
  waitForExternalFile (document, @"keep local\n", YES);
  testAssert ([document hasExternalChanges] &&
                  [[document content] isEqual: @"keep local\n"],
              @"Deletion preserves the editor contents");
  [@"recreated\n" writeToFile: path
                   atomically: YES
                     encoding: NSUTF8StringEncoding
                        error: NULL];
  waitForExternalFile (document, @"recreated\n", NO);
  testAssert ([[document content] isEqual: @"recreated\n"]
                  && ![document hasExternalChanges],
              @"Recreated file is still watched");
  NSString *secondPath =
      [directory stringByAppendingPathComponent: @"Supporting.md"];
  [@"supporting\n" writeToFile: secondPath
                    atomically: YES
                      encoding: NSUTF8StringEncoding
                         error: NULL];
  testAssert ([editor openFile: secondPath],
              @"Open another file in the watched directory");
  testAssert ([[editor valueForKeyPath: @"_monitor._fileWatchers"] count] == 1,
              @"One watcher covers the open directory");
  [@"inactive tab\n" writeToFile: path
                      atomically: YES
                        encoding: NSUTF8StringEncoding
                           error: NULL];
  waitForExternalFile (document, @"inactive tab\n", NO);
  testAssert ([[document content] isEqual: @"inactive tab\n"],
              @"Inactive tabs remain watched after adding a file");
  [editor closeFile: path];
  testAssert ([[editor valueForKeyPath: @"_monitor._fileWatchers"] count] == 1,
              @"Closing one tab keeps the other file watched");
  [editor closeFile: secondPath];
  testAssert ([[editor valueForKeyPath: @"_monitor._fileWatchers"] count] == 0,
              @"Closing the last tab stops its directory watcher");
  [editor release];
}

static BOOL
delimiterHighlighted (YCodeTextView *view, NSUInteger index)
{
  return [[[view layoutManager] temporaryAttributesAtCharacterIndex: index
                                                     effectiveRange: NULL]
             objectForKey: NSBackgroundColorAttributeName]
         != nil;
}

void
testMatchingDelimiters (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved =
      [[defaults objectForKey: @"YCodeDisableMatchingDelimiters"] retain];
  [defaults removeObjectForKey: @"YCodeDisableMatchingDelimiters"];
  testAssert ([YCodePreferences highlightMatchingDelimiters],
              @"Matching delimiters default to enabled");
  YCodeTextView *view =
      [[YCodeTextView alloc] initWithFrame: NSMakeRect (0, 0, 500, 300)];
  NSArray *pairs =
      [NSArray arrayWithObjects: @"{ nested {} }", @"( nested () )",
                                @"[ nested [] ]", nil];
  NSEnumerator *enumerator = [pairs objectEnumerator];
  NSString *text;
  while ((text = [enumerator nextObject]) != nil)
    {
      [view setString: text];
      [view setSelectedRange: NSMakeRange (1, 0)];
      testAssert (
          delimiterHighlighted (view, [text length] - 1),
          @"Caret after opening delimiter highlights its nested match");
      [view setSelectedRange: NSMakeRange ([text length], 0)];
      testAssert (
          delimiterHighlighted (view, 0),
          @"Caret after closing delimiter highlights its opening match");
      [view setSelectedRange: NSMakeRange (0, 0)];
      testAssert (delimiterHighlighted (view, [text length] - 1),
                  @"Caret before opening delimiter highlights its match");
      [view setSelectedRange: NSMakeRange ([text length] - 1, 0)];
      testAssert (delimiterHighlighted (view, 0),
                  @"Caret before closing delimiter highlights its match");
      [view setSelectedRange: NSMakeRange (3, 0)];
      testAssert (!delimiterHighlighted (view, 0),
                  @"Moving away removes the highlight");
    }
  [view setString: @"{ /* } */ \"}\" }"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  testAssert (delimiterHighlighted (view, [[view string] length] - 1),
              @"Comments and quoted delimiters are ignored");
  [YCodePreferences setHighlightMatchingDelimiters: NO];
  testAssert (!delimiterHighlighted (view, [[view string] length] - 1),
              @"Disabling the preference clears existing highlights");
  [YCodePreferences setHighlightMatchingDelimiters: YES];
  testAssert (delimiterHighlighted (view, [[view string] length] - 1),
              @"Enabling the preference updates existing editors");
  [view setSelectedRange: NSMakeRange (0, 1)];
  testAssert (!delimiterHighlighted (view, [[view string] length] - 1),
              @"A text selection suppresses matching highlights");
  [view setString: @"{ unmatched"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  testAssert (!delimiterHighlighted (view, 0),
              @"Unmatched delimiters do not produce highlights");
  testAssert ([[view textStorage] attribute: NSBackgroundColorAttributeName
                                    atIndex: 0
                             effectiveRange: NULL]
                  == nil,
              @"Highlight does not modify stored text attributes");
  [view setString: @"{([])}"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  testAssert (delimiterHighlighted (view, 5),
              @"Mixed nested delimiter types match correctly");
  [view setString: @"{ more text }"];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert (
      delimiterHighlighted (view, 0),
      @"Programmatic replacement refreshes matching at the updated caret");
  AppController *app = AUTORELEASE ([AppController new]);
  [app showPrefPanel: nil];
  NSButton *choice = [app
      valueForKeyPath: @"_preferencesController._matchingDelimitersCheckbox"];
  testAssert (
      [choice isKindOfClass: [NSButton class]] && [choice state] == NSOnState,
      @"Editor preferences provide an enabled-by-default matching checkbox");
  [choice setState: NSOffState];
  [NSApp sendAction: [choice action] to: [choice target] from: choice];
  testAssert (![YCodePreferences highlightMatchingDelimiters]
                  && !delimiterHighlighted (view, 0),
              @"Preference checkbox disables highlighting immediately");
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"]
      orderOut: nil];
  [YCodePreferences setHighlightMatchingDelimiters: YES];
  [view setBackgroundColor: [NSColor whiteColor]];
  [view setTextColor: [NSColor blackColor]];
  [view setFont: [NSFont userFixedPitchFontOfSize: 18]];
  [view setString: @"{  }"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 500, 300)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setContentView: view];
  [window orderFront: nil];
  [view display];
  NSBitmapImageRep *bitmap =
      [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
  NSUInteger yellowPixels = 0;
  NSInteger x, y;
  for (y = 0; y < [bitmap pixelsHigh]; y++)
    for (x = 0; x < [bitmap pixelsWide]; x++)
      {
        NSColor *pixel = [[bitmap colorAtX: x y: y]
            colorUsingColorSpaceName: NSDeviceRGBColorSpace];
        if ([pixel redComponent] > 0.9 && [pixel greenComponent] > 0.6 &&
            [pixel blueComponent] < 0.7)
          yellowPixels++;
      }
  testAssert (
      yellowPixels > 10,
      @"Matching delimiter highlight is visibly painted behind the glyph");
  NSString *imagePath = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_DELIMITER_IMAGE"];
  if (imagePath)[[bitmap representationUsingType: NSPNGFileType
                                      properties: [NSDictionary dictionary]]
      writeToFile: imagePath
       atomically: YES]
    ;
  [YCodePreferences setHighlightMatchingDelimiters: NO];
  [view display];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
  yellowPixels = 0;
  for (y = 0; y < [bitmap pixelsHigh]; y++)
    for (x = 0; x < [bitmap pixelsWide]; x++)
      {
        NSColor *pixel = [[bitmap colorAtX: x y: y]
            colorUsingColorSpaceName: NSDeviceRGBColorSpace];
        if ([pixel redComponent] > 0.9 && [pixel greenComponent] > 0.6 &&
            [pixel blueComponent] < 0.7)
          yellowPixels++;
      }
  testAssert (yellowPixels == 0,
              @"Disabling matching removes the rendered highlight");
  [window close];
  [window release];
  [NSObject cancelPreviousPerformRequestsWithTarget: view];
  [view release];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeDisableMatchingDelimiters"];
  else
    [defaults removeObjectForKey: @"YCodeDisableMatchingDelimiters"];
  [saved release];
}

/* Exercise native editing callbacks without replacing the shared text editor. */
@interface YCodeTestModeProvider : NSObject
{
@public
  BOOL invalidEdit;
  BOOL raises;
}

@end
@implementation YCodeTestModeProvider
- (NSString *) language: (YCodeLanguage *)language
    indentationForText: (NSString *)text
             selection: (NSRange)selection
           indentWidth: (NSUInteger)width
              tabWidth: (NSUInteger)tabWidth
              usesTabs: (BOOL)tabs
{
  if (raises)
    [NSException raise: @"Fixture" format: @"Indentation failure"];
  return invalidEdit ? @"not whitespace" : @"   ";
}

- (NSDictionary *) language: (YCodeLanguage *)language
                formatText: (NSString *)text
                 selection: (NSRange)selection
{
  if (raises)
    [NSException raise: @"Fixture" format: @"Formatting failure"];
  return [NSDictionary
      dictionaryWithObjectsAndKeys:
          [text uppercaseString], @"Text",
          [NSValue valueWithRange: invalidEdit
                                      ? NSMakeRange (NSNotFound, 1)
                                      : NSMakeRange (0, [text length])],
          @"Range", nil];
}

- (NSDictionary *) language: (YCodeLanguage *)language
            performCommand: (NSString *)identifier
                      text: (NSString *)text
                 selection: (NSRange)selection
{
  return [NSDictionary
      dictionaryWithObjectsAndKeys: @"replacement", @"Text",
                                   [NSValue valueWithRange: selection],
                                   @"Range", nil];
}

@end

void
testLanguageEditingHooks (NSString *directory)
{
  YCodeTestModeProvider *provider = [YCodeTestModeProvider new];
  NSDictionary *command = [NSDictionary
      dictionaryWithObjectsAndKeys: @"replace", @"Identifier",
                                   @"Replace Selection", @"Title", @"",
                                   @"KeyEquivalent", nil];
  NSMutableDictionary *definition = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: @"fixture-mode", @"Identifier",
                                   [NSArray arrayWithObject: @"ycmode"],
                                   @"Extensions", [NSDictionary dictionary],
                                   @"Patterns",
                                   [NSArray arrayWithObject: command],
                                   @"Commands", nil];
  YCodeLanguage *language =
      [[YCodeLanguage alloc] initWithDefinition: definition provider: provider];
  testAssert (
      language != nil,
      @"Executable provider accepts valid commands and editing callbacks");
  YCodeLanguage *invalid =
      [[YCodeLanguage alloc] initWithDefinition: definition];
  testAssert (!invalid,
              @"Data-only bundles cannot register unimplemented commands");
  [invalid release];
  [definition setObject: [NSArray arrayWithObjects: command, command, nil]
                 forKey: @"Commands"];
  invalid = [[YCodeLanguage alloc] initWithDefinition: definition
                                             provider: provider];
  testAssert (!invalid,
              @"Duplicate command identifiers reject the definition");
  [invalid release];
  NSMutableDictionary *extensions =
      [[YCodeLanguageRegistry sharedRegistry] valueForKey: @"extensions"];
  id previous = [[extensions objectForKey: @"ycmode"] retain];
  [extensions setObject: language forKey: @"ycmode"];
  NSMenu *savedMenu = [[NSApp mainMenu] retain];
  NSMenu *savedWindowsMenu = [[NSApp windowsMenu] retain];
  NSMenu *savedServicesMenu = [[NSApp servicesMenu] retain];
  [NSApp setMainMenu: nil];
  AppController *app = [AppController new];
  [app awakeFromNib];
  NSMenu *editMenu = [[[NSApp mainMenu] itemWithTitle: @"Edit"] submenu];
  NSMenu *commandsMenu =
      [[editMenu itemWithTitle: @"Language Commands"] submenu];
  NSMenuItem *registeredItem = (NSMenuItem *)[commandsMenu
      itemWithTitle: @"fixture-mode: Replace Selection"];
  testAssert (
      registeredItem != nil
          && sel_isEqual ([registeredItem action],
                          @selector (performLanguageCommand:))
          && sel_isEqual ([[editMenu itemWithTitle: @"Format Document"] action],
                          @selector (formatLanguageDocument:)),
      @"Application menu exposes provider commands and formatting through the responder chain");

  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: [directory
                           stringByAppendingPathComponent: @"hooks.ycmode"]
               content: @"hello"];
  YCodeTextView *view = (YCodeTextView *)[document textView];
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 400, 300)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setContentView: [document editorView]];
  [window makeFirstResponder: view];
  [view setSelectedRange: NSMakeRange (5, 0)];
  [view insertNewline: nil];
  testAssert ([[view string] isEqual: @"hello\n   "],
              @"Provider indentation runs through the standard text editor");
  [document setContent: @"hello"];
  [view setSelectedRange: NSMakeRange (0, 5)];
  NSUndoManager *undo = [view undoManager];
  [undo removeAllActions];
  [undo beginUndoGrouping];
  [view formatLanguageDocument: nil];
  [undo endUndoGrouping];
  testAssert ([[view string] isEqual: @"HELLO"] && [document isModified],
              @"Formatting marks the shared document modified");
  [undo undo];
  testAssert ([[view string] isEqual: @"hello"],
              @"Provider formatting is undoable");
  NSMenuItem *item =
      [[NSMenuItem alloc] initWithTitle: @"Replace"
                                 action: @selector (performLanguageCommand:)
                          keyEquivalent: @""];
  [item
      setRepresentedObject: [NSDictionary
                               dictionaryWithObjectsAndKeys: language,
                                                            @"Language",
                                                            command,
                                                            @"Command", nil]];
  testAssert ([view validateMenuItem: item],
              @"Registered command is enabled for its language");
  [view setSelectedRange: NSMakeRange (0, 5)];
  [undo beginUndoGrouping];
  [view performLanguageCommand: item];
  [undo endUndoGrouping];
  testAssert ([[view string] isEqual: @"replacement"],
              @"Command replaces the selected text");
  [undo undo];
  testAssert ([[view string] isEqual: @"hello"],
              @"Language command is undoable");
  provider->invalidEdit = YES;
  [view formatLanguageDocument: nil];
  testAssert ([[view string] isEqual: @"hello"],
              @"Out-of-range provider edits cannot corrupt the document");
  [view setSelectedRange: NSMakeRange (5, 0)];
  [view insertNewline: nil];
  testAssert ([[view string] isEqual: @"hello\n"],
              @"Invalid indentation falls back to built-in rules");
  provider->raises = YES;
  [view formatLanguageDocument: nil];
  testAssert ([[view string] isEqual: @"hello\n"],
              @"Provider exceptions leave text intact");
  provider->raises = NO;
  provider->invalidEdit = NO;
  [view setEditable: NO];
  testAssert (![view validateMenuItem: item],
              @"Read-only documents disable provider commands");
  [view formatLanguageDocument: nil];
  [view performLanguageCommand: item];
  testAssert ([[view string] isEqual: @"hello\n"],
              @"Provider actions leave read-only documents unchanged");
  [view setEditable: YES];
  [view setFilePath: @"unrelated.py"];
  testAssert (![view validateMenuItem: item],
              @"Language command is disabled for other modes");
  [view performLanguageCommand: item];
  testAssert ([[view string] isEqual: @"hello\n"],
              @"Inactive commands cannot modify another language");
  [item release];
  [window close];
  [window release];
  [document release];
  [NSApp setMainMenu: savedMenu];
  [NSApp setWindowsMenu: savedWindowsMenu];
  [NSApp setServicesMenu: savedServicesMenu];
  [savedMenu release];
  [savedWindowsMenu release];
  [savedServicesMenu release];
  [app release];
  if (previous)
    [extensions setObject: previous forKey: @"ycmode"];
  else
    [extensions removeObjectForKey: @"ycmode"];
  [previous release];
  [language release];
  [provider release];
}
