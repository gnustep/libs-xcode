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

@interface YCodeTerminalView (Testing)
- (BOOL) cellAtRow: (NSInteger)row
           column: (int)column
             cell: (YCodeTerminalGlyph *)cell;
- (void) queueBytes: (const char *)bytes length: (size_t)length;
- (NSPasteboard *) pasteboard;
- (void) advanceBlink;
@end

@interface YCodeTerminalMenuTestController : AppController
{
@public
  YCodeWindowController *terminalWindow;
}

@end
@implementation YCodeTerminalMenuTestController
- (YCodeWindowController *) currentProjectWindowController
{
  return terminalWindow;
}

@end

@interface YCodeTerminalTestView : YCodeTerminalView
{
  NSMutableData *_captured;
}

- (NSData *) takeOutput;
@end
@implementation YCodeTerminalTestView
- (NSPasteboard *) pasteboard
{
  return [NSPasteboard pasteboardWithName: @"YcodeTerminalRegression"];
}

- (void) queueBytes: (const char *)bytes length: (size_t)length
{
  if (!_captured)
    _captured = [NSMutableData new];
  [_captured appendBytes: bytes length: length];
  [super queueBytes: bytes length: length];
}

- (NSData *) takeOutput
{
  NSData *result = [NSData dataWithData: _captured ? _captured : [NSData data]];
  [_captured setLength: 0];
  return result;
}

- (void) dealloc
{
  [_captured release];
  [super dealloc];
}

@end

static void
terminalFeed (YCodeTerminalView *view, NSString *text)
{
  [view consumeData: [text dataUsingEncoding: NSUTF8StringEncoding]];
}

static BOOL
terminalWait (YCodeTerminalView *view, NSString *text)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 8];
  while ([deadline timeIntervalSinceNow] > 0)
    {
      if ([[view screenText] rangeOfString: text].location != NSNotFound)
        return YES;
      [[NSRunLoop currentRunLoop]
          runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }
  return NO;
}

// Exercise cursor painting without starting a shell or a polling timer.
@interface YCodeCursorTestView : YCodeTerminalView
{
@public
  NSUInteger fullInvalidations, partialInvalidations;
}

@end
@implementation YCodeCursorTestView
- (BOOL) isRunning
{
  return YES;
}

- (void) setNeedsDisplay: (BOOL)flag
{
  if (flag)
    fullInvalidations++;
  [super setNeedsDisplay: flag];
}

- (void) setNeedsDisplayInRect: (NSRect)rect
{
  partialInvalidations++;
  [super setNeedsDisplayInRect: rect];
}

@end

static BOOL
terminalCursorPixelVisible (YCodeTerminalView *view)
{
  [view setNeedsDisplay: YES];
  [[view window] display];
  NSBitmapImageRep *bitmap =
      [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
  return colorMatches ([bitmap colorAtX: 2 y: 2], 1, 0, 0);
}

static NSData *
terminalRenderedPixels (YCodeTerminalView *view)
{
  [view lockFocus];
  NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc]
      initWithFocusedViewRect: [view bounds]] autorelease];
  [view unlockFocus];
  return [bitmap representationUsingType: NSPNGFileType
                              properties: [NSDictionary dictionary]];
}

static void
testTerminalRedrawing (void)
{
  [NSApp finishLaunching];
  [NSApp activateIgnoringOtherApps: YES];
  [YCodePreferences setTerminalCursorShape: 1];
  testAssert ([YCodePreferences terminalCursorBlink],
              @"Cursor blinking is enabled by default");
  NSWindow *windows[2];
  YCodeCursorTestView *views[2];
  int i;
  for (i = 0; i < 2; i++)
    {
      windows[i] = [[NSWindow alloc]
          initWithContentRect: NSMakeRect (40 + i * 40, 40, 320, 180)
                    styleMask: NSTitledWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [windows[i] setReleasedWhenClosed: NO];
      views[i] = [[YCodeCursorTestView alloc]
          initWithFrame: NSMakeRect (0, 0, 320, 180)];
      [windows[i] setContentView: views[i]];
      [windows[i] makeKeyAndOrderFront: nil];
      [windows[i] makeFirstResponder: views[i]];
    }
  views[0]->fullInvalidations = views[0]->partialInvalidations = 0;
  views[1]->fullInvalidations = views[1]->partialInvalidations = 0;
  [views[0] advanceBlink];
  [views[1] advanceBlink];
  testAssert (views[0]->fullInvalidations == 0
                  && views[0]->partialInvalidations == 0,
              @"Inactive cursor blink causes no repaint");
  testAssert (views[1]->fullInvalidations == 0
                  && views[1]->partialInvalidations > 0,
              @"Active cursor blink repaints only its cells");
  views[1]->fullInvalidations = views[1]->partialInvalidations = 0;
  terminalFeed (views[1], @"x\b \b");
  testAssert (views[1]->fullInvalidations == 0
                  && views[1]->partialInvalidations > 0,
              @"Text and cursor updates request partial redraws");
  views[1]->fullInvalidations = views[1]->partialInvalidations = 0;
  NSEvent *typing = [NSEvent keyEventWithType: NSKeyDown
                                     location: NSZeroPoint
                                modifierFlags: 0
                                    timestamp: 0
                                 windowNumber: 0
                                      context: nil
                                   characters: @"a"
                  charactersIgnoringModifiers: @"a"
                                    isARepeat: NO
                                      keyCode: 0];
  [views[1] keyDown: typing];
  testAssert (
      views[1]->fullInvalidations == 0,
      @"Typing at the live prompt does not invalidate the whole terminal");
  views[1]->fullInvalidations = views[1]->partialInvalidations = 0;
  terminalFeed (views[1], @"\033[?1000h\033[?1000l\033]0;title\007");
  testAssert (views[1]->fullInvalidations == 0
                  && views[1]->partialInvalidations == 0,
              @"Mouse modes and ignored OSC titles cause no repaint");
  [views[0] setValue: [NSNumber numberWithBool: NO] forKey: @"_blinkOn"];
  [views[1] setValue: [NSNumber numberWithBool: NO] forKey: @"_blinkOn"];
  testAssert (
      terminalCursorPixelVisible (views[0])
          && !terminalCursorPixelVisible (views[1]),
      @"Only the active terminal hides its cursor during the blink off phase");
  [windows[0] makeKeyAndOrderFront: nil];
  testAssert (terminalCursorPixelVisible (views[0])
                  && terminalCursorPixelVisible (views[1]),
              @"Switching active windows immediately restores both cursors");
  [views[0] setValue: [NSNumber numberWithBool: NO] forKey: @"_blinkOn"];
  [views[1] setValue: [NSNumber numberWithBool: NO] forKey: @"_blinkOn"];
  testAssert (!terminalCursorPixelVisible (views[0])
                  && terminalCursorPixelVisible (views[1]),
              @"Blinking follows the newly active terminal");
  [YCodePreferences setTerminalCursorBlink: NO];
  [views[0] setValue: [NSNumber numberWithBool: NO] forKey: @"_blinkOn"];
  testAssert (terminalCursorPixelVisible (views[0]),
              @"Disabling cursor blink keeps the active cursor steady");
  views[0]->fullInvalidations = views[0]->partialInvalidations = 0;
  [views[0] advanceBlink];
  testAssert (views[0]->fullInvalidations == 0
                  && views[0]->partialInvalidations == 0,
              @"Disabled cursor blink causes no repaint");
  terminalFeed (views[0], @"\033[5mX\033[0m");
  views[0]->fullInvalidations = views[0]->partialInvalidations = 0;
  [views[0] advanceBlink];
  testAssert (
      views[0]->fullInvalidations == 0 && views[0]->partialInvalidations > 0,
      @"ANSI blinking text still repaints with cursor blinking disabled");
  [views[0] setHidden: YES];
  views[0]->fullInvalidations = views[0]->partialInvalidations = 0;
  [views[0] advanceBlink];
  testAssert (views[0]->fullInvalidations == 0
                  && views[0]->partialInvalidations == 0,
              @"Hidden terminal tabs do not redraw for blinking text");
  [views[0] setHidden: NO];
  terminalFeed (views[0], @"\033[2J\033[H");
  [YCodePreferences setTerminalCursorBlink: YES];
  terminalFeed (views[0], @"\033[?25l");
  testAssert (!terminalCursorPixelVisible (views[0]),
              @"Application-requested hidden cursor remains hidden");
  NSArray *updates = [NSArray
      arrayWithObjects: @"\033[?25hhello", @"\rH", @"\033[2;2H中é",
                       @"\033[2;3HX", @"\033[3;1H\033[4;41m   \033[0m",
                       @"\033[3;2H\033[K", @"\033[?1049hother screen",
                       @"\033[?1049l", @"\033[2J\033[H", nil];
  NSEnumerator *enumerator = [updates objectEnumerator];
  NSString *update;
  while ((update = [enumerator nextObject]) != nil)
    {
      terminalFeed (views[0], update);
      [views[0] displayIfNeeded];
      NSData *partial = [[terminalRenderedPixels (views[0]) copy] autorelease];
      [views[0] setNeedsDisplay: YES];
      [views[0] displayIfNeeded];
      testAssert (
          [partial isEqual: terminalRenderedPixels (views[0])],
          @"Incremental painting matches a complete repaint (text, wide glyphs, decorations, alternate screen)");
    }
  [YCodePreferences resetTerminalPreferences];
  for (i = 0; i < 2; i++)
    {
      [windows[i] close];
      [views[i] release];
      [windows[i] release];
    }
}

static void
testNativeTerminalParser (void)
{
  YCodeTerminalTestView *view = [[YCodeTerminalTestView alloc]
      initWithFrame: NSMakeRect (0, 0, 800, 400)];
  YCodeTerminalTestView *other = [[YCodeTerminalTestView alloc]
      initWithFrame: NSMakeRect (0, 0, 800, 400)];
  YCodeTerminalGlyph cell;
  terminalFeed (view, @"\033[2;4H\033[s\033[H\033[");
  terminalFeed (view, @"uX");
  [view cellAtRow: 1 column: 3 cell: &cell];
  testAssert (cell.chars[0] == 'X',
              @"Native parser restores bpytop CSI s/u cursor across reads");
  terminalFeed (view, @"\033c\033[?69h\033[3;8s\033[?6hZ");
  [view cellAtRow: 0 column: 2 cell: &cell];
  testAssert (cell.chars[0] == 'Z',
              @"CSI s still sets enabled horizontal margins");
  terminalFeed (view, @"\033c\033[38:2::12:34:56mC\033[48:5:236m ");
  [view cellAtRow: 0 column: 0 cell: &cell];
  testAssert (cell.fg.rgb.red == 12 && cell.fg.rgb.blue == 56,
              @"Native parser accepts colon-delimited truecolor");
  terminalFeed (view, @"\033c\033[99999999999999999999;2HOK");
  testAssert ([[view screenText] hasPrefix: @"OK"],
              @"Overflowing terminal parameters are discarded");
  terminalFeed (view, @"\033c\033]2;");
  NSMutableData *oversized = [NSMutableData dataWithLength: 70000];
  memset ([oversized mutableBytes], 'z', [oversized length]);
  [view consumeData: oversized];
  terminalFeed (view, @"\007OK");
  testAssert (
      [[view screenText] hasPrefix: @"OK"],
      @"Oversized control strings are bounded and do not print payloads");
  terminalFeed (view, @"\033c中\033[1;2HX");
  [view cellAtRow: 0 column: 0 cell: &cell];
  testAssert (cell.width == 1 && !cell.chars[0],
              @"Overwriting wide continuation clears its leading glyph");
  terminalFeed (view, @"\033c\033[31mR\033]4;1;rgb:12/34/56\033\\");
  YCodeTerminalParser *parser = [view valueForKey: @"_terminal"];
  [view cellAtRow: 0 column: 0 cell: &cell];
  YCodeTerminalColor color = [parser resolvedColor: cell.fg];
  testAssert (color.rgb.red == 0x12 && color.rgb.blue == 0x56,
              @"OSC palette changes resolve existing indexed cells");
  terminalFeed (other, @"\033[31mR");
  [other cellAtRow: 0 column: 0 cell: &cell];
  color = [[other valueForKey: @"_terminal"] resolvedColor: cell.fg];
  testAssert (color.rgb.red != 0x12,
              @"Palette state is isolated between project terminals");
  terminalFeed (view, @"\033[6 q");
  testAssert ([[view valueForKey: @"_cursorShape"] intValue] == 3
                  && ![[view valueForKey: @"_cursorBlink"] boolValue],
              @"Program-controlled steady bar cursor reaches the renderer");
  [view takeOutput];
  terminalFeed (view, @"\033[?1004h");
  [parser focusChanged: YES];
  [parser focusChanged: NO];
  testAssert (
      [[view takeOutput]
          isEqual: [@"\033[I\033[O" dataUsingEncoding: NSUTF8StringEncoding]],
      @"Focus reporting follows the enabled terminal mode");
  terminalFeed (view, @"\033[?1002h\033[?1006h");
  [parser mouseAtRow: 2 column: 3 button: 1 pressed: YES modifiers: 0];
  [parser mouseAtRow: 2 column: 4 button: 0 pressed: YES modifiers: 0];
  [parser mouseAtRow: 2 column: 4 button: 1 pressed: NO modifiers: 0];
  testAssert (
      [[view takeOutput] isEqual: [@"\033[<0;4;3M\033[<32;5;3M\033[<0;5;3m"
                                     dataUsingEncoding: NSUTF8StringEncoding]],
      @"SGR mouse reporting preserves press, drag, and release");
  terminalFeed (view, @"\033c\033[?1000h");
  [parser mouseAtRow: 0 column: 0 button: 1 pressed: YES modifiers: 0];
  [parser mouseAtRow: 0 column: 0 button: 1 pressed: NO modifiers: 0];
  testAssert (
      [[view takeOutput] isEqual: [@"\033[M !!\033[M#!!"
                                     dataUsingEncoding: NSUTF8StringEncoding]],
      @"Legacy mouse reports remain byte-compatible");
  terminalFeed (view, @"\033c\033[?1049h\033[2;4H\033[s\033[H\033[u⣿");
  [view cellAtRow: 1 column: 3 cell: &cell];
  testAssert (cell.chars[0] == 0x28ff && cell.width == 1,
              @"bpytop braille graphs stay in their saved terminal cell");
  [view release];
  [other release];
}

void
testTerminal (NSString *temporaryDirectory)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedTerminalPreferences =
      [[defaults objectForKey: @"YCodeTerminalPreferences"] retain];
  [YCodePreferences resetTerminalPreferences];
  testNativeTerminalParser ();
  testTerminalRedrawing ();
  id savedWindowFrame =
      [[defaults objectForKey: @"NSWindow Frame YCodeMainWindow"] retain];
  YCodeTerminalTestView *view = [[YCodeTerminalTestView alloc]
      initWithFrame: NSMakeRect (0, 0, 800, 400)];
  testAssert (![view isRunning],
              @"Constructing a terminal does not start a shell");
  terminalFeed (view, @"abc\rZ\033[2;4HQ\033[1;2H\033[K");
  YCodeTerminalGlyph cell;
  [view cellAtRow: 0 column: 0 cell: &cell];
  testAssert (cell.chars[0] == 'Z',
              @"Terminal carriage return overwrites the current line");
  [view cellAtRow: 0 column: 1 cell: &cell];
  testAssert (cell.chars[0] == 0, @"Erase-to-end clears terminal cells");
  [view cellAtRow: 1 column: 3 cell: &cell];
  testAssert (cell.chars[0] == 'Q',
              @"ANSI absolute cursor addressing uses rows and columns");
  terminalFeed (view, @"\033[H\033[38;2;12;");
  terminalFeed (view, @"34;56;48;5;196;1;4mC");
  [view cellAtRow: 0 column: 0 cell: &cell];
  testAssert (
      cell.chars[0] == 'C' && cell.fg.rgb.red == 12 && cell.fg.rgb.green == 34
          && cell.fg.rgb.blue == 56 && cell.bg.index == 196
          && (cell.attributes & YCodeTerminalBold)
          && (cell.attributes & YCodeTerminalUnderline),
      @"Fragmented SGR supports truecolor, indexed color, bold, and underline");
  terminalFeed (view, @"\033[0m\033[2J\033[Hnormal\033[?1049h\033[Halternate");
  testAssert ([[view screenText] hasPrefix: @"alternate"],
              @"Full-screen applications get an alternate screen");
  terminalFeed (view, @"\033[?1049l");
  testAssert ([[view screenText] hasPrefix: @"normal"],
              @"Leaving alternate screen restores shell contents");
  terminalFeed (view, @"\033[2J\033[H\033(0lqk\033(B");
  testAssert ([[view screenText] hasPrefix: @"┌─┐"],
              @"DEC line drawing character set renders box characters");
  terminalFeed (view, @"\033[2J\033[H");
  NSData *unicode = [@"é中é" dataUsingEncoding: NSUTF8StringEncoding];
  NSUInteger byte;
  for (byte = 0; byte < [unicode length]; byte++)
    [view consumeData: [unicode subdataWithRange: NSMakeRange (byte, 1)]];
  testAssert (
      [[view screenText] hasPrefix: @"é中é"],
      @"Split UTF-8, wide characters, and combining marks survive reads");
  terminalFeed (view, @"\033[2J\033[H1\r\n2\r\n3\r\n4\033[2;3r\033[3;1H\n");
  [view cellAtRow: 0 column: 0 cell: &cell];
  testAssert (cell.chars[0] == '1',
              @"Scrolling margins preserve the line above the region");
  [view cellAtRow: 1 column: 0 cell: &cell];
  testAssert (cell.chars[0] == '3',
              @"Scrolling margins move only the selected region");
  terminalFeed (view, @"\033[r\033[2J\033[HABC\033[1;2H\033[@X");
  testAssert ([[view screenText] hasPrefix: @"AXBC"],
              @"Insert-character shifts terminal cells");
  terminalFeed (view, @"\033[1;2H\033[P");
  testAssert ([[view screenText] hasPrefix: @"ABC"],
              @"Delete-character shifts terminal cells back");
  terminalFeed (view, @"\033]0;untrusted title\007\033[2J\033[Hsafe");
  testAssert (
      [[view screenText] hasPrefix: @"safe"],
      @"OSC title bytes are consumed without printing escape payloads");
  int row;
  for (row = 0; row < 100; row++)
    terminalFeed (view, @"history\r\n");
  testAssert ([[view valueForKey: @"_history"] count] > 0,
              @"Terminal retains bounded scrollback");
  NSScroller *historyScroller = [view valueForKey: @"_historyScroller"];
  testAssert (
      [historyScroller knobProportion] < 1.0 &&
          [historyScroller doubleValue] == 1.0,
      @"Terminal scrollbar follows live output when history is available");
  [historyScroller setDoubleValue: 0];
  [historyScroller sendAction: [historyScroller action]
                           to: [historyScroller target]];
  testAssert (
      [[view valueForKey: @"_scrollOffset"] integerValue] ==
          [[view valueForKey: @"_history"] count],
      @"Dragging the scrollbar to the top reaches the oldest retained output");
  NSInteger previousOffset =
      [[view valueForKey: @"_scrollOffset"] integerValue];
  terminalFeed (view, @"new output\r\n");
  testAssert ([[view valueForKey: @"_scrollOffset"] integerValue]
                  == previousOffset + 1,
              @"New output preserves the position while browsing history");
  [historyScroller setDoubleValue: 1];
  [historyScroller sendAction: [historyScroller action]
                           to: [historyScroller target]];
  testAssert ([[view valueForKey: @"_scrollOffset"] integerValue] == 0,
              @"Dragging the scrollbar to the bottom returns to live output");
  terminalFeed (view, @"\033[?1049h");
  testAssert ([historyScroller knobProportion] == 1.0,
              @"Alternate screens do not expose shell history");
  terminalFeed (view, @"\033[?1049l");
  testAssert (
      [historyScroller knobProportion] < 1.0,
      @"Returning from an alternate screen restores the history scrollbar");
  terminalFeed (view, @"\033[3J\033[2J\033[H");
  testAssert (
      [[view valueForKey: @"_history"] count] == 0 &&
          [historyScroller knobProportion] == 1.0,
      @"Erase-scrollback clears retained history and disables the scrollbar");
  [view takeOutput];
  terminalFeed (view, @"\033[4;9H\033[6n");
  testAssert (
      [[view takeOutput]
          isEqual: [@"\033[4;9R" dataUsingEncoding: NSUTF8StringEncoding]],
      @"Device status query returns the current terminal cursor position");
  unichar arrow = NSUpArrowFunctionKey;
  NSString *up = [NSString stringWithCharacters: &arrow length: 1];
  NSEvent *upEvent = [NSEvent keyEventWithType: NSKeyDown
                                      location: NSZeroPoint
                                 modifierFlags: 0
                                     timestamp: 0
                                  windowNumber: 0
                                       context: nil
                                    characters: up
                   charactersIgnoringModifiers: up
                                     isARepeat: NO
                                       keyCode: 0];
  [view keyDown: upEvent];
  testAssert ([[view takeOutput]
                  isEqual: [@"\033[A" dataUsingEncoding: NSUTF8StringEncoding]],
              @"Normal cursor keys send CSI sequences");
  terminalFeed (view, @"\033[?1h");
  [view keyDown: upEvent];
  testAssert ([[view takeOutput]
                  isEqual: [@"\033OA" dataUsingEncoding: NSUTF8StringEncoding]],
              @"Application cursor mode switches keyboard sequences");
  terminalFeed (view, @"\033[?1l\033[?2004h");
  NSPasteboard *pasteboard = [view pasteboard];
  [pasteboard declareTypes: [NSArray arrayWithObject: NSStringPboardType]
                     owner: nil];
  [pasteboard setString: @"first\nsecond" forType: NSStringPboardType];
  [view paste: nil];
  testAssert (
      [[view takeOutput] isEqual: [@"\033[200~first\rsecond\033[201~"
                                     dataUsingEncoding: NSUTF8StringEncoding]],
      @"Bracketed paste wraps multiline clipboard text for supporting applications");
  terminalFeed (view, @"\033[?2004l\033[2J\033[Hcopy me");
  [view selectAll: nil];
  [view copy: nil];
  testAssert (
      [[pasteboard stringForType: NSStringPboardType] hasPrefix: @"copy me\n"],
      @"Terminal selection copies text without escape sequences");
  [view setValue: [NSNumber numberWithInt: -1] forKey: @"_selectionStart"];
  [view setValue: [NSNumber numberWithInt: -1] forKey: @"_selectionEnd"];
  terminalFeed (view, @"\033[2J\033[H");

  // Exercise AppKit drawing, including wide glyphs, in a real window.
  NSWindow *preview = [[NSWindow alloc]
      initWithContentRect: NSMakeRect (20, 20, 800, 400)
                styleMask: NSTitledWindowMask | NSClosableWindowMask
                          | NSResizableWindowMask
                  backing: NSBackingStoreBuffered
                    defer: NO];
  [preview setReleasedWhenClosed: NO];
  [preview setTitle: @"Ycode Terminal"];
  [preview setContentView: view];
  [preview makeKeyAndOrderFront: nil];
  terminalFeed (
      view,
      @"Ycode Terminal — ANSI / VT100\r\n\r\n\033[1mBold\033[0m  \033[4mUnderline\033[0m  \033[3mItalic\033[0m\r\n");
  for (row = 0; row < 16; row++)
    terminalFeed (
        view, [NSString stringWithFormat: @"\033[48;5;%dm  %2d  ", row, row]);
  terminalFeed (
      view,
      @"\033[0m\r\n\r\n\033[38;2;90;200;255mTruecolor\033[0m  UTF-8: café 中 é\r\n\r\n\033(0lqqqqqqqqqqqqqqqqqqqqk\r\nx\033(B ANSI line drawing  \033(0x\r\nmqqqqqqqqqqqqqqqqqqqqj\033(B\r\n\r\n$ ");
  [preview display];
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--terminal-preview"])
    {
      NSBitmapImageRep *bitmap =
          [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
      [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: @"/tmp/ycode-terminal-preview.png"
           atomically: YES];
    }
#ifndef _WIN32
  NSString *directory = [temporaryDirectory
      stringByAppendingPathComponent: @"Terminal Folder With Spaces"];
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSError *error = nil;
  testAssert ([view startInDirectory: directory error: &error] && error == nil,
              @"Launch interactive shell on a PTY");
  if ([view isRunning])
    {
      int child = [[view valueForKey: @"_child"] intValue];
      testAssert ([view startInDirectory: @"/" error: &error] &&
                      [[view valueForKey: @"_child"] intValue] == child,
                  @"Repeated opening preserves the project shell");
      [view
          sendData:
              [@"stty -echo; printf '\\033[2J\\033[H'; test -t 0 && printf '%s%s\\n' YCODE_ISTTY _YES; pwd\r"
                  dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert (
          terminalWait (view, @"YCODE_ISTTY_YES")
              && terminalWait (view, directory),
          @"Shell has a controlling terminal and starts in the project directory with spaces");
      [view sendData: [@"printf '%s%s\\n' YCODE_TERM_ \"$TERM\"\r"
                         dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert (terminalWait (view, @"YCODE_TERM_xterm-256color"),
                  @"Shell advertises the implemented terminal protocol");
      [view setFrameSize: NSMakeSize (640, 320)];
      NSString *dimensions =
          [NSString stringWithFormat: @"%@ %@", [view valueForKey: @"_rows"],
                                     [view valueForKey: @"_columns"]];
      [view sendData: [@"stty size\r" dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert (
          terminalWait (view, dimensions),
          @"Resizing propagates row and column counts through the PTY");
      // A foreground job must receive Ctrl-C through the PTY, not terminate Ycode.
      [view sendData: [@"sleep 30\r" dataUsingEncoding: NSUTF8StringEncoding]];
      [[NSRunLoop currentRunLoop]
          runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
      NSEvent *interrupt = [NSEvent keyEventWithType: NSKeyDown
                                            location: NSZeroPoint
                                       modifierFlags: NSControlKeyMask
                                           timestamp: 0
                                        windowNumber: [preview windowNumber]
                                             context: nil
                                          characters: @"\003"
                         charactersIgnoringModifiers: @"c"
                                           isARepeat: NO
                                             keyCode: 0];
      [view keyDown: interrupt];
      [view sendData: [@"printf '%s%s\\n' YCODE_INTERRUPT _OK\r"
                         dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert (terminalWait (view, @"YCODE_INTERRUPT_OK") &&
                      [view isRunning],
                  @"Ctrl-C interrupts the job and preserves the shell");
      if ([[NSFileManager defaultManager]
              isExecutableFileAtPath: @"/usr/bin/vim"])
        {
          [view
              sendData:
                  [@"/usr/bin/vim -Nu NONE -i NONE -n 'terminal editor.txt'\r"
                      dataUsingEncoding: NSUTF8StringEncoding]];
          NSDate *editorDeadline = [NSDate dateWithTimeIntervalSinceNow: 8];
          while (![[view valueForKey: @"_alternateScreen"] boolValue] &&
                 [editorDeadline timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop]
                runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
          testAssert ([[view valueForKey: @"_alternateScreen"] boolValue],
                      @"Vim enters its full-screen terminal mode");
          [view sendData: [@"iYcode terminal editor test\033:wq\r"
                             dataUsingEncoding: NSUTF8StringEncoding]];
          editorDeadline = [NSDate dateWithTimeIntervalSinceNow: 8];
          while ([[view valueForKey: @"_alternateScreen"] boolValue] &&
                 [editorDeadline timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop]
                runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
          testAssert (
              ![[view valueForKey: @"_alternateScreen"] boolValue] &&
                  [[NSString stringWithContentsOfFile:
                                 [directory stringByAppendingPathComponent:
                                                @"terminal editor.txt"]
                                             encoding: NSUTF8StringEncoding
                                                error: NULL]
                      isEqual: @"Ycode terminal editor test\n"],
              @"An interactive Vim session edits, saves, exits, and restores the shell screen");
        }
      if ([[[NSProcessInfo processInfo] arguments]
              containsObject: @"--terminal-bpytop"])
        {
          [preview
              setContentSize: NSMakeSize (
                                 [[view valueForKey: @"_cellWidth"] doubleValue]
                                         * 100
                                     + [NSScroller scrollerWidth],
                                 [[view valueForKey: @"_cellHeight"]
                                     doubleValue]
                                     * 35)];
          NSString *config = [temporaryDirectory
              stringByAppendingPathComponent: @"bpytop-config"];
          NSString *quoted =
              [config stringByReplacingOccurrencesOfString: @"'"
                                                withString: @"'\\''"];
          NSString *command = [NSString
              stringWithFormat: @"XDG_CONFIG_HOME='%@' /usr/bin/bpytop\r",
                               quoted];
          [view sendData: [command dataUsingEncoding: NSUTF8StringEncoding]];
          NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 6];
          while ([deadline timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop]
                runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
          NSString *screen = [view screenText];
          NSUInteger i, graphCells = 0;
          for (i = 0; i < [screen length]; i++)
            if ([screen characterAtIndex: i] >= 0x2800 &&
                [screen characterAtIndex: i] <= 0x28ff)
              graphCells++;
          testAssert (
              [[view valueForKey: @"_alternateScreen"] boolValue]
                  && graphCells > 0,
              @"Live bpytop draws braille graphs in its alternate screen");
          [preview display];
          NSBitmapImageRep *bitmap =
              [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
          [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
          [[bitmap representationUsingType: NSPNGFileType
                                properties: [NSDictionary dictionary]]
              writeToFile: @"/tmp/ycode-bpytop-native.png"
               atomically: YES];
          [view sendData: [@"q" dataUsingEncoding: NSUTF8StringEncoding]];
          deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
          while ([[view valueForKey: @"_alternateScreen"] boolValue] &&
                 [deadline timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop]
                runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
          testAssert (![[view valueForKey: @"_alternateScreen"] boolValue],
                      @"Live bpytop exits on q and restores the shell");
        }
      [view sendData: [@"exit\r" dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert (terminalWait (view, @"Shell exited.") && ![view isRunning],
                  @"Shell exit drains output and releases the PTY");
      [view restart: nil];
      testAssert ([view isRunning], @"Exited shells can be restarted");
      child = [[view valueForKey: @"_child"] intValue];
      [preview close];
      testAssert (![view isRunning],
                  @"Closing the project window hangs up its terminal");
      NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 3];
      while (kill (child, 0) == 0 && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop]
            runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
      testAssert (kill (child, 0) < 0 && errno == ESRCH,
                  @"Terminal cleanup reaps the shell without zombies");
    }
  error = nil;
  testAssert (
      ![view startInDirectory: [directory
                                  stringByAppendingPathComponent: @"missing"]
                        error: &error]
          && error != nil,
      @"Invalid terminal directories produce a useful error");
#endif
  [preview close];
  [preview release];
  [view release];

  // Verify project integration without launching a shell during normal startup.
  YCodeProject *project = [[YCodeProject alloc] init];
  NSError *loadError = nil;
  NSString *integrationDirectory = [temporaryDirectory
      stringByAppendingPathComponent: @"Terminal Integration"];
  [[NSFileManager defaultManager] createDirectoryAtPath: integrationDirectory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  testAssert ([project readFromURL: [NSURL fileURLWithPath: integrationDirectory]
                            ofType: @"YCodeMakeProjectType"
                             error: &loadError],
              @"Open a directory project for terminal integration");
  [project makeWindowControllers];
  YCodeWindowController *window =
      [[project windowControllers] objectAtIndex: 0];
  NSTabView *tabs = [window valueForKey: @"_bottomTabView"];
  YCodeTerminalView *terminal = RETAIN ([window valueForKey: @"_terminalView"]);
  testAssert ([tabs indexOfTabViewItemWithIdentifier: @"terminal"] != NSNotFound
                  && ![terminal isRunning],
              @"Project has a Terminal tab with no shell until selected");
#ifndef _WIN32
  [window setBottomPanelVisible: NO];
  [[window window] setContentSize: NSMakeSize (1100, 700)];
  [window openTerminal: nil];
  testAssert (
      [terminal isRunning] &&
          [[[tabs selectedTabViewItem] identifier] isEqual: @"terminal"],
      @"Open Terminal reveals its tab and starts a project shell");
  /* Let queued window/tab layout finish before measuring the visible PTY. */
  [[window window] displayIfNeeded];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
  int expectedColumns = MAX (
      2, (int)(([tabs contentRect].size.width - [NSScroller scrollerWidth]) /
               [[terminal valueForKey: @"_cellWidth"] doubleValue]));
  int expectedRows
      = MAX (2, (int)([tabs contentRect].size.height /
                      [[terminal valueForKey: @"_cellHeight"] doubleValue]));
  testAssert (
      [[terminal valueForKey: @"_columns"] intValue] == expectedColumns &&
          [[terminal valueForKey: @"_rows"] intValue] == expectedRows,
      @"Opening Terminal sizes its screen to the visible tab after the window was resized");
  [terminal sendData: [@"stty -echo; stty size\r"
                         dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      terminalWait (
          terminal,
          [NSString stringWithFormat: @"%d %d", expectedRows, expectedColumns]),
      @"The shell receives the visible terminal dimensions on first opening");
  [tabs selectTabViewItemWithIdentifier: @"console"];
  testAssert ([terminal isRunning],
              @"Switching tabs keeps the terminal session alive");
  int terminalChild = [[terminal valueForKey: @"_child"] intValue];
  [[window window] setContentSize: NSMakeSize (900, 600)];
  [tabs selectTabViewItemWithIdentifier: @"terminal"];
  [[window window] displayIfNeeded];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
  expectedColumns = MAX (
      2, (int)(([tabs contentRect].size.width - [NSScroller scrollerWidth]) /
               [[terminal valueForKey: @"_cellWidth"] doubleValue]));
  expectedRows
      = MAX (2, (int)([tabs contentRect].size.height /
                      [[terminal valueForKey: @"_cellHeight"] doubleValue]));
  testAssert (
      [[terminal valueForKey: @"_columns"] intValue] == expectedColumns &&
          [[terminal valueForKey: @"_child"] intValue] == terminalChild,
      @"Returning to Terminal updates its width without restarting the shell");
  [terminal sendData: [@"printf '\\033[2J\\033[H'; stty size\r"
                         dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      terminalWait (
          terminal,
          [NSString stringWithFormat: @"%d %d", expectedRows, expectedColumns]),
      @"The running shell receives the new dimensions when its tab is reopened");
  testAssert ([window isTerminalVisible], @"Selected Terminal tab is visible");
  YCodeTerminalMenuTestController *menuController =
      [YCodeTerminalMenuTestController new];
  menuController->terminalWindow = window;
  NSMenuItem *terminalItem =
      [[NSMenuItem alloc] initWithTitle: @"Open Terminal"
                                 action: @selector (openTerminal:)
                          keyEquivalent: @""];
  testAssert (
      [menuController validateMenuItem: terminalItem] &&
          [[terminalItem title] isEqual: @"Close Terminal"],
      @"Menu validation offers Close Terminal when the pane is visible");
  [menuController openTerminal: terminalItem];
  testAssert ([[terminalItem title] isEqual: @"Open Terminal"],
              @"Closing immediately updates the menu title");
  testAssert (![window isTerminalVisible] && ![window isBottomPanelVisible] &&
                  [terminal isRunning],
              @"Close Terminal hides the pane while preserving its shell");
  [window openTerminal: nil];
  testAssert ([window isTerminalVisible] &&
                  [[terminal valueForKey: @"_child"] intValue] == terminalChild,
              @"Open Terminal restores the same shell after closing the pane");
  [tabs selectTabViewItemWithIdentifier: @"console"];
  testAssert (![window isTerminalVisible],
              @"A different bottom tab does not count as an open Terminal");
  [window openTerminal: nil];
  testAssert ([window isTerminalVisible],
              @"Open Terminal switches from another visible bottom tab");
  menuController->terminalWindow = nil;
  testAssert (![menuController validateMenuItem: terminalItem] &&
                  [[terminalItem title] isEqual: @"Open Terminal"],
              @"Terminal menu resets and disables without a project window");
  [terminalItem release];
  [menuController release];
  [project close];
  testAssert (![terminal isRunning],
              @"Closing the project stops the terminal session");
#else
  [project close];
#endif
  [project release];
  [terminal release];
  if (savedWindowFrame)
    [defaults setObject: savedWindowFrame
                 forKey: @"NSWindow Frame YCodeMainWindow"];
  else
    [defaults removeObjectForKey: @"NSWindow Frame YCodeMainWindow"];
  [savedWindowFrame release];
  if (savedTerminalPreferences)
    [defaults setObject: savedTerminalPreferences
                 forKey: @"YCodeTerminalPreferences"];
  else
    [defaults removeObjectForKey: @"YCodeTerminalPreferences"];
  [savedTerminalPreferences release];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeTerminalPreferencesDidChangeNotification
                    object: nil];
}

void
testTerminalPreferences (NSString *temporaryDirectory)
{
  [NSApp finishLaunching];
  [NSApp activateIgnoringOtherApps: YES];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved = [[defaults objectForKey: @"YCodeTerminalPreferences"] retain];
  id editorFonts = [[defaults objectForKey: @"YCodeFonts"] retain];
  [defaults
      setObject: [NSDictionary
                    dictionaryWithObjectsAndKeys:
                        @"missing font", @"fontName", @"bad size", @"fontSize",
                        [NSNumber numberWithInt: -1], @"scrollbackLines",
                        [NSArray arrayWithObject: @"invalid"], @"foreground",
                        @"invalid", @"cursorBlink", nil]
         forKey: @"YCodeTerminalPreferences"];
  testAssert (
      [[YCodePreferences terminalFont] pointSize] == 13 &&
          [YCodePreferences terminalScrollbackLines] == 5000 &&
          [YCodePreferences terminalCursorBlink]
          && colorMatches ([YCodePreferences terminalForegroundColor],
                           230.0 / 255.0, 230.0 / 255.0, 230.0 / 255.0),
      @"Invalid saved terminal preferences fall back to usable defaults");
  [YCodePreferences resetTerminalPreferences];
  YCodeTerminalView *terminal =
      [[YCodeTerminalView alloc] initWithFrame: NSMakeRect (0, 0, 800, 400)];
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPopUpButton *groups =
      [app valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [groups selectItemWithTitle: @"Terminal"];
  [groups sendAction: [groups action] to: [groups target]];
  NSView *pane =
      [app valueForKeyPath: @"_preferencesController._terminalPreferencesView"];
  testAssert (
      ![pane isHidden] &&
          [[app valueForKeyPath: @"_preferencesController._fontPreferencesView"]
              isHidden],
      @"Preferences provides a separate Terminal section");
  NSButton *fontChoice =
      [app valueForKeyPath: @"_preferencesController._terminalFontChoice"];
  testAssert ([fontChoice isKindOfClass: [NSButton class]]
                  && ![fontChoice isKindOfClass: [NSPopUpButton class]],
              @"Terminal font uses the native Fonts panel");
#ifndef _WIN32
  [[NSFileManager defaultManager] createDirectoryAtPath: temporaryDirectory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSError *error = nil;
  testAssert ([terminal startInDirectory: temporaryDirectory error: &error],
              @"Start terminal for live preference updates");
  int child = [[terminal valueForKey: @"_child"] intValue];
#endif
  [fontChoice performClick: nil];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
  NSFontManager *manager = [NSFontManager sharedFontManager];
  NSFontPanel *fontPanel = [manager fontPanel: YES];
  [fontPanel setPanelFont: [manager convertFont: [YCodePreferences terminalFont]
                                        toSize: 20]
               isMultiple: NO];
  [fontPanel makeKeyAndOrderFront: nil];
  [manager modifyFontViaPanel: fontPanel];
  testAssert ([[YCodePreferences terminalFont] pointSize] == 20 &&
                  [[terminal valueForKey: @"_font"] pointSize] == 20,
              @"Native Fonts panel persists and updates the terminal font");
  [fontPanel orderOut: nil];
#ifndef _WIN32
  testAssert ([terminal isRunning] &&
                  [[terminal valueForKey: @"_child"] intValue] == child,
              @"Changing terminal preferences preserves the live shell");
  [terminal sendData: [@"stty -echo; stty size\r"
                         dataUsingEncoding: NSUTF8StringEncoding]];
  NSString *size =
      [NSString stringWithFormat: @"%@ %@", [terminal valueForKey: @"_rows"],
                                 [terminal valueForKey: @"_columns"]];
  testAssert (terminalWait (terminal, size),
              @"Font changes update the live shell's PTY dimensions");
#endif
  NSColorWell *foreground =
      [app valueForKeyPath: @"_preferencesController._terminalForegroundWell"];
  NSColorWell *background =
      [app valueForKeyPath: @"_preferencesController._terminalBackgroundWell"];
  terminalFeed (terminal, @"\033[2J\033[H\033[31mX\033[0m preserved");
  [foreground activate: YES];
  [[NSColorPanel sharedColorPanel]
      setColor: [NSColor colorWithCalibratedRed: 0.2
                                         green: 0.8
                                          blue: 0.6
                                         alpha: 1]];
  [foreground deactivate];
  [background activate: YES];
  [[NSColorPanel sharedColorPanel]
      setColor: [NSColor colorWithCalibratedRed: 0.1
                                         green: 0.15
                                          blue: 0.2
                                         alpha: 1]];
  [background deactivate];
  testAssert (
      colorMatches ([terminal valueForKey: @"_foregroundColor"], 0.2, 0.8, 0.6)
          && colorMatches ([terminal valueForKey: @"_backgroundColor"], 0.1,
                           0.15, 0.2),
      @"Terminal color controls immediately update default foreground and background");
  YCodeTerminalGlyph cell;
  [terminal cellAtRow: [[terminal valueForKey: @"_history"] count]
               column: 0
                 cell: &cell];
  testAssert (
      cell.fg.index == 1 &&
          [[terminal screenText] rangeOfString: @"preserved"].location
              != NSNotFound,
      @"Preference changes retain terminal text and explicit ANSI colors");
  testAssert (colorMatches ([YCodePreferences terminalCursorColor], 1, 0, 0),
              @"Cursor defaults to red");
  NSColorWell *cursorWell =
      [app valueForKeyPath: @"_preferencesController._terminalCursorWell"];
  [cursorWell activate: YES];
  [[NSColorPanel sharedColorPanel] setColor: [NSColor greenColor]];
  [cursorWell deactivate];
  [[NSColorPanel sharedColorPanel] orderOut: nil];
  NSPopUpButton *shape = [app
      valueForKeyPath: @"_preferencesController._terminalCursorShapeChoice"];
  NSInteger cursorShape;
  for (cursorShape = 0; cursorShape <= 4; cursorShape++)
    {
      [shape selectItemAtIndex: cursorShape];
      [shape sendAction: [shape action] to: [shape target]];
      testAssert (
          [YCodePreferences terminalCursorShape] == cursorShape &&
              [[terminal valueForKey: @"_preferredCursorShape"] integerValue]
                  == cursorShape,
          @"Cursor shape selection persists and updates existing terminals");
    }
  testAssert (colorMatches ([terminal valueForKey: @"_cursorColor"], 0, 1, 0),
              @"Color panel changes the live cursor color");
  NSUInteger i;
  for (i = 0; i < 100; i++)
    terminalFeed (terminal, @"scrollback\r\n");
  testAssert ([[terminal valueForKey: @"_history"] count] > 0,
              @"Populate scrollback before reducing its limit");
  NSPopUpButton *scrollback = [app
      valueForKeyPath: @"_preferencesController._terminalScrollbackChoice"];
  [scrollback selectItemWithTitle: @"0"];
  [scrollback sendAction: [scrollback action] to: [scrollback target]];
  terminalFeed (terminal, @"more\r\n");
  testAssert (
      [YCodePreferences terminalScrollbackLines] == 0 &&
          [[terminal valueForKey: @"_history"] count] == 0,
      @"Setting scrollback to zero discards history and stops retaining new lines");
  NSButton *bell
      = [app valueForKeyPath: @"_preferencesController._terminalBellCheckbox"],
      *blink
      = [app valueForKeyPath: @"_preferencesController._terminalBlinkCheckbox"];
  [bell setState: NSOffState];
  [bell sendAction: [bell action] to: [bell target]];
  [blink setState: NSOffState];
  [blink sendAction: [blink action] to: [blink target]];
  testAssert (![[terminal valueForKey: @"_audibleBell"] boolValue]
                  && ![[terminal valueForKey: @"_allowCursorBlink"] boolValue],
              @"Bell and cursor-blink controls update existing terminals");
  YCodeTerminalView *newTerminal =
      [[YCodeTerminalView alloc] initWithFrame: NSMakeRect (0, 0, 800, 400)];
  testAssert (
      [[newTerminal valueForKey: @"_font"] pointSize] == 20
          && colorMatches ([newTerminal valueForKey: @"_foregroundColor"], 0.2,
                           0.8, 0.6)
          && ![[newTerminal valueForKey: @"_audibleBell"] boolValue],
      @"New terminals load saved preferences");
  NSWindow *renderWindow =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 800, 400)
                                  styleMask: NSBorderlessWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [renderWindow setReleasedWhenClosed: NO];
  [renderWindow setContentView: newTerminal];
  [renderWindow orderFront: nil];
  terminalFeed (newTerminal, @"M\r\n");
  for (cursorShape = 1; cursorShape <= 4; cursorShape++)
    {
      [YCodePreferences setTerminalCursorShape: cursorShape];
      [renderWindow display];
      NSBitmapImageRep *bitmap = [newTerminal
          bitmapImageRepForCachingDisplayInRect: [newTerminal bounds]];
      [newTerminal cacheDisplayInRect: [newTerminal bounds]
                     toBitmapImageRep: bitmap];
      NSUInteger x, y, cursorPixels = 0, textPixels = 0;
      NSUInteger width =
          [[newTerminal valueForKey: @"_cellWidth"] unsignedIntegerValue];
      NSUInteger height =
          [[newTerminal valueForKey: @"_cellHeight"] unsignedIntegerValue];
      for (y = 0; y < height * 2; y++)
        for (x = 0; x < width; x++)
          {
            NSColor *pixel = [bitmap colorAtX: x y: y];
            if (colorMatches (pixel, 0, 1, 0))
              cursorPixels++;
            if (colorMatches (pixel, 0.2, 0.8, 0.6))
              textPixels++;
          }
      NSUInteger expected = cursorShape == 1   ? width * height
                            : cursorShape == 2 ? 2 * (width + height) - 4
                            : cursorShape == 3 ? 2 * height
                                               : 2 * width;
      testAssert (cursorPixels == expected,
                  @"Rendered cursor uses the selected color and shape");
      testAssert (
          textPixels > 0
              && colorMatches ([bitmap colorAtX: 400 y: 200], 25.0 / 255.0,
                               38.0 / 255.0, 51.0 / 255.0),
          @"Terminal renders the selected default foreground and background colors");
    }
  [renderWindow close];
  [renderWindow release];
  [newTerminal release];
  NSPanel *panel =
      [app valueForKeyPath: @"_preferencesController._preferencesPanel"];
  [panel display];
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--terminal-preferences-preview"])
    {
      NSView *content = [panel contentView];
      NSBitmapImageRep *bitmap =
          [content bitmapImageRepForCachingDisplayInRect: [content bounds]];
      [content cacheDisplayInRect: [content bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: @"/tmp/ycode-terminal-preferences.png"
           atomically: YES];
    }
  NSEnumerator *controls = [[pane subviews] objectEnumerator];
  id control;
  BOOL reset = NO;
  while ((control = [controls nextObject]) != nil)
    {
      if ([control isKindOfClass: [NSButton class]] &&
          [[control title] isEqual: @"Restore Defaults"])
        {
          [control performClick: nil];
          reset = YES;
          break;
        }
    }
  testAssert (
      reset && [[terminal valueForKey: @"_font"] pointSize] == 13 &&
          [YCodePreferences terminalScrollbackLines] == 5000 &&
          [YCodePreferences terminalAudibleBell] &&
          [YCodePreferences terminalCursorBlink],
      @"Restore Defaults resets only Terminal settings and updates open views");
  testAssert (
      editorFonts == [defaults objectForKey: @"YCodeFonts"] ||
          [editorFonts isEqual: [defaults objectForKey: @"YCodeFonts"]],
      @"Terminal preferences leave editor and other pane fonts unchanged");
  [groups selectItemWithTitle: @"Editor"];
  [groups sendAction: [groups action] to: [groups target]];
  testAssert ([pane isHidden],
              @"Changing preference groups hides Terminal controls");
  [terminal stop];
  [terminal release];
  [panel close];
  [app autorelease];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeTerminalPreferences"];
  else
    [defaults removeObjectForKey: @"YCodeTerminalPreferences"];
  [saved release];
  [editorFonts release];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeTerminalPreferencesDidChangeNotification
                    object: nil];
}
