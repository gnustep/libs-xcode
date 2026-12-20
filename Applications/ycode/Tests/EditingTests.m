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
testInitialCursorPosition (NSString *directory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *path = [directory stringByAppendingPathComponent: @"Cursor.txt"];
  NSString *positionKey = [@"YCodeCursorPosition:"
      stringByAppendingString: [[path stringByStandardizingPath]
                                  stringByResolvingSymlinksInPath]];
  id savedPosition = [[[NSUserDefaults standardUserDefaults]
      objectForKey: positionKey] retain];
  [[NSUserDefaults standardUserDefaults] removeObjectForKey: positionKey];
  NSMutableString *contents = [NSMutableString string];
  NSUInteger index;
  for (index = 0; index < 200; index++)
    [contents appendString: @"A line of text\n"];
  [contents writeToFile: path
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  YCodeEditorController *editor = [YCodeEditorController new];
  NSTabView *tabs =
      [[NSTabView alloc] initWithFrame: NSMakeRect (0, 0, 500, 300)];
  [editor setTabView: tabs];
  testAssert ([editor openFile: path], @"Open a multiline cursor fixture");
  YCodeEditorDocument *document = [editor currentDocument];
  testAssert (NSEqualRanges ([document selectedRange], NSMakeRange (0, 0)),
              @"Newly opened files place the caret at the first character");
  testAssert (NSMinY ([[[document scrollView] contentView] bounds]) == 0,
              @"Newly opened files show the top of the document");
  [document setSelectedRange: NSMakeRange (2000, 0)];
  [editor openFile: path];
  testAssert ([document selectedRange].location == 2000,
              @"Selecting an already open file preserves its cursor");
  [editor closeFile: path];
  [editor openFile: path];
  testAssert (NSEqualRanges ([[editor currentDocument] selectedRange],
                             NSMakeRange (2000, 0)),
              @"Reopening a closed file restores its cursor");
  testAssert (
      NSMinY ([[[[editor currentDocument] scrollView] contentView] bounds])
          > 0,
      @"Restoring a cursor scrolls to its region");
  [[[editor currentDocument] textView] setSelectedRange: NSMakeRange (2200, 0)];
  testAssert ([editor canCloseFiles],
              @"Session closure saves open cursor positions");
  [editor release];
  [tabs release];
  editor = [YCodeEditorController new];
  tabs = [[NSTabView alloc] initWithFrame: NSMakeRect (0, 0, 500, 300)];
  [editor setTabView: tabs];
  [editor openFile: path];
  testAssert ([[editor currentDocument] selectedRange].location == 2200,
              @"A new editor session restores the last cursor position");
  testAssert (
      NSMinY ([[[[editor currentDocument] scrollView] contentView] bounds])
          > 0,
      @"A new session reveals the restored cursor region");
  [editor closeFile: path];
  [@"short" writeToFile: path
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  [editor openFile: path];
  testAssert ([[editor currentDocument] selectedRange].location == 5,
              @"Saved positions beyond a shortened file clamp to EOF");
  [editor closeFile: path];
  [[NSUserDefaults standardUserDefaults] setObject: @"invalid"
                                            forKey: positionKey];
  [editor openFile: path];
  testAssert ([[editor currentDocument] selectedRange].location == 0,
              @"Invalid saved cursor positions start at the beginning");
  [editor closeFile: path];
  [editor release];
  [tabs release];
  NSString *sourceKey = [@"YCodeLastSourceFile:"
      stringByAppendingString: [[directory stringByStandardizingPath]
                                  stringByResolvingSymlinksInPath]];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedSource = [[defaults objectForKey: sourceKey] retain];
  [defaults setObject: path forKey: sourceKey];
  [defaults setInteger: 2 forKey: positionKey];
  YCodeProject *project = [YCodeProject new];
  [project readFromURL: [NSURL fileURLWithPath: directory]
                ofType: @"YCodeMakeProjectType"
                 error: NULL];
  YCodeWindowController *controller = [YCodeWindowController new];
  [controller setProject: project];
  [controller showWindow: nil];
  NSTextView *restored =
      [[[controller editorController] currentDocument] textView];
  testAssert (
      restored != nil && [[controller window] firstResponder] == restored,
      @"Startup restoration focuses the text editor for immediate typing");
  testAssert ([restored selectedRange].location == 2,
              @"Focusing the restored editor preserves its saved cursor");
  if ([[controller window] firstResponder] == restored)
    {
      [(NSTextView *)[[controller window] firstResponder] insertText: @"X"];
      testAssert (
          [[restored string] isEqual: @"shXort"],
          @"Typing immediately after restoration edits at the saved cursor");
    }
  [[[controller editorController] currentDocument] setModified: NO];
  [controller close];
  [controller release];
  [project release];
  if (savedSource)
    [defaults setObject: savedSource forKey: sourceKey];
  else
    [defaults removeObjectForKey: sourceKey];
  [savedSource release];
  if (savedPosition)
    [[NSUserDefaults standardUserDefaults] setObject: savedPosition
                                              forKey: positionKey];
  else
    [[NSUserDefaults standardUserDefaults] removeObjectForKey: positionKey];
  [savedPosition release];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

void
testColumnGuide (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedEnabled =
      [[defaults objectForKey: @"YCodeColumnGuideEnabled"] retain];
  id savedColumn = [[defaults objectForKey: @"YCodeColumnGuideColumn"] retain];
  id savedColor = [[defaults objectForKey: @"YCodeColumnGuideColor"] retain];
  [defaults removeObjectForKey: @"YCodeColumnGuideColor"];
  testAssert ([YCodePreferences columnGuideColor] == nil,
              @"Guide color defaults to following editor text");
  [defaults setObject: [NSArray arrayWithObjects: @"2", @"0", @"0", @"1", nil]
               forKey: @"YCodeColumnGuideColor"];
  testAssert ([YCodePreferences columnGuideColor] == nil,
              @"Malformed guide colors fall back to editor text");
  [defaults removeObjectForKey: @"YCodeColumnGuideColor"];
  [defaults removeObjectForKey: @"YCodeColumnGuideEnabled"];
  [defaults removeObjectForKey: @"YCodeColumnGuideColumn"];
  testAssert (![YCodePreferences columnGuideEnabled] &&
                  [YCodePreferences columnGuideColumn] == 80,
              @"Column guide defaults to disabled at column 80");
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 900, 180)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  YCodeTextView *view =
      [[YCodeTextView alloc] initWithFrame: NSMakeRect (0, 0, 900, 180)];
  [view setFont: [NSFont userFixedPitchFontOfSize: 12]];
  [view setTextColor: [NSColor blackColor]];
  [view setBackgroundColor: [NSColor whiteColor]];
  [window setContentView: view];
  [window orderFront: nil];
  NSUInteger iteration;
  for (iteration = 0; iteration < 4; iteration++)
    {
      if (iteration == 1)
        [YCodePreferences setColumnGuideEnabled: YES];
      if (iteration == 2)
        {
          [view setNeedsDisplay: NO];
          [YCodePreferences setColumnGuideColor: [NSColor redColor]];
          testAssert ([view needsDisplay],
                      @"Guide color changes invalidate open editors");
          [YCodePreferences setColumnGuideColumn: 40];
          [view setFont: [NSFont userFixedPitchFontOfSize: 16]];
        }
      if (iteration == 3)
        [YCodePreferences setColumnGuideEnabled: NO];
      NSDictionary *attributes =
          [NSDictionary dictionaryWithObject: [view font]
                                      forKey: NSFontAttributeName];
      NSInteger x = floor ([view textContainerOrigin].x +
                           [[view textContainer] lineFragmentPadding] +
                           [YCodePreferences columnGuideColumn] *
                               [@"0" sizeWithAttributes: attributes].width);
      [window display];
      NSBitmapImageRep *bitmap =
          [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
      [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
      if (iteration == 2)
        testAssert (colorMatches ([bitmap colorAtX: x y: 50], 1, 0, 0),
                    @"Guide renders the saved custom color");
      testAssert (colorMatches ([bitmap colorAtX: x + 3 y: 50], 1, 1, 1),
                  @"Guide leaves neighboring background clear");
      testAssert (
          colorMatches ([bitmap colorAtX: x y: 50], 1, 1, 1)
              == ![YCodePreferences columnGuideEnabled],
          @"Guide renders only when enabled and follows column and font changes");
    }
  [YCodePreferences setColumnGuideColumn: -1];
  testAssert ([YCodePreferences columnGuideColumn] == 80,
              @"Invalid guide columns fall back to 80");
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPopUpButton *groups =
      [app valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [groups selectItemWithTitle: @"Editor"];
  [groups sendAction: [groups action] to: [groups target]];
  NSButton *checkbox =
      [app valueForKeyPath: @"_preferencesController._columnGuideCheckbox"];
  NSTextField *field =
      [app valueForKeyPath: @"_preferencesController._columnGuideField"];
  testAssert ([checkbox state] == NSOffState && ![field isEnabled] &&
                  [field integerValue] == 80,
              @"Editor preferences reflect guide defaults");
  [checkbox performClick: nil];
  [field setIntegerValue: 100];
  [NSApp sendAction: [field action] to: [field target] from: field];
  testAssert ([YCodePreferences columnGuideEnabled] &&
                  [YCodePreferences columnGuideColumn] == 100 &&
                  [field isEnabled],
              @"Editor controls enable and configure the column guide");
  NSColorWell *well =
      [app valueForKeyPath: @"_preferencesController._columnGuideColorWell"];
  testAssert (colorMatches ([well color], 1, 0, 0),
              @"Guide color picker loads the saved color");
  [well setColor: [NSColor blueColor]];
  [NSApp sendAction: [well action] to: [well target] from: well];
  testAssert (colorMatches ([YCodePreferences columnGuideColor], 0, 0, 1),
              @"Guide color picker saves the selected color");
  [app showPrefPanel: nil];
  testAssert (colorMatches ([well color], 0, 0, 1),
              @"Reopening preferences retains the guide color");
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"]
      orderOut: nil];
  [app release];
  [window close];
  [view release];
  [window release];
  if (savedEnabled)
    [defaults setObject: savedEnabled forKey: @"YCodeColumnGuideEnabled"];
  else
    [defaults removeObjectForKey: @"YCodeColumnGuideEnabled"];
  if (savedColumn)
    [defaults setObject: savedColumn forKey: @"YCodeColumnGuideColumn"];
  else
    [defaults removeObjectForKey: @"YCodeColumnGuideColumn"];
  if (savedColor)
    [defaults setObject: savedColor forKey: @"YCodeColumnGuideColor"];
  else
    [defaults removeObjectForKey: @"YCodeColumnGuideColor"];
  [savedColor release];
  [savedEnabled release];
  [savedColumn release];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeColumnGuideDidChangeNotification
                    object: nil];
}

void
testEditorEditing (NSString *directory)
{
  id savedControlWidth = [[[NSUserDefaults standardUserDefaults]
      objectForKey: @"YCodeControlIndentWidth"] retain];
  [YCodePreferences setControlIndentWidth: 2];
  NSString *root = [directory stringByAppendingPathComponent: @"Editing Rules"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: [root stringByAppendingPathComponent: @"Example.m"]
               content: @""];
  YCodeTextView *view = (YCodeTextView *)[document textView];
  NSWindow *window = [[NSWindow alloc]
      initWithContentRect: NSMakeRect (0, 0, 400, 300)
                styleMask: NSTitledWindowMask | NSResizableWindowMask
                  backing: NSBackingStoreBuffered
                    defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setContentView: [document editorView]];
  [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: view];
  testAssert ([view isKindOfClass: [YCodeTextView class]],
              @"Documents use ProjectCenter editing rules");
  testAssert ([view editorIndentWidth] == 2 && [view editorTabWidth] == 2
                  && ![view editorUsesTabs],
              @"Default to ProjectCenter's two-space indentation");
  [view insertTab: nil];
  testAssert ([[view string] isEqual: @"  "],
              @"Tab in an empty document inserts one tab stop");

  [document setContent: @"if (ready)"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert ([[view string] isEqual: @"if (ready)\n  "],
              @"Return indents control statement bodies");
  [view insertText: @"{"];
  [view insertNewline: nil];
  testAssert ([[view string] isEqual: @"if (ready)\n  {\n    "],
              @"Return indents inside an opening delimiter");
  [view insertText: @"}"];
  testAssert ([[view string] isEqual: @"if (ready)\n  {\n  }"],
              @"Closing delimiter aligns with its opening line");
  NSArray *newlineCases = [NSArray
      arrayWithObjects:
          [NSArray arrayWithObjects: @"  }", @"", nil],
          [NSArray arrayWithObjects: @"    }", @"  ", nil],
          [NSArray arrayWithObjects: @"}", @"", nil],
          [NSArray arrayWithObjects: @"  }   // finished", @"", nil],
          [NSArray arrayWithObjects: @"  };", @"", nil],
          [NSArray arrayWithObjects: @"{\n  {\n  }", @"", nil],
          [NSArray arrayWithObjects: @"if (ready) {}", @"", nil],
          [NSArray arrayWithObjects: @"while (ready) { work(); }", @"", nil],
          [NSArray arrayWithObjects: @"if (ready) work();", @"", nil],
          [NSArray arrayWithObjects: @"if (ready);", @"", nil],
          [NSArray arrayWithObjects: @"call(", @"", nil],
          [NSArray arrayWithObjects: @"[object call:", @"", nil],
          [NSArray arrayWithObjects: @"// {", @"", nil],
          [NSArray arrayWithObjects: @"/* { */", @"", nil],
          [NSArray arrayWithObjects: @"NSString *s = @\"{\";", @"", nil],
          [NSArray arrayWithObjects: @"{   ", @"  ", nil],
          [NSArray arrayWithObjects: @"{ // body", @"  ", nil],
          [NSArray arrayWithObjects: @"if (ready) // body", @"  ", nil],
          [NSArray arrayWithObjects: @"while (ready)", @"  ", nil],
          [NSArray arrayWithObjects: @"if (ready &&\n    other)", @"  ", nil],
          [NSArray arrayWithObjects: @"  while (ready &&\n         other)",
                                    @"    ", nil],
          [NSArray arrayWithObjects: @"for (i = 0; i < 3; i++)", @"  ", nil],
          [NSArray arrayWithObjects: @"else if (ready)", @"  ", nil],
          [NSArray arrayWithObjects: @"else", @"  ", nil],
          [NSArray arrayWithObjects: @"{\n  if (ready) {}", @"  ", nil],
          [NSArray
              arrayWithObjects: @"{\n  if (ready)\n    work();", @"  ", nil],
          [NSArray
              arrayWithObjects: @"{\n  if (ready)\n    {\n    }", @"  ", nil],
          [NSArray arrayWithObjects: @"{\n  // {\n  work();", @"  ", nil], nil];
  NSEnumerator *newlineEnumerator = [newlineCases objectEnumerator];
  NSArray *newlineCase;
  while ((newlineCase = [newlineEnumerator nextObject]) != nil)
    {
      NSString *input = [newlineCase objectAtIndex: 0];
      [document setContent: input];
      [view setSelectedRange: NSMakeRange ([input length], 0)];
      [view insertNewline: nil];
      testAssert (
          [[view string]
              isEqual: [NSString
                          stringWithFormat: @"%@\n%@", input,
                                           [newlineCase objectAtIndex: 1]]],
          [NSString stringWithFormat: @"Return indentation after %@", input]);
    }
  [document setContent: @"if (ready)\nwork();"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertTab: nil];
  testAssert (
      [[view string] isEqual: @"if (ready)\n  work();"],
      @"Tab reindentation agrees with Return for control statement bodies");
  [document setContent: @"{\n      value;\n}"];
  [view setSelectedRange: NSMakeRange (8, 0)];
  [view insertTab: nil];
  testAssert ([[view string] isEqual: @"{\n  value;\n}"],
              @"Tab reindents the current line");
  [document setContent: @"{\n"];
  [view setSelectedRange: NSMakeRange (2, 0)];
  [view insertTab: nil];
  testAssert ([[view string] isEqual: @"{\n  "],
              @"Tab handles the empty line at end of file");

  [document setContent: @"one\ntwo\nthree\n"];
  [document setModified: NO];
  [view setSelectedRange: NSMakeRange (0, 8)];
  NSUndoManager *undo = [view undoManager];
  [undo removeAllActions];
  [undo beginUndoGrouping];
  [view insertTab: nil];
  [undo endUndoGrouping];
  testAssert (
      [[view string] isEqual: @"  one\n  two\nthree\n"],
      @"Tab shifts selected lines without touching the following line");
  testAssert ([document isModified],
              @"Block indentation marks the document modified");
  [undo undo];
  testAssert ([[view string] isEqual: @"one\ntwo\nthree\n"],
              @"Block indentation is undoable");
  [view setSelectedRange: NSMakeRange (0, 8)];
  [view insertTab: nil];
  [view insertBacktab: nil];
  testAssert ([[view string] isEqual: @"one\ntwo\nthree\n"],
              @"Shift-Tab reverses block indentation");
  [view setSelectedRange: NSMakeRange (1, 0)];
  [view moveDownAndModifySelection: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (1, 4)),
              @"Shift-Down preserves the column and selection anchor");
  [view moveUpAndModifySelection: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (1, 0)),
              @"Reversing Shift-arrow contracts the selection");
  [view moveLeftAndModifySelection: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (0, 1)),
              @"Shift-Left extends backwards");
  [view moveRightAndModifySelection: nil];
  testAssert (NSEqualRanges ([view selectedRange], NSMakeRange (1, 0)),
              @"Shift-Right contracts a backward selection");
  [document setContent: @"last\n"];
  [view setSelectedRange: NSMakeRange (2, 0)];
  [view moveDownAndModifySelection: nil];
  testAssert (NSMaxRange ([view selectedRange]) == 5,
              @"Shift-Down can reach a trailing empty line");

  NSString *config = [root stringByAppendingPathComponent: @".clang-format"];
  [@"IndentWidth: 4\nTabWidth: 8\nUseTab: Never\n"
      writeToFile: config
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [document
      setFilePath: [root stringByAppendingPathComponent: @"Nested/Other.m"]];
  testAssert (
      [view editorIndentWidth] == 4 && [view editorTabWidth] == 8
          && ![view editorUsesTabs],
      @"Read indentation settings from the nearest parent .clang-format");
  [document setContent: @"\tvalue;\n  \tother;\n"];
  [view setSelectedRange: NSMakeRange (0, [[view string] length])];
  [view insertBacktab: nil];
  testAssert (
      [[view string] isEqual: @"    value;\n    other;\n"],
      @"Unindent removes one indentation level from mixed whitespace using visual columns");
  [view insertTab: nil];
  testAssert (
      [[view string] isEqual: @"        value;\n        other;\n"],
      @"Block indentation consistently emits the configured whitespace style");
  [view setSelectedRange: NSMakeRange (10, 0)];
  [view insertBacktab: nil];
  testAssert (
      [[view string] hasPrefix: @"    value;"] &&
          [view selectedRange].location == 6,
      @"Shift-Tab without a selection unindents the current line and preserves the text position");
  NSString *tabbed = @"\tvalue\tend\r\n  \tlast\t";
  [document setContent: tabbed];
  [document setModified: NO];
  [view setSelectedRange: NSMakeRange (1, 5)];
  [undo removeAllActions];
  [view convertTabsToSpaces: nil];
  testAssert (
      [[view string] isEqual: @"        value   end\r\n        last    "]
          && NSEqualRanges ([view selectedRange], NSMakeRange (8, 5)) &&
          [document isModified],
      @"File conversion expands all tabs to visual stops, preserving CRLF and selection");
  [undo undo];
  testAssert ([[view string] isEqual: tabbed] && ![document isModified],
              @"Tab conversion is one undoable edit");
  [undo redo];
  [document setModified: NO];
  [view convertTabsToSpaces: nil];
  testAssert (![document isModified],
              @"Converting a file without tabs leaves it unmodified");
  [document setContent: @"{"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"{\n  "],
      @"Return after an opening brace uses two spaces independently of project indentation");
  CGFloat cellWidth =
      [@"8" sizeWithAttributes: [NSDictionary
                                   dictionaryWithObject: [view font]
                                                 forKey: NSFontAttributeName]]
          .width;
  testAssert (
      fabs ([[view defaultParagraphStyle] defaultTabInterval] - 8 * cellWidth)
          < 0.01,
      @"Displayed tabs use the configured tab width");
  [@"IndentWidth: 4\nTabWidth: 4\nUseTab: Always\n"
      writeToFile: config
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [document setFilePath: [root stringByAppendingPathComponent: @"Tabs.m"]];
  [document setContent: @"{"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  [view insertNewline: nil];
  testAssert ([[view string] isEqual: @"{\n  "],
              @"Opening braces insert spaces even when UseTab is enabled");
  [view insertText: @"{"];
  [view insertNewline: nil];
  testAssert ([[view string] isEqual: @"{\n  {\n    "],
              @"Nested opening braces add two spaces");
  [view insertText: @"}"];
  testAssert ([[view string] isEqual: @"{\n  {\n  }"],
              @"Closing delimiters align with their opening braces");
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"{\n  {\n  }\n"],
      @"Return after a closing brace removes two spaces even with four-column project settings");
  [@"IndentWidth: 8\nTabWidth: 8\nUseTab: Always\n"
      writeToFile: config
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [document setFilePath: [root stringByAppendingPathComponent: @"WideTabs.m"]];
  [document setContent: @"\t}"];
  [view setSelectedRange: NSMakeRange (2, 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"\t}\n      "],
      @"An eight-column tab before a closing brace becomes six spaces after Return");
  [document setContent: @"        }"];
  [view setSelectedRange: NSMakeRange (9, 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"        }\n      "],
      @"Eight leading spaces decrease to six regardless of configured indentation width");
  [document setContent: @"if (ready)"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"if (ready)\n  "],
      @"Control statements add two literal spaces even with eight-column project tabs");
  [YCodePreferences setControlIndentWidth: 4];
  [document setContent: @"{"];
  [view setSelectedRange: NSMakeRange (1, 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"{\n    "],
      @"Auto indentation preference controls opening braces and inserts literal spaces");
  [document setContent: @"while (ready)"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"while (ready)\n    "],
      @"Changing control indentation applies immediately and still inserts spaces");
  [document setContent: @"        }"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  [view insertNewline: nil];
  testAssert (
      [[view string] isEqual: @"        }\n    "],
      @"Closing braces use the same configurable control indentation amount");
  if (savedControlWidth)
    [[NSUserDefaults standardUserDefaults]
        setObject: savedControlWidth
           forKey: @"YCodeControlIndentWidth"];
  else
    [[NSUserDefaults standardUserDefaults]
        removeObjectForKey: @"YCodeControlIndentWidth"];
  [[NSUserDefaults standardUserDefaults] synchronize];
  [savedControlWidth release];
  [document setFilePath: [directory
                            stringByAppendingPathComponent: @"Unconfigured.m"]];
  testAssert ([view editorIndentWidth] == 2 && ![view editorUsesTabs],
              @"Changing files resets indentation settings");

  [document setContent: @""];
  [window setContentSize: NSMakeSize (900, 650)];
  NSClipView *clip = [[document scrollView] contentView];
  testAssert (NSWidth ([view frame]) >= NSWidth ([clip bounds])
                  && NSHeight ([view frame]) >= NSHeight ([clip bounds]),
              @"Empty editable area grows with the window");
  [window setContentSize: NSMakeSize (350, 250)];
  testAssert (fabs (NSWidth ([view frame]) - NSWidth ([clip bounds])) < 1
                  && fabs (NSHeight ([view frame]) - NSHeight ([clip bounds]))
                         < 1,
              @"Empty editor shrinks without stale scrollable space");
  [document setContent: @"short"];
  [window setContentSize: NSMakeSize (1000, 700)];
  testAssert (NSWidth ([view frame]) >= NSWidth ([clip bounds])
                  && NSHeight ([view frame]) >= NSHeight ([clip bounds]),
              @"Short source files fill the enlarged editable area");
  [window close];
  [window release];
  [document release];

  YCEditorView *editor =
      [[YCEditorView alloc] initWithFrame: NSMakeRect (0, 0, 400, 300)];
  [editor setFrameSize: NSMakeSize (850, 600)];
  testAssert (NSWidth ([[editor textView] frame])
                  >= NSWidth ([[[editor scrollView] contentView] bounds]),
              @"Standalone editor uses the same viewport resizing");
  [[editor textView] insertTab: nil];
  testAssert ([[editor text] isEqual: @"  "],
              @"Standalone editor uses the same editing rules");
  [editor release];
}
