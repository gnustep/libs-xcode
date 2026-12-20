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
testGitOutputEscapes (void)
{
  YCodeGitController *git =
      [[YCodeGitController alloc] initWithWindowController: nil];
  NSTextView *details = [git valueForKey: @"_details"];
  [git performSelector: @selector (setDetailsOutput:)
            withObject:
                @"\033[31mred\033[0m normal\033]0;hidden title\007\033[2K!"];
  testAssert (
      [[details string] isEqual: @"red normal!"],
      @"Git output decodes ANSI colors and consumes OSC and cursor controls");
  NSTextStorage *storage = [details textStorage];
  NSColor *red = [storage attribute: NSForegroundColorAttributeName
                            atIndex: 0
                     effectiveRange: NULL];
  NSColor *normal = [storage attribute: NSForegroundColorAttributeName
                               atIndex: 3
                        effectiveRange: NULL];
  testAssert (![red isEqual: normal] &&
                  [normal isEqual: [YCodePreferences terminalForegroundColor]],
              @"ANSI reset restores the Git terminal foreground");
  [git performSelector: @selector (setDetailsOutput:)
            withObject: @"ready \033[3"];
  testAssert ([[details string] isEqual: @"ready "],
              @"Git streaming output hides incomplete escape sequences");
  [git performSelector: @selector (setDetailsOutput:)
            withObject: @"ready \033[32mdone\033[39m!"];
  testAssert ([[details string] isEqual: @"ready done!"],
              @"Git cumulative output completes a split escape sequence");
  [git performSelector: @selector (setDetailsOutput:)
            withObject: @"new command"];
  testAssert ([[[details textStorage] attribute: NSForegroundColorAttributeName
                                        atIndex: 0
                                 effectiveRange: NULL]
                  isEqual: [YCodePreferences terminalForegroundColor]],
              @"Git styles do not leak into the next command");
  [git performSelector: @selector (setDetailsOutput:)
            withObject: @"\033[1mheader\033[0m\n+added\n-removed\n"];
  [git performSelector: @selector (colorDiff)];
  testAssert (
      [[details string] isEqual: @"header\n+added\n-removed\n"]
          && ![[[details textStorage] attribute: NSForegroundColorAttributeName
                                        atIndex: 7
                                 effectiveRange: NULL]
              isEqual: [[details textStorage]
                               attribute: NSForegroundColorAttributeName
                                 atIndex: 14
                          effectiveRange: NULL]],
      @"Git diff highlighting uses decoded line positions");
  [git setValue: @"push" forKey: @"_operation"];
  [git
      performSelector: @selector (setDetailsOutput:)
           withObject:
               @"Enumerating objects: 4, done.\nWriting objects:  25%\rWriting objects: 100%\033[K\nremote: checking\rremote: done\033[K\n"];
  YCodeTerminalView *progress = [git valueForKey: @"_progress"];
  NSString *screen = [progress screenText];
  testAssert (![progress isHidden] && [[details enclosingScrollView] isHidden]
                  && ![progress isRunning],
              @"Push uses the terminal renderer without starting a shell");
  testAssert (
      [screen rangeOfString: @"25%"].location == NSNotFound &&
          [screen rangeOfString: @"Writing objects: 100%"].location
              != NSNotFound
          && [screen rangeOfString: @"remote: done"].location != NSNotFound &&
          [screen rangeOfString: @"checking"].location == NSNotFound,
      @"Push carriage returns and erase-line controls replace progress in place");
  YCodeTerminalParser *parser = [progress valueForKey: @"_terminal"];
  YCodeTerminalGlyph glyph;
  testAssert ([parser getGlyph: &glyph row: 1 column: 0] && glyph.chars[0] == 'W',
              @"Piped push newlines begin at column zero");
  [progress resetOutput];
  [progress consumeData: [@"Writing objects:  25%\r\033["
                            dataUsingEncoding: NSUTF8StringEncoding]];
  [progress consumeData: [@"2KWriting objects: 100%\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [[progress screenText] rangeOfString: @"Writing objects: 100%"].location
              != NSNotFound
          &&
          [[progress screenText] rangeOfString: @"25%"].location == NSNotFound,
      @"Push terminal preserves parser state across output chunks");
  [git
      performSelector: @selector (setDetailsOutput:)
           withObject:
               @"Git push complete.\nWriting objects: 25%\rWriting objects: 100%\n"];
  testAssert (
      [[progress screenText] rangeOfString: @"Git push complete."].location
              != NSNotFound
          &&
          [[progress screenText] rangeOfString: @"25%"].location == NSNotFound,
      @"Completed push output retains terminal progress semantics");
  [git setValue: @"history" forKey: @"_operation"];
  [git performSelector: @selector (setDetailsOutput:)
            withObject: @"commit history"];
  testAssert ([progress isHidden] && ![[details enclosingScrollView] isHidden]
                  && [[details string] isEqual: @"commit history"],
              @"History restores the selectable transcript after a push");
  [git release];
}
