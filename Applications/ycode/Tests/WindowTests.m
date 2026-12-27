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
testPanelVisibilityPersistence (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id navigator = [[defaults objectForKey: @"YCodeNavigatorHidden"] retain];
  id inspector = [[defaults objectForKey: @"YCodeInspectorHidden"] retain];
  [defaults removeObjectForKey: @"YCodeNavigatorHidden"];
  [defaults removeObjectForKey: @"YCodeInspectorHidden"];
  YCodeWindowController *window = [YCodeWindowController new];
  testAssert ([window isNavigatorVisible] && [window isInspectorVisible],
              @"Navigator and inspector are visible by default");
  NSUInteger combination;
  for (combination = 0; combination < 4; combination++)
    {
      BOOL showNavigator = (combination & 1) != 0;
      BOOL showInspector = (combination & 2) != 0;
      [window setNavigatorVisible: showNavigator];
      [window setInspectorVisible: showInspector];
      NSTask *reader = [NSTask new];
      [reader setLaunchPath: [[[NSProcessInfo processInfo] arguments]
                                objectAtIndex: 0]];
      [reader setArguments: [NSArray
                               arrayWithObjects: @"--check-panel-state",
                                                showNavigator ? @"YES" : @"NO",
                                                showInspector ? @"YES" : @"NO",
                                                nil]];
      [reader launch];
      [reader waitUntilExit];
      testAssert (
          [reader terminationStatus] == 0,
          @"Fresh application windows restore each combination of navigator and inspector visibility");
      [reader release];
    }
  [window close];
  [window release];
  if (navigator)
    [defaults setObject: navigator forKey: @"YCodeNavigatorHidden"];
  else
    [defaults removeObjectForKey: @"YCodeNavigatorHidden"];
  if (inspector)
    [defaults setObject: inspector forKey: @"YCodeInspectorHidden"];
  else
    [defaults removeObjectForKey: @"YCodeInspectorHidden"];
  [navigator release];
  [inspector release];
  [defaults synchronize];
}

void
testWindowFramePersistence (void)
{
  YCodeWindowController *first = [[YCodeWindowController alloc] init];
  NSRect firstFrame = [[first window] frame];
  NSRect frame = NSMakeRect (80, 70, 760, 480);
  [[first window] setFrame: frame display: NO];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: NSWindowDidMoveNotification
                    object: [first window]];
  YCodeWindowController *second = [[YCodeWindowController alloc] init];
  NSRect secondFrame = [[second window] frame];
  testAssert (NSEqualSizes (secondFrame.size, frame.size),
              @"New project windows restore the last main-window size");
  testAssert (NSMinX (secondFrame) > NSMinX (firstFrame)
                  && NSMaxY (secondFrame) < NSMaxY (firstFrame),
              @"Successive project windows cascade down and to the right");
  testAssert (![second shouldCascadeWindows],
              @"Automatic cascading does not override explicit placement");
  frame.origin = NSMakePoint (120, 100);
  frame.size = NSMakeSize (800, 500);
  [[second window] setFrame: frame display: NO];
  [second close];
  [second release];
  YCodeWindowController *reopened = [[YCodeWindowController alloc] init];
  testAssert (
      NSEqualSizes ([[reopened window] frame].size, frame.size),
      @"Closing a second project saves its size while another window remains open");
  testAssert (NSMinX ([[reopened window] frame]) > NSMinX (secondFrame)
                  && NSMaxY ([[reopened window] frame]) < NSMaxY (secondFrame),
              @"A third project continues the window cascade");
  [reopened close];
  [reopened release];
  [first close];
  [first release];
}

void
testApplicationIcons (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *appPath = [temporaryDirectory
      stringByAppendingPathComponent: @"build/Icon Test.app"];
  NSString *resources = [appPath stringByAppendingPathComponent: @"Resources"];
  [manager createDirectoryAtPath: resources
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [[NSDictionary dictionaryWithObject: @"AppIcon.png" forKey: @"NSIcon"]
      writeToFile: [resources
                      stringByAppendingPathComponent: @"Info-gnustep.plist"]
       atomically: YES];
  NSBitmapImageRep *bitmap =
      [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                              pixelsWide: 32
                                              pixelsHigh: 32
                                           bitsPerSample: 8
                                         samplesPerPixel: 4
                                                hasAlpha: YES
                                                isPlanar: NO
                                          colorSpaceName: NSDeviceRGBColorSpace
                                             bytesPerRow: 0
                                            bitsPerPixel: 0];
  NSInteger x, y;
  for (y = 0; y < 32; y++)
    for (x = 0; x < 32; x++)
      [bitmap setColor: [NSColor redColor] atX: x y: y];
  [[bitmap representationUsingType: NSPNGFileType
                        properties: [NSDictionary dictionary]]
      writeToFile: [resources stringByAppendingPathComponent: @"AppIcon.png"]
       atomically: YES];
  [bitmap release];

  YCodeProject *project = [[YCodeProject alloc] init];
  [project
      setProjectPath: [temporaryDirectory
                         stringByAppendingPathComponent: @"Icons.xcodeproj"]];
  YCodeProjectNavigatorController *navigator =
      [[YCodeProjectNavigatorController alloc] init];
  [navigator setProject: project];
  PBXFileReference *file = [[PBXFileReference alloc] init];
  [file setPath: appPath];
  YCodeProjectNavigatorItem *item = [[YCodeProjectNavigatorItem alloc]
      initWithRepresentedObject: file
                           type: YCodeNavigatorItemTypeFile];
  [navigator updateThumbnailForItem: item];
  NSBitmapImageRep *pixels =
      [NSBitmapImageRep imageRepWithData: [[item icon] TIFFRepresentation]];
  NSColor *color =
      [[pixels colorAtX: 8 y: 8] colorUsingColorSpaceName: NSDeviceRGBColorSpace];
  testAssert (color != nil && [color redComponent] > 0.9 &&
                  [color greenComponent] < 0.1,
              @"Navigator uses the application bundle's own icon");
  testAssert (NSEqualSizes ([[item icon] size], NSMakeSize (16, 16)),
              @"Application icon fits the navigator row");
  [file setPath: @"Icon Test.app"];
  [file setSourceTree: @"BUILT_PRODUCTS_DIR"];
  testAssert (
      [[navigator resolvedFilePathForNavigatorItem: item] isEqual: appPath],
      @"Products references resolve an existing compiled application");
  [file setPath: @"Missing.app"];
  testAssert ([navigator resolvedFilePathForNavigatorItem: item] == nil,
              @"An unbuilt application has no resolved product path");
  [item release];
  [file release];
  [navigator release];
  [project release];
}

void
testWorkspaceFileOpening (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  YCodeDocumentController *controller =
      [YCodeDocumentController sharedDocumentController];
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Workspace Files"];
  NSString *sources = [root stringByAppendingPathComponent: @"Sources"];
  [manager createDirectoryAtPath: sources
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *source = [sources stringByAppendingPathComponent: @"Example.m"];
  [@"int example;\n" writeToFile: source
                      atomically: YES
                        encoding: NSUTF8StringEncoding
                           error: NULL];
  NSError *error = nil;
  testAssert ([controller openWorkspaceFile: source error: &error],
              @"Workspace opens a source without a project or Makefile");
  YCodeProject *project =
      [controller documentForURL: [NSURL fileURLWithPath: sources]];
  testAssert (
      [project isDirectoryProject] &&
          [[[[project editorController] currentDocument] filePath]
              isEqual: source],
      @"Plain-folder fallback opens the requested source in the editor");
  NSUInteger count = [[controller documents] count];
  testAssert ([controller openWorkspaceFile: source error: &error] &&
                  [[controller documents] count] == count,
              @"Repeated workspace opens reuse the existing project window");
  NSString *otherDirectory = [sources stringByAppendingString: @"-Other"];
  [manager createDirectoryAtPath: otherDirectory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *otherSource =
      [otherDirectory stringByAppendingPathComponent: @"Example.m"];
  [@"int other;\n" writeToFile: otherSource
                    atomically: YES
                      encoding: NSUTF8StringEncoding
                         error: NULL];
  testAssert (
      [controller openWorkspaceFile: otherSource error: &error] &&
          [[controller documents] count] == count + 1,
      @"A file outside all open projects opens its own directory document");
  YCodeProject *otherProject =
      [controller documentForURL: [NSURL fileURLWithPath: otherDirectory]];
  testAssert (
      otherProject != nil &&
          [[[[otherProject editorController] currentDocument] filePath]
              isEqual: otherSource]
          && [[[[project editorController] currentDocument] filePath]
              isEqual: source]
          &&
          [[project editorController] documentForFilePath: otherSource] == nil,
      @"Opening another project's file leaves the original project's tabs unchanged");
  NSString *prefix = [sources stringByAppendingPathComponent: @"Prefix.pch"];
  NSString *contents = @"#import <Foundation/Foundation.h>\n";
  testAssert ([contents writeToFile: prefix
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: &error]
                  && [controller openWorkspaceFile: prefix error: &error] &&
                  [[[[project editorController] currentDocument] content]
                      isEqual: contents],
              @"Workspace opens a prefix header in the source editor");
  NSString *manual = [sources stringByAppendingPathComponent: @"Manual.gsdoc"];
  contents = @"<gsdoc><head><title>Manual</title></head><body/></gsdoc>\n";
  testAssert ([contents writeToFile: manual
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: &error]
                  && [controller openWorkspaceFile: manual error: &error] &&
                  [[[[project editorController] currentDocument] content]
                      isEqual: contents],
              @"Workspace opens GNUstep documentation in the source editor");
  NSString *strings =
      [sources stringByAppendingPathComponent: @"Localizable.strings"];
  contents = @"\"Greeting\" = \"Bonjour !\";\n";
  testAssert ([contents writeToFile: strings
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: &error]
                  && [controller openWorkspaceFile: strings error: &error] &&
                  [[[[project editorController] currentDocument] content]
                      isEqual: contents],
              @"Workspace opens localized strings in the source editor");
  NSString *nested = [sources stringByAppendingPathComponent: @"Nested"];
  [manager createDirectoryAtPath: nested
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *nestedSource =
      [nested stringByAppendingPathComponent: @"Example.m"];
  [@"int nested;\n" writeToFile: nestedSource
                     atomically: YES
                       encoding: NSUTF8StringEncoding
                          error: NULL];
  testAssert (
      [controller openWorkspaceFile: nestedSource error: &error] &&
          [[controller documents] count] == count + 1 &&
          [[[[project editorController] currentDocument] filePath]
              isEqual: nestedSource]
          && [[[[otherProject editorController] currentDocument] filePath]
              isEqual: otherSource],
      @"Nested source reuses its open parent directory rather than the active unrelated project");
  testAssert ([[[[project editorController] currentDocument] content]
                  isEqual: @"int nested;\n"],
              @"Same-named files are opened from the correct directory");
  YCodeProject *nestedProject =
      [controller openDocumentWithContentsOfURL: [NSURL fileURLWithPath: nested]
                                        display: YES
                                          error: &error];
  testAssert ([controller openWorkspaceFile: nestedSource error: &error] &&
                  [[[[nestedProject editorController] currentDocument]
                      filePath] isEqual: nestedSource],
              @"The most specific open directory receives the file");
  [nestedProject close];
  NSString *alias = [root stringByAppendingPathComponent: @"SourceAlias"];
  [manager createSymbolicLinkAtPath: alias
                withDestinationPath: sources
                              error: NULL];
  testAssert (
      [controller
          openWorkspaceFile: [alias stringByAppendingPathComponent: @"Example.m"]
                      error: &error]
          && [[controller documents] count] == count + 1 &&
          [[[[project editorController] currentDocument] filePath]
              isEqual: source],
      @"Symlink paths reuse the matching open directory and canonical source path");
  [otherProject close];
  [project close];
  NSString *package =
      [root stringByAppendingPathComponent: @"Example.xcodeproj"];
  [manager copyItemAtPath: @"../Ycode.xcodeproj" toPath: package error: NULL];
  testAssert ([controller openWorkspaceFile: source error: &error],
              @"Workspace finds a project above a source subdirectory");
  project = [controller documentForURL: [NSURL fileURLWithPath: package]];
  testAssert (
      project != nil && ![project isDirectoryProject] &&
          [[[[project editorController] currentDocument] filePath]
              isEqual: source],
      @"Existing Xcode project opens with the requested source selected");
  [project close];
  [manager removeItemAtPath: package error: NULL];
  package = [root stringByAppendingPathComponent: @"Example.pcproj"];
  [[NSDictionary dictionaryWithObjectsAndKeys: @"Example", @"PROJECT_NAME",
                                              @"Application", @"PROJECT_TYPE",
                                              nil] writeToFile: package
                                                    atomically: YES];
  testAssert ([controller openWorkspaceFile: source error: &error],
              @"Workspace finds a ProjectCenter project");
  project = [controller documentForURL: [NSURL fileURLWithPath: package]];
  testAssert (project != nil &&
                  [[[[project editorController] currentDocument] filePath]
                      isEqual: source],
              @"ProjectCenter workspace open selects the requested source");
  [project close];
  [manager removeItemAtPath: package error: NULL];
  [@"all:\n\t@true\n"
      writeToFile: [root stringByAppendingPathComponent: @"GNUmakefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert ([controller openWorkspaceFile: source error: &error],
              @"Workspace finds a parent Makefile folder");
  project = [controller documentForURL: [NSURL fileURLWithPath: root]];
  testAssert ([project isDirectoryProject] &&
                  [[project projectDirectoryPath] isEqual: root],
              @"Makefile folder becomes the directory project root");
  [project close];
  testAssert (
      ![controller
          openWorkspaceFile: [root stringByAppendingPathComponent: @"Missing.m"]
                      error: &error],
      @"Missing workspace files are rejected");
}
