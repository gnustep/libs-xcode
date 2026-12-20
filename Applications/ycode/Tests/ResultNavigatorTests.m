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
waitForDebugger (YCodeBuildSystem *build)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 10];
  while ([deadline timeIntervalSinceNow] > 0 && [build isBusy]
         && ![[build debugger] isReady])
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
}

void
testResultNavigation (NSString *temporaryDirectory)
{
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Test Sources"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"all:\n" writeToFile: [root stringByAppendingPathComponent: @"Makefile"]
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  NSString *path = [root stringByAppendingPathComponent: @"Several Tests.mm"];
  NSString *source
      = @"@implementation Other\n- (void)testOne {}\n@end\n// @implementation Example - (void)testOne {} @end\n@implementation Example\n/* - (void)testOne {} */\n- (void)\ntestOne\n{ NSString *s = @\"@end\"; }\n- (void)testTwo {}\n@end\n";
  NSString *padding = [@"" stringByPaddingToLength: 200
                                        withString: @"\n"
                                   startingAtIndex: 0];
  source = [NSString stringWithFormat: @"%@%@%@", padding, source, padding];
  [source writeToFile: path
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  NSString *swiftPath =
      [root stringByAppendingPathComponent: @"SwiftTests.swift"];
  [@"class SwiftTests: XCTestCase {\n func testSwift() { }\n}\n"
      writeToFile: swiftPath
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  YCodeProject *project = [YCodeProject new];
  testAssert ([project readFromURL: [NSURL fileURLWithPath: root]
                            ofType: @"YCodeMakeProjectType"
                             error: NULL],
              @"Open test navigation fixture");
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  YCodeBuildSystem *build = [project buildSystem];
  [window buildSystemDidStartTests: build];
  [window buildSystem: build
      didReceiveOutput:
          @"Test Case '-[Example testOne]' passed.\nXCTest: Example.testTwo FAILED\nTest Case 'Module.SwiftTests.testSwift()' passed.\nTest Case '-[Missing testOne]' failed.\n"];
  [window buildSystemDidFinishTests: build success: NO];
  NSTableView *table = [window valueForKeyPath: @"_tests._testResultsTable"];
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 0]
      byExtendingSelection: NO];
  YCodeEditorDocument *document = [[window editorController] currentDocument];
  NSRange expected = [source rangeOfString: @"testOne\n{"];
  testAssert (
      [[document filePath] isEqual: path]
          && NSEqualRanges ([document selectedRange],
                            NSMakeRange (expected.location, 7)),
      @"Clicking a result opens the matching class implementation and method, ignoring comments and other classes");
  NSTextView *textView = [document textView];
  NSLayoutManager *layout = [textView layoutManager];
  NSRange glyphs = [layout glyphRangeForCharacterRange: [document selectedRange]
                                  actualCharacterRange: NULL];
  NSRect methodRect =
      [layout boundingRectForGlyphRange: glyphs
                        inTextContainer: [textView textContainer]];
  CGFloat methodY = NSMidY (methodRect) + [textView textContainerOrigin].y;
  testAssert (
      fabs (methodY - NSMidY ([textView visibleRect])) < 2,
      @"Test navigation centers the method vertically in the editor viewport");
  NSString *edited = [@"// unsaved lines\n\n" stringByAppendingString: source];
  [document setContent: edited];
  [document setModified: YES];
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 1]
      byExtendingSelection: NO];
  expected = [edited rangeOfString: @"testTwo"];
  testAssert (
      NSEqualRanges ([document selectedRange], expected) &&
          [document isModified],
      @"GNUstep XCTest results navigate using unsaved editor text without discarding edits");
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 2]
      byExtendingSelection: NO];
  YCodeEditorDocument *swift = [[window editorController] currentDocument];
  testAssert ([[swift filePath] isEqual: swiftPath] &&
                  [[[swift content] substringWithRange: [swift selectedRange]]
                      isEqual: @"testSwift"],
              @"Module-qualified Swift results navigate to the test method");
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 3]
      byExtendingSelection: NO];
  testAssert (
      [[window editorController] currentDocument] == swift,
      @"Unresolved tests do not navigate to a different class with the same method name");
  [document setModified: NO];
  [window close];
  [window release];
  [project release];
}

void
testSearchAndTestNavigator (NSString *temporaryDirectory)
{
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Search And Tests"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  YCodeProject *document = [YCodeProject new];
  PBXProject *project = AUTORELEASE ([PBXProject new]);
  PBXGroup *group = AUTORELEASE ([PBXGroup new]);
  [group setSourceTree: @"<group>"];
  [project setMainGroup: group];
  [document setProject: project];
  [document
      setProjectPath: [root
                         stringByAppendingPathComponent: @"Search.xcodeproj"]];
  NSString *first = [root stringByAppendingPathComponent: @"First File.m"];
  NSString *second = [root stringByAppendingPathComponent: @"Second.txt"];
  [@"one\r\nneedle NEEDLE\n" writeToFile: first
                              atomically: YES
                                encoding: NSUTF8StringEncoding
                                   error: NULL];
  [@"needle" writeToFile: second
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  [document addFilesToProject: [NSArray arrayWithObjects: first, second, nil]];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: document];
  [window showWindow: nil];
  NSSearchField *field =
      [window valueForKeyPath: @"_search._projectSearchField"];
  [field setStringValue: @"needle"];
  [window searchProject: nil];
  NSArray *results = [window valueForKeyPath: @"_search._searchResults"];
  testAssert ([results count] == 3,
              @"Search includes every occurrence in all project text files");
  NSTableView *table = [window valueForKeyPath: @"_search._searchResultsTable"];
  NSTabView *navigatorTabs = [window valueForKey: @"_navigatorTabView"];
  [navigatorTabs selectTabViewItemWithIdentifier: @"search"];
  NSScrollView *resultsScroll = [table enclosingScrollView];
  NSView *searchView = [[navigatorTabs selectedTabViewItem] view];
  testAssert (
      fabs (NSMaxY ([resultsScroll frame])
            - (NSHeight ([searchView bounds]) - 62))
              < 2
          && NSHeight ([resultsScroll frame]) > 100,
      @"Search results viewport fills the area directly below the controls");
  NSRect firstRow = [table convertRect: [table rectOfRow: 0] toView: searchView];
  testAssert (fabs (NSMaxY (firstRow) - NSMaxY ([resultsScroll frame])) < 5,
              @"The first search result appears at the top of the viewport");
  testAssert ([table gridStyleMask] == NSTableViewGridNone,
              @"Search results have no grid");
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: 0]
      byExtendingSelection: NO];
  YCodeEditorDocument *editorDocument =
      [[window editorController] currentDocument];
  testAssert (
      [[editorDocument filePath] isEqual: first]
          && NSEqualRanges ([editorDocument selectedRange],
                            NSMakeRange (5, 6)),
      @"Search selection opens the matching source range across CRLF lines");
  [editorDocument setContent: @"unsaved needle"];
  [window searchProject: nil];
  testAssert ([results count] == 2, @"Search uses unsaved editor contents");
  [field setStringValue: @""];
  [window searchProject: nil];
  testAssert ([results count] == 0,
              @"Clearing search removes previous matches");

  YCodeBuildSystem *build = [document buildSystem];
  [window buildSystemDidStartTests: build];
  [window buildSystem: build
      didReceiveOutput: @"Test Case '-[Example testOne]' sta"];
  [window buildSystem: build
      didReceiveOutput:
          @"rted.\nTest Case '-[Example testOne]' passed (0.1 seconds).\n"];
  [window buildSystem: build
      didReceiveError: @"Test Case '-[Example testTwo]' failed (0.2 seconds)."];
  [window buildSystemDidFinishTests: build success: NO];
  NSArray *tests = [window valueForKeyPath: @"_tests._testResults"];
  testAssert (
      [tests count] == 2 &&
          [[[tests objectAtIndex: 0] objectForKey: @"status"] isEqual: @"Passed"]
          &&
          [[[tests objectAtIndex: 1] objectForKey: @"status"] isEqual: @"Failed"],
      @"XCTest results merge start/finish and drain split output and unterminated stderr");

#ifdef GNUSTEP
  PBXNativeTarget *target = AUTORELEASE ([PBXNativeTarget new]);
  [target setName: @"Unit Tests"];
  [target setProductType: @"com.apple.product-type.bundle.unit-test"];
  [target setProductReference: AUTORELEASE ([[PBXFileReference alloc]
                                  initWithPath: @"Unit Tests.xctest"])];
  [project setTargets: [NSMutableArray arrayWithObject: target]];
  [build
      setEnvironmentVariable: [root stringByAppendingString: @":/usr/bin:/bin"]
                      forKey: @"PATH"];
  writeExecutable (
      [root stringByAppendingPathComponent: @"buildtool"],
      @"#!/bin/sh\nif [ \"$MODE\" = buildfail ]; then exit 1; fi\nexit 0\n");
  writeExecutable (
      [root stringByAppendingPathComponent: @"xctest"],
      @"#!/bin/sh\nprintf '%s\n' \"$@\"\necho \"XCTest:     Example.testRun PASSED\" >&2\n"
      @"if [ \"$MODE\" = testfail ]; then exit 1; fi\n");
  testAssert ([build test] && ![build test],
              @"Test runner rejects concurrent runs");
  waitForBuild (build, NO);
  testAssert (
      [build status] == YCodeBuildStatusSuccess && [tests count] == 1,
      @"Test operation builds then runs XCTest and replaces previous results");
  testAssert (
      [[build buildOutput]
          rangeOfString: [NSString stringWithFormat:
                                      @"build/%@/Products/Unit Tests.xctest",
                                      [target name]]]
              .location
          != NSNotFound,
      @"XCTest receives the bundle path including spaces");
  [build setEnvironmentVariable: @"testfail" forKey: @"MODE"];
  [build test];
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusFailed,
              @"Runner exit failure is preserved");
  [build setEnvironmentVariable: @"buildfail" forKey: @"MODE"];
  [build test];
  waitForBuild (build, NO);
  testAssert (
      [build status] == YCodeBuildStatusFailed && [tests count] == 1 &&
          [[[tests objectAtIndex: 0] objectForKey: @"name"] isEqual: @"Test run"],
      @"Build failure prevents test execution and displays a startup failure");

  PBXNativeTarget *host = AUTORELEASE ([PBXNativeTarget new]);
  [host setName: @"Host App"];
  [host setProductType: @"com.apple.product-type.application"];
  [host setProductReference: AUTORELEASE ([[PBXFileReference alloc]
                                initWithPath: @"Host App.app"])];
  PBXTargetDependency *dependency = AUTORELEASE ([PBXTargetDependency new]);
  [dependency setTarget: host];
  [target setDependencies: [NSMutableArray arrayWithObject: dependency]];
  XCBuildConfiguration *config = AUTORELEASE ([[XCBuildConfiguration alloc]
       initWithName: @"Debug"
      buildSettings: [NSMutableDictionary
                        dictionaryWithObject:
                            @"$(BUILT_PRODUCTS_DIR)/Host App.app/Host App"
                                      forKey: @"TEST_HOST"]]);
  [target setBuildConfigurationList:
              AUTORELEASE ([[XCConfigurationList alloc]
                  initWithConfigurations: [NSMutableArray
                                             arrayWithObject: config]])];
  [project setTargets: [NSMutableArray arrayWithObjects: host, target, nil]];
  NSString *hostDirectory =
      [root stringByAppendingPathComponent:
                [NSString stringWithFormat: @"build/%@/Products/Host App.app",
                                           [host name]]];
  [manager createDirectoryAtPath: hostDirectory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *hostExecutable =
      [hostDirectory stringByAppendingPathComponent: @"Host App"];
  writeExecutable (
      hostExecutable,
      @"#!/bin/sh\nprintf '%s\n' \"$@\"\necho \"XCTest:     Hosted.testRun PASSED\" >&2\n");
  [build setEnvironmentVariable: @"hosted" forKey: @"MODE"];
  [document updateChangeCount: NSChangeCleared];
  NSTabView *tabs = [window valueForKey: @"_navigatorTabView"];
  [tabs selectTabViewItemWithIdentifier: @"test"];
  NSEnumerator *controls =
      [[[[tabs selectedTabViewItem] view] subviews] objectEnumerator];
  NSView *control;
  while ((control = [controls nextObject]) != nil)
    if ([control isKindOfClass: [NSButton class]])
      [(NSButton *)control performClick: nil];
  waitForBuild (build, NO);
  testAssert (
      [build status] == YCodeBuildStatusSuccess && [tests count] == 1 &&
          [[[tests objectAtIndex: 0] objectForKey: @"name"]
              isEqual: @"Hosted.testRun"],
      @"Run Tests button executes hosted tests inside the application");
  testAssert (
      [[build buildOutput] rangeOfString: @"-GSAppKitUserBundles"].location
              != NSNotFound
          &&
          [[build buildOutput] rangeOfString: @"YCodeTestHost.bundle"].location
              != NSNotFound
          && [[build buildOutput] rangeOfString: @"-YCodeTestBundle"].location
                 != NSNotFound,
      @"Hosted execution passes the embedded helper and test bundle as distinct arguments");
  [manager removeItemAtPath: hostExecutable error: NULL];
  [build test];
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusFailed && [tests count] == 1 &&
                  [[[tests objectAtIndex: 0] objectForKey: @"display"]
                      rangeOfString: @"host application"]
                          .location
                      != NSNotFound,
              @"Missing test hosts produce visible startup errors");
#endif
  [window setProject: nil];
  testAssert ([tests count] == 0 && [results count] == 0,
              @"Project changes clear navigator results");
  [window close];
  [window release];
  [document release];
}
