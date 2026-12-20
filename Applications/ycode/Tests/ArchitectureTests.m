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
testArchitectureSelection (NSString *temporaryDirectory)
{
  NSString *directory = [temporaryDirectory
      stringByAppendingPathComponent: @"Architecture Project"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"ARCH = make-default\nall:\n\t@echo arch=$(ARCH) toolchain=$$YCODE_TOOLCHAIN_TEST\n"
      writeToFile: [directory stringByAppendingPathComponent: @"Makefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project readFromURL: [NSURL fileURLWithPath: directory]
                ofType: @"YCodeMakeProjectType"
                 error: NULL];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  NSToolbar *toolbar = [[window window] toolbar];
  NSArray *identifiers = [[toolbar items] valueForKey: @"itemIdentifier"];
  NSUInteger index = [identifiers indexOfObject: @"architecture"];
  testAssert (index != NSNotFound
                  && index == [identifiers indexOfObject: @"scheme"] + 1,
              @"Architecture selector is immediately after Target");
  if (index == NSNotFound)
    {
      [window close];
      [window release];
      [project release];
      return;
    }
  NSUInteger statusIndex = [identifiers indexOfObject: @"buildStatus"];
  testAssert (
      statusIndex == index + 1 && statusIndex + 1 < [identifiers count] &&
          [[identifiers objectAtIndex: statusIndex + 1]
              isEqual: NSToolbarSeparatorItemIdentifier],
      @"Project status follows Architecture with a separator after it");
  NSTextField *statusField = statusIndex == NSNotFound
                                 ? nil
                                 : (NSTextField *)[[[toolbar items]
                                       objectAtIndex: statusIndex] view];
  testAssert (
      [[statusField stringValue] isEqual: @"Architecture Project - Ready - —"],
      @"Status starts with the project name and Ready before any build");
  NSUserDefaults *colorDefaults = [NSUserDefaults standardUserDefaults];
  id savedColors = [[colorDefaults objectForKey: @"YCodeEditorColors"] retain];
  NSColor *savedBackground = [[statusField backgroundColor] retain];
  [colorDefaults removeObjectForKey: @"YCodeEditorColors"];
  [statusField setBackgroundColor: [NSColor blackColor]];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorColorsDidChange"
                    object: nil];
  testAssert (colorMatches ([statusField textColor], 1, 1, 1),
              @"Status text inverts a dark background without a saved color");
  [statusField setBackgroundColor: [NSColor whiteColor]];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorColorsDidChange"
                    object: nil];
  testAssert (colorMatches ([statusField textColor], 0, 0, 0),
              @"Status text inverts a light background without a saved color");
  [colorDefaults
      setObject: [NSDictionary
                    dictionaryWithObject:
                        [NSArray
                            arrayWithObjects: [NSNumber numberWithDouble: 0.2],
                                             [NSNumber numberWithDouble: 0.4],
                                             [NSNumber numberWithDouble: 0.6],
                                             nil]
                                  forKey: @"text"]
         forKey: @"YCodeEditorColors"];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorColorsDidChange"
                    object: nil];
  testAssert (colorMatches ([statusField textColor], 0.2, 0.4, 0.6),
              @"Status text follows the saved editor text color");
  if (savedColors)
    [colorDefaults setObject: savedColors forKey: @"YCodeEditorColors"];
  else
    [colorDefaults removeObjectForKey: @"YCodeEditorColors"];
  [statusField setBackgroundColor: savedBackground];
  [savedBackground release];
  [savedColors release];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorColorsDidChange"
                    object: nil];
  NSString *gitDirectory = [directory stringByAppendingPathComponent: @".git"];
  [manager createDirectoryAtPath: gitDirectory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *head = [gitDirectory stringByAppendingPathComponent: @"HEAD"];
  [@"ref: refs/heads/feature/status\n" writeToFile: head
                                        atomically: YES
                                          encoding: NSUTF8StringEncoding
                                             error: NULL];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSApplicationDidBecomeActiveNotification
                    object: NSApp];
  testAssert (
      [[statusField stringValue]
          isEqual: @"Architecture Project - Git: feature/status - Ready - —"],
      @"Status shows the current branch, including unborn branches");
  testAssert (
      [[YCodeGitController
          branchForDirectory: [directory
                                 stringByAppendingPathComponent: @"Sources"]]
          isEqual: @"feature/status"],
      @"Branch discovery searches parent directories");
  [@"0123456789012345678901234567890123456789\n"
      writeToFile: head
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSApplicationDidBecomeActiveNotification
                    object: NSApp];
  testAssert (
      [[statusField stringValue] isEqual: @"Architecture Project - Ready - —"],
      @"Detached HEAD removes the branch from status on activation");
  [manager removeItemAtPath: gitDirectory error: NULL];
  NSString *metadata =
      [directory stringByAppendingPathComponent: @"worktree metadata"];
  [manager createDirectoryAtPath: metadata
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"ref: refs/heads/worktree\n"
      writeToFile: [metadata stringByAppendingPathComponent: @"HEAD"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [@"gitdir: worktree metadata\n" writeToFile: gitDirectory
                                   atomically: YES
                                     encoding: NSUTF8StringEncoding
                                        error: NULL];
  testAssert (
      [[YCodeGitController branchForDirectory: directory] isEqual: @"worktree"],
      @"Branch discovery follows relative gitfiles with spaces");
  [manager removeItemAtPath: gitDirectory error: NULL];
  [manager removeItemAtPath: metadata error: NULL];
  YCodeEditorController *editor = [window editorController];
  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: [directory stringByAppendingPathComponent: @"cursor.txt"]
               content: @"first\r\nsecond\n"];
  [editor setCurrentDocument: document];
  NSTextView *textView = [document textView];
  [textView setSelectedRange: NSMakeRange (0, 0)];
  testAssert (
      [[statusField stringValue]
          isEqual: @"Architecture Project - UTF-8 - Col 1, Row 1 - Ready - —"],
      @"Status places one-based cursor coordinates between project and activity");
  [textView setSelectedRange: NSMakeRange (10, 0)];
  testAssert (
      [[statusField stringValue] rangeOfString: @"Col 4, Row 2"].location
          != NSNotFound,
      @"Cursor status updates on movement and handles CRLF");
  [textView setSelectedRange: NSMakeRange (14, 0)];
  testAssert (
      [[statusField stringValue] rangeOfString: @"Col 1, Row 3"].location
          != NSNotFound,
      @"Trailing newline starts a new row at EOF");
  [textView setString: @"abc"];
  [textView setSelectedRange: NSMakeRange (3, 0)];
  testAssert (
      [[statusField stringValue] rangeOfString: @"Col 4, Row 1"].location
          != NSNotFound,
      @"Unterminated line includes the caret at EOF");
  NSString *latinPath =
      [directory stringByAppendingPathComponent: @"encoding.txt"];
  [@"café" writeToFile: latinPath
            atomically: YES
              encoding: NSISOLatin1StringEncoding
                 error: NULL];
  YCodeEditorDocument *latinDocument =
      [[YCodeEditorDocument alloc] initWithFilePath: latinPath];
  [latinDocument loadFromFile];
  [editor setCurrentDocument: latinDocument];
  testAssert (
      [[statusField stringValue] rangeOfString: @" - ISO-8859-1 - "].location
          != NSNotFound,
      @"Switching files displays the current document's detected encoding");
  [editor setCurrentDocument: document];
  testAssert ([[statusField stringValue] rangeOfString: @" - UTF-8 - "].location
                  != NSNotFound,
              @"Switching back restores the UTF-8 encoding status");
  [latinDocument release];
  [editor setCurrentDocument: nil];
  testAssert (
      [[statusField stringValue] isEqual: @"Architecture Project - Ready - —"],
      @"Closing the text editor clears encoding and cursor coordinates");
  [document release];
  NSPopUpButton *selector
      = (NSPopUpButton *)[[[toolbar items] objectAtIndex: index] view];
  YCodeBuildSystem *build = [project buildSystem];
  testAssert ([build architecture] == nil &&
                  [selector indexOfSelectedItem] == 0,
              @"Architecture defaults to Native");
  NSString *native = [YCodeBuildSystem hostArchitecture];
  [selector selectItemWithTitle: native];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert ([[build architecture] isEqual: native] && [build build],
              @"Toolbar architecture selection starts a native build");
  testAssert (
      [[statusField stringValue] rangeOfString: @" - Building - "].location
          != NSNotFound,
      @"Status changes immediately when a build starts");
  waitForBuild (build, NO);
  testAssert (
      [[statusField stringValue] hasPrefix: @"Architecture Project - Ready - "]
          && [[statusField stringValue] hasSuffix: @"s"],
      @"Completed build displays Ready and elapsed build seconds");
  NSString *completedStatus = [[statusField stringValue] copy];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
  testAssert ([[statusField stringValue] isEqual: completedStatus],
              @"Elapsed build time stops advancing when the build finishes");
  [completedStatus release];
  testAssert ([build status] == YCodeBuildStatusSuccess &&
                  [[build buildOutput]
                      rangeOfString: [@"arch=" stringByAppendingString: native]]
                          .location
                      != NSNotFound,
              @"Architecture reaches make as a command-line variable");
  NSString *foreign = [native isEqual: @"arm64"] ? @"x86_64" : @"arm64";
  [selector selectItemWithTitle: foreign];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert (
      ![build build] && [build status] == YCodeBuildStatusFailed &&
          [[build buildErrors] rangeOfString: @"toolchain"].location
              != NSNotFound,
      @"An unconfigured cross-build fails instead of silently using the host toolchain");
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
  testAssert (
      [[statusField stringValue] rangeOfString: @" - Failed - "].location
          != NSNotFound,
      @"Failed build appears in the toolbar status");
  NSDictionary *environment =
      [NSDictionary dictionaryWithObject: @"selected"
                                  forKey: @"YCODE_TOOLCHAIN_TEST"];
  [[NSDictionary
      dictionaryWithObject: [NSDictionary dictionaryWithObject: environment
                                                       forKey: foreign]
                    forKey: @"ArchitectureEnvironments"]
      writeToFile: [directory stringByAppendingPathComponent: @".ycode.plist"]
       atomically: YES];
  testAssert ([build build],
              @"Configured architecture environment can launch make");
  waitForBuild (build, NO);
  testAssert (
      [[build buildOutput]
          rangeOfString: [NSString
                            stringWithFormat: @"arch=%@ toolchain=selected",
                                             foreign]]
              .location
          != NSNotFound,
      @"Selected architecture and its environment reach the build process");
  YCodeProject *reopened = [YCodeProject new];
  [reopened setProjectPath: directory];
  testAssert ([[[reopened buildSystem] architecture] isEqual: foreign],
              @"Architecture is persisted per project");
  [reopened release];
  [selector selectItemAtIndex: 0];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert ([build build],
              @"Native remains available after a cross-toolchain selection");
  waitForBuild (build, NO);
  testAssert (
      [[build buildOutput] rangeOfString: @"arch=make-default toolchain=\n"]
                  .location
              != NSNotFound
          && [[build buildEnvironment] objectForKey: @"YCODE_TOOLCHAIN_TEST"]
                 == nil,
      @"Returning to Native restores original arguments and environment without leaking overrides");
  [@"all:\n\t@sleep 1\nclean:\n\t@echo cleaned\ntest:\n\t@echo tested\n"
      writeToFile: [directory stringByAppendingPathComponent: @"Makefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert ([build clean], @"Status fixture can start cleaning");
  testAssert (
      [[statusField stringValue] rangeOfString: @" - Cleaning - "].location
          != NSNotFound,
      @"Cleaning appears in toolbar status");
  waitForBuild (build, NO);
  testAssert ([build build], @"Status fixture can start a timed build");
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.25]];
  testAssert (
      [[statusField stringValue] rangeOfString: @" - Building - "].location
              != NSNotFound
          && ![[statusField stringValue] hasSuffix: @"0.0s"],
      @"Build elapsed time advances live");
  [build stop];
  testAssert (
      [[statusField stringValue] rangeOfString: @" - Cancelled - "].location
          != NSNotFound,
      @"Stopped builds show Cancelled");
  waitForBuild (build, NO);
  [window setProject: nil];
  testAssert ([[statusField stringValue] isEqual: @"No Project - Ready - —"],
              @"Closing a project clears its status and duration");
  [window close];
  [window release];
  [project release];
}
