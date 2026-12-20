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
testEditorColors (void)
{
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: @"Example.c"
                                            content: @"int ordinary = 42;"];
  NSTextView *view = [document textView];
  YCodeSyntaxHighlighter *highlighter = [document syntaxHighlighter];
  NSArray *backgrounds =
      [NSArray arrayWithObjects: [NSColor whiteColor], [NSColor blackColor],
                                [NSColor colorWithDeviceRed: 0.2
                                                      green: 0.4
                                                       blue: 0.7
                                                      alpha: 1.0],
                                nil];
  NSUInteger index;
  for (index = 0; index < [backgrounds count]; index++)
    {
      NSColor *background = [[backgrounds objectAtIndex: index]
          colorUsingColorSpaceName: NSDeviceRGBColorSpace];
      CGFloat red = 1.0 - [background redComponent];
      CGFloat green = 1.0 - [background greenComponent];
      CGFloat blue = 1.0 - [background blueComponent];
      [view setBackgroundColor: background];
      [document applySyntaxHighlighting];
      testAssert (
          colorMatches ([[view textStorage]
                                 attribute: NSForegroundColorAttributeName
                                   atIndex: 4
                            effectiveRange: NULL],
                        red, green, blue),
          @"Ordinary text inverts background RGB");
      testAssert ([[[view textStorage] attribute: NSForegroundColorAttributeName
                                         atIndex: 15
                                  effectiveRange: NULL]
                      isEqual: [highlighter numberColor]],
                  @"Keep number color");
      testAssert (
          colorMatches ([[view typingAttributes]
                            objectForKey: NSForegroundColorAttributeName],
                        red, green, blue),
          @"New text uses inverse background");
      [highlighter removeHighlighting];
      testAssert (
          colorMatches ([[view textStorage]
                                 attribute: NSForegroundColorAttributeName
                                   atIndex: 0
                            effectiveRange: NULL],
                        red, green, blue),
          @"Removing syntax keeps inverse foreground");
    }
  [document release];
  YCEditorView *editor =
      [[YCEditorView alloc] initWithFrame: NSMakeRect (0, 0, 400, 300)];
  [editor setText: @"plain text"];
  [editor setBackgroundColor: [NSColor blackColor]];
  testAssert (
      colorMatches ([[editor textView] textColor], 1, 1, 1),
      @"Editor without a highlighter refreshes foreground when background changes");
  [editor release];
}

static void
assertSyntaxColor (YCodeEditorDocument *document, NSString *token,
                   NSColor *expected, NSString *message)
{
  NSRange range = [[document content] rangeOfString: token];
  BOOL matches = range.location != NSNotFound;
  if (matches)
    {
      NSUInteger index;
      for (index = range.location; index < NSMaxRange (range); index++)
        if (![[[[document textView] textStorage]
                     attribute: NSForegroundColorAttributeName
                       atIndex: index
                effectiveRange: NULL] isEqual: expected])
          {
            matches = NO;
            break;
          }
    }
  testAssert (matches, message);
}

void
testSyntaxHighlighting (void)
{
  NSString *source
      = @"@interface Example : NSObject\n@property(copy) NSString *title;\n@end\n"
        @"BOOL ready = YES; int returnValue = 0xFF; double fraction = .5e-2;\n"
        @"[self setTitle:@\"https://example/* return 123 */\"]; NSLog(@\"hi\"); [items count];\n"
        @"// return 42 \"quoted\"\n/* if 9\n NSString *text = @\"comment\"; */\n"
        @"if (ready) return _value;\n";
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: @"Example.m"
                                            content: source];
  YCodeSyntaxHighlighter *highlighter = [document syntaxHighlighter];
  assertSyntaxColor (document, @"@interface", [highlighter keywordColor],
                     @"Objective-C @keywords are highlighted");
  assertSyntaxColor (document, @"NSString", [highlighter typeColor],
                     @"Foundation types are highlighted");
  assertSyntaxColor (document, @"Example", [highlighter typeColor],
                     @"Custom class names are highlighted");
  assertSyntaxColor (document, @"BOOL", [highlighter typeColor],
                     @"Known types take precedence over constant heuristics");
  assertSyntaxColor (document, @"setTitle", [highlighter symbolColor],
                     @"Objective-C selectors are highlighted");
  assertSyntaxColor (document, @"count", [highlighter symbolColor],
                     @"Unary Objective-C messages are highlighted");
  assertSyntaxColor (document, @"NSLog", [highlighter symbolColor],
                     @"Function calls are highlighted");
  assertSyntaxColor (document, @"_value", [highlighter symbolColor],
                     @"Instance variables are highlighted");
  assertSyntaxColor (document, @"0xFF", [highlighter numberColor],
                     @"Hexadecimal literals are highlighted");
  assertSyntaxColor (document, @".5e-2", [highlighter numberColor],
                     @"Fractional exponent literals are highlighted");
  assertSyntaxColor (
      document, @"@\"https://example/* return 123 */\"",
      [highlighter stringColor],
      @"Comment markers, keywords and numbers inside strings stay string-colored");
  assertSyntaxColor (
      document, @"// return 42 \"quoted\"", [highlighter commentColor],
      @"Keywords, numbers and quotes inside comments stay comment-colored");
  NSString *block = @"/* if 9\n NSString *text = @\"comment\"; */";
  assertSyntaxColor (document, block, [highlighter commentColor],
                     @"Multiline comments retain one color");
  NSColor *plain = [YCodeSyntaxHighlighter
      plainTextColorForBackground: [[document textView] backgroundColor]];
  assertSyntaxColor (document, @"returnValue", plain,
                     @"Keywords do not match inside identifiers");
  NSRange partial = [source rangeOfString: @"text ="];
  [[[document textView] textStorage]
      addAttribute: NSForegroundColorAttributeName
             value: plain
             range: partial];
  [highlighter highlightRange: partial];
  assertSyntaxColor (document, block, [highlighter commentColor],
                     @"Partial repaint retains multiline lexical context");
  [[document textView] setSelectedRange: NSMakeRange (5, 3)];
  NSFont *font = [[document textView] font];
  [document setModified: NO];
  [document applySyntaxHighlighting];
  testAssert (
      NSEqualRanges ([[document textView] selectedRange], NSMakeRange (5, 3))
          && [[[document textView] font] isEqual: font] &&
          [[document content] isEqual: source] && ![document isModified],
      @"Highlighting preserves content, selection, font and modified state");
  [document setFilePath: @"Example.txt"];
  assertSyntaxColor (
      document, source, plain,
      @"Renaming to plain text clears all syntax colors immediately");
  [document setFilePath: @"Example.m"];
  [document setContent: @"/* unfinished\nreturn 123"];
  highlighter = [document syntaxHighlighter];
  assertSyntaxColor (document, [document content], [highlighter commentColor],
                     @"Unterminated comments extend through EOF");
  [document setContent: @"return 123"];
  assertSyntaxColor (document, @"return", [highlighter keywordColor],
                     @"Removing a comment opener recolors the following code");
  [document release];

  // Exercise filename detection and the less frequently opened source/configuration formats.
  NSArray *cases = [NSArray
      arrayWithObjects:
          [NSArray arrayWithObjects: @"Example.java",
                                    @"public class Example {}", @"public",
                                    @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.java",
                                    @"@Override void work() {}", @"@Override",
                                    @"preprocessorColor", nil],
          [NSArray
              arrayWithObjects: @"Example.java",
                               @"String text = \"\"\"\n// class {}\n\"\"\";",
                               @"\"\"\"\n// class {}\n\"\"\"", @"stringColor",
                               nil],
          [NSArray arrayWithObjects: @"Example.rb", @"class Example\nend",
                                    @"class", @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.rb", @"value = :example",
                                    @":example", @"symbolColor", nil],
          [NSArray arrayWithObjects: @"Example.rb", @"# class Example {}",
                                    @"# class Example {}", @"commentColor",
                                    nil],
          [NSArray arrayWithObjects: @"Example.rb", @"value = \"# end {\"",
                                    @"\"# end {\"", @"stringColor", nil],
          [NSArray arrayWithObjects: @"Rakefile",
                                    @"=begin\nclass Hidden {}\n=end",
                                    @"=begin\nclass Hidden {}\n=end",
                                    @"commentColor", nil],
          [NSArray arrayWithObjects: @"Example.swift", @"let value: Int = 42",
                                    @"let", @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.hpp",
                                    @"constexpr int count = 1;", @"constexpr",
                                    @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.C", @"namespace demo {}",
                                    @"namespace", @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.mm", @"nullptr", @"nullptr",
                                    @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.tsx",
                                    @"async function work() {}", @"async",
                                    @"keywordColor", nil],
          [NSArray arrayWithObjects: @"Example.js",
                                    @"const value = `// return\n42`;",
                                    @"`// return\n42`", @"stringColor", nil],
          [NSArray arrayWithObjects: @"Example.py", @"value = '''# if\n42'''",
                                    @"'''# if\n42'''", @"stringColor", nil],
          [NSArray arrayWithObjects: @"Example.py", @"async def work(): pass",
                                    @"async", @"keywordColor", nil],
          [NSArray
              arrayWithObjects: @"GNUmakefile",
                               @"include $(GNUSTEP_MAKEFILES)/common.make",
                               @"include", @"keywordColor", nil],
          [NSArray
              arrayWithObjects: @"GNUmakefile",
                               @"include $(GNUSTEP_MAKEFILES)/common.make",
                               @"$(GNUSTEP_MAKEFILES)", @"constantColor", nil],
          [NSArray arrayWithObjects: @"GNUmakefile.postamble",
                                    @"after-all:\n\techo done",
                                    @"after-all:", @"typeColor", nil],
          [NSArray arrayWithObjects: @"Makefile", @"SOURCES += main.m",
                                    @"SOURCES", @"symbolColor", nil],
          [NSArray arrayWithObjects: @"CMakeLists.txt",
                                    @"add_executable(example main.c)",
                                    @"add_executable", @"keywordColor", nil],
          [NSArray arrayWithObjects: @"build.sh",
                                    @"if test $value; then echo yes; fi",
                                    @"$value", @"constantColor", nil],
          [NSArray arrayWithObjects: @"build.sh", @"# if $value 42",
                                    @"# if $value 42", @"commentColor", nil],
          [NSArray arrayWithObjects:
                       @"config.json",
                       @"{\"name\": \"https://example\", \"ok\": true}",
                       @"\"name\"", @"symbolColor", nil],
          [NSArray arrayWithObjects: @"config.json",
                                    @"{\"name\": \"https://example\"}",
                                    @"\"https://example\"", @"stringColor",
                                    nil],
          [NSArray arrayWithObjects: @"project.pbxproj",
                                    @"{ isa = PBXProject; /* 123 */ }", @"isa",
                                    @"symbolColor", nil],
          [NSArray arrayWithObjects: @"PC.project",
                                    @"{ \"name\" = \"Example\"; }",
                                    @"\"name\"", @"symbolColor", nil],
          [NSArray arrayWithObjects: @"Info.plist",
                                    @"<plist version=\"1.0\"><true/></plist>",
                                    @"<plist", @"typeColor", nil],
          [NSArray arrayWithObjects: @"Window.xib", @"<object id=\"42\"/>",
                                    @"id", @"symbolColor", nil],
          [NSArray arrayWithObjects: @"Window.xml", @"<!-- if \"text\" 42 -->",
                                    @"<!-- if \"text\" 42 -->",
                                    @"commentColor", nil],
          [NSArray arrayWithObjects: @"Example.c", @"#define FLAG 1\n",
                                    @"#define", @"preprocessorColor", nil],
          [NSArray arrayWithObjects: @"Example.c", @"int flags = SOME_FLAG;",
                                    @"SOME_FLAG", @"constantColor", nil],
          nil];
  {
    NSEnumerator *exampleEnumerator = [cases objectEnumerator];
    NSArray *example;
    while ((example = [exampleEnumerator nextObject]) != nil)
      {
        document = [[[[YCodeEditorRegistry sharedRegistry]
            editorClassForFilePath: @"Example.txt"] alloc]
            initWithFilePath: [example objectAtIndex: 0]
                     content: [example objectAtIndex: 1]];
        highlighter = [document syntaxHighlighter];
        NSColor *color = [highlighter
            performSelector: NSSelectorFromString ([example objectAtIndex: 3])];
        assertSyntaxColor (
            document, [example objectAtIndex: 2], color,
            [NSString stringWithFormat: @"%@ highlights %@",
                                       [example objectAtIndex: 0],
                                       [example objectAtIndex: 2]]);
        [document release];
      }
  }
}

/* Count automatic requests without entering the native popup's modal loop. */
@interface YCodeCompletionProbe : YCodeTextView
{
@public
  NSUInteger completionRequests;
}

@end

@implementation YCodeCompletionProbe
- (void) complete: (id)sender
{
  completionRequests++;
}

@end

void
testAutomaticCompletion (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved = [[defaults objectForKey: @"YCodeDisableWordCompletion"] retain];
  [YCodePreferences setWordCompletionEnabled: YES];
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 400, 300)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  YCodeCompletionProbe *view =
      [[YCodeCompletionProbe alloc] initWithFrame: NSMakeRect (0, 0, 400, 300)];
  [view setFilePath: @"/tmp/Automatic.m"];
  [window setContentView: view];
  [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: view];
  [view insertText: @"r"];
  [view insertText: @"e"];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.45]];
  testAssert (view->completionRequests == 0,
              @"Two characters do not trigger automatic completion");
  [view insertText: @"t"];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.15]];
  testAssert (view->completionRequests == 0,
              @"Completion waits for a typing pause");
  [view insertText: @"u"];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.25]];
  testAssert (view->completionRequests == 0,
              @"Continued typing restarts the completion delay");
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
  testAssert (view->completionRequests == 1,
              @"A pause opens completion once for the latest prefix");
  [view insertText: @"r"];
  [view setSelectedRange: NSMakeRange (0, 0)];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.45]];
  testAssert (view->completionRequests == 1,
              @"Moving the caret cancels pending completion");
  [view setString: @"re"];
  [view setSelectedRange: NSMakeRange (2, 0)];
  [view insertText: @"t"];
  [YCodePreferences setWordCompletionEnabled: NO];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.45]];
  testAssert (view->completionRequests == 1,
              @"Disabling completion suppresses a pending popup");
  [YCodePreferences setWordCompletionEnabled: YES];
  [view setString: @"re"];
  [view setSelectedRange: NSMakeRange (2, 0)];
  [view insertText: @"t"];
  [window makeFirstResponder: nil];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.45]];
  testAssert (view->completionRequests == 1,
              @"Leaving the editor cancels pending completion");
  [window makeFirstResponder: view];
  [view setString: @""];
  [view insertText: @"ret"];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.45]];
  testAssert (view->completionRequests == 1,
              @"Inserting multiple characters does not trigger completion");
  [view setString: @"zzzz"];
  [view setSelectedRange: NSMakeRange (4, 0)];
  [view insertText: @"z"];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.45]];
  testAssert (view->completionRequests == 1,
              @"No popup is requested when there are no matches");
  [window close];
  [view release];
  [window release];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeDisableWordCompletion"];
  else
    [defaults removeObjectForKey: @"YCodeDisableWordCompletion"];
  [defaults synchronize];
  [saved release];
}

void
testWordCompletion (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved = [[defaults objectForKey: @"YCodeDisableWordCompletion"] retain];
  [defaults removeObjectForKey: @"YCodeDisableWordCompletion"];
  testAssert ([YCodePreferences wordCompletionEnabled],
              @"Word completion defaults to enabled");
  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: @"/tmp/Completion.m"
               content: @"returnValue returnValue ReturnOther; call(ret"];
  YCodeTextView *view = (YCodeTextView *)[document textView];
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 400, 300)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setContentView: [document editorView]];
  [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: view];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  NSRange range = [view rangeForUserCompletion];
  NSInteger index = -1;
  NSArray *words = [view completionsForPartialWordRange: range
                                    indexOfSelectedItem: &index];
  testAssert (
      range.length == 3 && index == 0 &&
          [words isEqual: [NSArray arrayWithObjects: @"retain", @"return",
                                                   @"returnValue", nil]],
      @"Completion merges keywords and unsaved identifiers, sorted and deduplicated, with case-sensitive matching");
  [YCodePreferences setWordCompletionEnabled: NO];
  testAssert ([view rangeForUserCompletion].location == NSNotFound &&
                  [[view completionsForPartialWordRange: range
                                    indexOfSelectedItem: NULL] count]
                      == 0,
              @"Disabling completion takes effect in existing editors");
  [view complete: nil];
  [YCodePreferences setWordCompletionEnabled: YES];
  [document setContent: @"[@int"];
  [view setSelectedRange: NSMakeRange (5, 0)];
  range = [view rangeForUserCompletion];
  testAssert (NSEqualRanges (range, NSMakeRange (1, 4)) &&
                  [[view completionsForPartialWordRange: range
                                    indexOfSelectedItem: NULL]
                      containsObject: @"@interface"],
              @"Objective-C directives include their at sign");
  [view setSelectedRange: NSMakeRange (3, 0)];
  testAssert (
      [view rangeForUserCompletion].location == NSNotFound,
      @"Completion avoids duplicating a suffix in the middle of an identifier");
  [view setSelectedRange: NSMakeRange (1, 4)];
  testAssert ([view rangeForUserCompletion].location == NSNotFound,
              @"Completion leaves selected text alone");
  [view setFilePath: @"/tmp/Completion.py"];
  [document setContent: @"lam"];
  [view setSelectedRange: NSMakeRange (3, 0)];
  testAssert (
      [[view completionsForPartialWordRange: [view rangeForUserCompletion]
                        indexOfSelectedItem: NULL] containsObject: @"lambda"],
      @"Completion follows the active language bundle");
  [view setFilePath: @"/tmp/Completion.unknown"];
  [document setContent: @"localWord localWord loc"];
  [view setSelectedRange: NSMakeRange ([[view string] length], 0)];
  testAssert (
      [[view completionsForPartialWordRange: [view rangeForUserCompletion]
                        indexOfSelectedItem: NULL]
          isEqual: [NSArray arrayWithObject: @"localWord"]],
      @"Unknown languages still complete words from the current file");
  testAssert ([[view completionsForPartialWordRange: NSMakeRange (NSNotFound, 0)
                                indexOfSelectedItem: NULL] count]
                  == 0,
              @"Invalid completion ranges are harmless");
#ifdef GNUSTEP
  [view setFilePath: @"/tmp/Completion.m"];
  [document setContent: @"ret"];
  [document setModified: NO];
  [view setSelectedRange: NSMakeRange (3, 0)];
  range = [view rangeForUserCompletion];
  NSUndoManager *undo = [view undoManager];
  [undo removeAllActions];
  [view insertCompletion: @"return"
      forPartialWordRange: range
                 movement: NSDownTextMovement
                  isFinal: NO];
  [view insertCompletion: @"ret"
      forPartialWordRange: range
                 movement: NSCancelTextMovement
                  isFinal: NO];
  testAssert (
      [[view string] isEqual: @"ret"] && ![document isModified]
          && ![undo canUndo],
      @"Browsing and cancelling completion preserves text and undo history");
  [undo beginUndoGrouping];
  [view insertCompletion: @"return"
      forPartialWordRange: range
                 movement: NSOtherTextMovement
                  isFinal: YES];
  [undo endUndoGrouping];
  testAssert ([[view string] isEqual: @"return"] && [document isModified],
              @"Accepting completion edits and marks the document modified");
  [undo undo];
  testAssert ([[view string] isEqual: @"ret"],
              @"Completion is undone in one step");
  [undo redo];
  testAssert ([[view string] isEqual: @"return"], @"Completion supports redo");
  /* Exercise the actual suggestion window and its Return acceptance path. */
  [document setContent: @"ret"];
  [view setSelectedRange: NSMakeRange (3, 0)];
  [NSApp postEvent: [NSEvent keyEventWithType: NSKeyDown
                                          location: NSZeroPoint
                                     modifierFlags: 0
                                         timestamp: 0
                                      windowNumber: [window windowNumber]
                                           context: nil
                                        characters: @"\r"
                       charactersIgnoringModifiers: @"\r"
                                         isARepeat: NO
                                           keyCode: 0]
           atStart: YES];
  [view complete: nil];
  testAssert (
      [[view string] isEqual: @"retain"],
      @"The native suggestion list accepts its selected keyword with Return");
#endif
  AppController *app = [[AppController alloc] init];
  [app showPrefPanel: nil];
  NSButton *checkbox =
      [app valueForKeyPath: @"_preferencesController._wordCompletionCheckbox"];
  testAssert ([checkbox state] == NSOnState,
              @"Editor preference displays enabled completion");
  [checkbox performClick: nil];
  testAssert (![YCodePreferences wordCompletionEnabled],
              @"Editor checkbox disables completion");
  [checkbox performClick: nil];
  testAssert ([YCodePreferences wordCompletionEnabled],
              @"Editor checkbox re-enables completion");
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"]
      orderOut: nil];
  [app release];
  [document setModified: NO];
  [window close];
  [window release];
  [document release];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeDisableWordCompletion"];
  else
    [defaults removeObjectForKey: @"YCodeDisableWordCompletion"];
  [defaults synchronize];
  [saved release];
}
