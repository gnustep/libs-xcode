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

@interface YCodeWindowController (RunSettingsTesting)
- (BOOL) prepareRun;
@end

@interface YCodeRunSettingsTestController : YCodeWindowController
{
@public
  NSString *chosenExecutable;
  BOOL askedForExecutable;
}

@end
@implementation YCodeRunSettingsTestController
- (NSString *) chooseRunExecutable
{
  askedForExecutable = YES;
  return chosenExecutable;
}

@end

void
testMakeDirectory (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *directory = [temporaryDirectory
      stringByAppendingPathComponent: @"Make Folder With Spaces"];
  [manager createDirectoryAtPath: [directory
                                     stringByAppendingPathComponent: @"Sources"]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *makefile
      = @"all:\n\t@echo default-build\ncustom:\n\t@echo custom-build\nclean:\n\t@echo folder-clean\ntest:\n\t@echo folder-tests\n";
  NSString *makePath = [directory stringByAppendingPathComponent: @"makefile"];
  [makefile writeToFile: makePath
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  [@"int main(void) { return 0; }"
      writeToFile: [directory stringByAppendingPathComponent: @"Sources/main.c"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager createSymbolicLinkAtPath: [directory
                                        stringByAppendingPathComponent: @"loop"]
                withDestinationPath: directory
                              error: NULL];
  YCodeDocumentController *controller =
      [YCodeDocumentController sharedDocumentController];
  NSError *error = nil;
  NSURL *url = [NSURL fileURLWithPath: directory];
  testAssert ([[controller typeForContentsOfURL: url error: &error]
                  isEqual: @"YCodeMakeProjectType"],
              @"Detect a directory containing a lowercase makefile");
  YCodeProject *project = [controller openDocumentWithContentsOfURL: url
                                                            display: YES
                                                              error: &error];
  testAssert (project != nil && [project isDirectoryProject] && error == nil,
              @"Open a Makefile directory through the document controller");
  if (!project)
    return;
  testNavigatorContextMenu (project);
  YCodeWindowController *menuWindow = [[YCodeWindowController alloc] init];
  YCodeProject *otherProject = [[YCodeProject alloc] init];
  [menuWindow setProject: otherProject];
  testNavigatorContextMenu (otherProject);
  YCodeProject *nextProject = [[YCodeProject alloc] init];
  [menuWindow setProject: nextProject];
  testNavigatorContextMenu (nextProject);
  [menuWindow close];
  [menuWindow release];
  [otherProject release];
  [nextProject release];
  testAssert ([[project projectDirectoryPath] isEqual: directory],
              @"Make commands use the selected directory");
  PBXGroup *group = [[project project] mainGroup];
  testAssert (
      [[group children] count] == 3,
      @"Navigator includes files, subdirectories and non-recursive symlinks");
  testAssert ([[[[[project navigatorController] itemForObject: group] children]
                  objectAtIndex: 0] isGroup],
              @"Makefile navigator displays directories before files");
  testAssert (
      [project addGroupToProject: @"New Folder"] &&
          [manager fileExistsAtPath: [directory stringByAppendingPathComponent:
                                                   @"New Folder"]],
      @"Adding a directory-project group creates a real folder");
  [@"new" writeToFile: [directory stringByAppendingPathComponent: @"new.txt"]
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  [project refreshDirectoryFiles];
  testAssert ([[[[project project] mainGroup] children] count] == 5,
              @"Refresh discovers externally added files");
  NSString *settingsPath =
      [directory stringByAppendingPathComponent: @".ycode.plist"];
  testAssert (![manager fileExistsAtPath: settingsPath],
              @"Opening and browsing a directory does not create settings");
  testAssert ([project saveProjectToPath: directory],
              @"Save Project creates settings before a product exists");
  NSDictionary *savedDefaults =
      [NSDictionary dictionaryWithContentsOfFile: settingsPath];
  testAssert (
      [[savedDefaults objectForKey: @"CleanTarget"] isEqual: @"clean"] &&
          [[savedDefaults objectForKey: @"TestTarget"] isEqual: @"test"]
          && ![savedDefaults objectForKey: @"Executable"],
      @"Save Project supplies defaults without requiring an executable");
  [manager removeItemAtPath: settingsPath error: NULL];
  YCodeRunSettingsTestController *selectionWindow =
      [[YCodeRunSettingsTestController alloc] init];
  [selectionWindow setProject: project];
  testAssert (![selectionWindow prepareRun]
                  && selectionWindow->askedForExecutable
                  && ![manager fileExistsAtPath: settingsPath]
                  && ![[project settings] objectForKey: @"Executable"],
              @"Cancelling executable selection does not create settings");
  NSString *chosenTool =
      [directory stringByAppendingPathComponent: @"Chosen Tool"];
  writeExecutable (chosenTool, @"#!/bin/sh\nexit 0\n");
  selectionWindow->chosenExecutable = chosenTool;
  testAssert (
      [selectionWindow prepareRun] &&
          [[[NSDictionary dictionaryWithContentsOfFile: settingsPath]
              objectForKey: @"Executable"] isEqual: @"Chosen Tool"],
      @"Run saves a chosen executable using a relative path with spaces");
  selectionWindow->askedForExecutable = NO;
  testAssert ([selectionWindow prepareRun]
                  && !selectionWindow->askedForExecutable,
              @"Configured executables do not prompt again");
  [selectionWindow setProject: nil];
  [selectionWindow release];
  [manager removeItemAtPath: chosenTool error: NULL];
  [manager removeItemAtPath: settingsPath error: NULL];
  [[project settings] removeObjectForKey: @"Executable"];
  BOOL wasEdited = [project isDocumentEdited];
  AppController *app = AUTORELEASE ([[AppController alloc] init]);
  NSMenu *savedMenu = [[NSApp mainMenu] retain];
  [NSApp setMainMenu: nil];
  [app buildMainMenu];
  NSMenuItem *createItem
      = (NSMenuItem *)[[[[NSApp mainMenu] itemWithTitle: @"File"] submenu]
          itemWithTitle: @"Create .ycode.plist"];
  testAssert (createItem != nil
                  && sel_isEqual ([createItem action],
                                  @selector (createProjectSettings:))
                  && [createItem target] == app,
              @"File menu contains the create-settings action");
  [NSApp setMainMenu: savedMenu];
  [savedMenu release];
  testAssert ([project canCreateSettingsFile],
              @"Makefile folder permits creating missing settings");
  [[project settings] setObject: @"preserved" forKey: @"CustomSetting"];
  NSString *appBundle =
      [directory stringByAppendingPathComponent: @"Applications/Example.app"];
  [manager createDirectoryAtPath:
               [appBundle stringByAppendingPathComponent: @"Resources"]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [[NSDictionary dictionaryWithObject: @"ActualExecutable"
                               forKey: @"NSExecutable"]
      writeToFile: [appBundle stringByAppendingPathComponent:
                                 @"Resources/Info-gnustep.plist"]
       atomically: YES];
  writeExecutable (
      [appBundle stringByAppendingPathComponent: @"ActualExecutable"],
      @"#!/bin/sh\nexit 0\n");
  testAssert ([project createSettingsFile: &error],
              @"Create directory project settings");
  NSDictionary *createdSettings =
      [NSDictionary dictionaryWithContentsOfFile: settingsPath];
  testAssert (
      [[createdSettings objectForKey: @"Executable"]
          isEqual: @"Applications/Example.app/ActualExecutable"],
      @"Generated settings include the actual executable inside a nested application bundle");
  [[project settings] setObject: @"custom/path" forKey: @"Executable"];
  testAssert ([[project settingsExecutablePath] isEqual: @"custom/path"],
              @"Explicit executable settings are preserved");
  [[project settings] removeObjectForKey: @"Executable"];
  NSString *secondApp =
      [directory stringByAppendingPathComponent: @"Other.app"];
  [manager createDirectoryAtPath: secondApp
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  writeExecutable ([secondApp stringByAppendingPathComponent: @"Other"],
                   @"#!/bin/sh\nexit 0\n");
  testAssert ([project settingsExecutablePath] == nil,
              @"Multiple applications require an executable selection");
  [manager removeItemAtPath: secondApp error: NULL];
  [manager removeItemAtPath: appBundle error: NULL];
  NSString *toolDirectory = [directory stringByAppendingPathComponent: @"obj"];
  [manager createDirectoryAtPath: toolDirectory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  writeExecutable (
      [toolDirectory stringByAppendingPathComponent: @"ExampleTool"],
      @"#!/bin/sh\nexit 0\n");
  testAssert ([[project settingsExecutablePath] isEqual: @"obj/ExampleTool"],
              @"Discover a compiled directory-project tool");
  testAssert (
      [[createdSettings objectForKey: @"CleanTarget"] isEqual: @"clean"] &&
          [[createdSettings objectForKey: @"TestTarget"] isEqual: @"test"] &&
          [[createdSettings objectForKey: @"CustomSetting"]
              isEqual: @"preserved"],
      @"Created settings preserve current values and make target defaults");
  [manager removeItemAtPath: settingsPath error: NULL];
  YCodeWindowController *runWindow = [[YCodeWindowController alloc] init];
  [runWindow setProject: project];
  testAssert (
      [runWindow prepareRun] &&
          [[[NSDictionary dictionaryWithContentsOfFile: settingsPath]
              objectForKey: @"Executable"] isEqual: @"obj/ExampleTool"],
      @"Run preparation discovers and saves an executable without reopening");
  [[project settings] setObject: @"special-clean" forKey: @"CleanTarget"];
  [[project settings]
      setObject: [NSDictionary
                    dictionaryWithObject: [NSDictionary
                                             dictionaryWithObject: @"custom-cc"
                                                           forKey: @"CC"]
                                  forKey: @"arm64"]
         forKey: @"ArchitectureEnvironments"];
  testAssert (
      [project saveProjectToPath: directory] &&
          [[[NSDictionary dictionaryWithContentsOfFile: settingsPath]
              objectForKey: @"CleanTarget"] isEqual: @"special-clean"]
          && [[NSDictionary dictionaryWithContentsOfFile: settingsPath]
                 objectForKey: @"ArchitectureEnvironments"]
                 != nil,
      @"Repeated settings saves preserve custom targets and toolchains");
  [[project settings] setObject: @"clean" forKey: @"CleanTarget"];
  [[project settings] removeObjectForKey: @"ArchitectureEnvironments"];
  [runWindow setProject: nil];
  [runWindow release];
  NSData *originalSettings = [NSData dataWithContentsOfFile: settingsPath];
  testAssert (![project canCreateSettingsFile]
                  && ![project createSettingsFile: NULL] &&
                  [[NSData dataWithContentsOfFile: settingsPath]
                      isEqual: originalSettings],
              @"Creating settings never replaces an existing file");
  testAssert ([project isDocumentEdited] == wasEdited,
              @"Creating settings preserves document change state");
  YCodeProject *nativeProject = [[YCodeProject alloc] init];
  [nativeProject
      setProjectPath: [directory
                         stringByAppendingPathComponent: @"Native.xcodeproj"]];
  testAssert (
      ![nativeProject canCreateSettingsFile]
          && ![nativeProject createSettingsFile: NULL],
      @"Native projects do not offer directory project settings creation");
  [nativeProject release];
  NSString *pcDirectory =
      [temporaryDirectory stringByAppendingPathComponent: @"PC Settings"];
  [manager createDirectoryAtPath: pcDirectory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  YCodeProject *pcProject = [[YCodeProject alloc] init];
  NSString *pcSettingsPath =
      [pcDirectory stringByAppendingPathComponent: @".ycode.plist"];
  NSString *pcPath =
      [pcDirectory stringByAppendingPathComponent: @"Example.pcproj"];
  [manager createDirectoryAtPath: pcPath
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [pcProject setProjectPath: pcPath];
  PBXProject *pcModel = AUTORELEASE ([[PBXProject alloc] init]);
  PBXNativeTarget *pcTarget = AUTORELEASE ([[PBXNativeTarget alloc] init]);
  [pcTarget setName: @"Example"];
  [pcTarget setProductType: @"com.apple.product-type.application"];
  [pcTarget setProductReference: AUTORELEASE ([[PBXFileReference alloc]
                                    initWithPath: @"Example.app"])];
  [pcModel setTargets: [NSMutableArray arrayWithObject: pcTarget]];
  [pcProject setProject: pcModel];
  [[pcProject settings]
      setObject: [NSDictionary dictionaryWithObject: @"Example"
                                            forKey: @"PROJECTNAME"]
         forKey: @"ProjectCenterMetadata"];
  testAssert (
      [pcProject canCreateSettingsFile] &&
          [pcProject createSettingsFile: &error] &&
          [manager fileExistsAtPath: pcSettingsPath]
          && ![manager fileExistsAtPath: [pcPath stringByAppendingPathComponent:
                                                    @".ycode.plist"]],
      @"ProjectCenter settings are created beside the package");
  testAssert (
      [[[NSDictionary dictionaryWithContentsOfFile: pcSettingsPath]
          objectForKey: @"Executable"] isEqual: @"Example.app/Example"],
      @"An unbuilt ProjectCenter application supplies its expected executable path");
  testAssert (
      [[NSDictionary dictionaryWithContentsOfFile: pcSettingsPath]
          objectForKey: @"ProjectCenterMetadata"]
              == nil
          &&
          [[pcProject settings] objectForKey: @"ProjectCenterMetadata"] != nil,
      @"Settings omit internal import metadata while preserving it in the project");
  testAssert (![pcProject canCreateSettingsFile],
              @"Existing ProjectCenter settings disable creation");
  [manager removeItemAtPath: pcSettingsPath error: NULL];
  NSString *flatPath =
      [pcDirectory stringByAppendingPathComponent: @"Flat.pcproj"];
  [@"{}" writeToFile: flatPath
          atomically: YES
            encoding: NSUTF8StringEncoding
               error: NULL];
  [pcProject setProjectPath: flatPath];
  testAssert ([pcProject canCreateSettingsFile] &&
                  [pcProject createSettingsFile: &error] &&
                  [manager fileExistsAtPath: pcSettingsPath],
              @"Flat ProjectCenter projects also support settings creation");
  [pcProject release];
  YCodeBuildSystem *build = [project buildSystem];
  testAssert ([build build], @"Start a directory make build");
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusSuccess &&
                  [[build buildOutput] rangeOfString: @"default-build"].location
                      != NSNotFound,
              @"Directory default make target runs successfully");
  [build setTargetName: @"custom"];
  testAssert ([build build], @"Start a selected make target");
  waitForBuild (build, NO);
  testAssert ([[build buildOutput] rangeOfString: @"custom-build"].location
                  != NSNotFound,
              @"Make honors the target selector");
  testAssert ([build clean], @"Start make clean");
  waitForBuild (build, NO);
  testAssert ([[build buildOutput] rangeOfString: @"folder-clean"].location
                  != NSNotFound,
              @"Make clean runs in the folder");
  testAssert ([build test], @"Start make tests");
  waitForBuild (build, NO);
  testAssert ([[build buildOutput] rangeOfString: @"folder-tests"].location
                  != NSNotFound,
              @"Make test runs in the folder");
  writeExecutable ([directory stringByAppendingPathComponent: @"run tool"],
                   @"#!/bin/sh\necho folder-run\n");
  [[project settings] setObject: @"run tool" forKey: @"Executable"];
  [[project settings]
      setObject: [NSArray arrayWithObjects: @"all", @"custom", nil]
         forKey: @"MakeTargets"];
  [[project settings] setObject: @"custom" forKey: @"BuildTarget"];
  testAssert ([build run], @"Run a configured make executable");
  waitForBuild (build, NO);
  testAssert ([[build buildOutput] rangeOfString: @"folder-run"].location
                  != NSNotFound,
              @"Configured executable runs after building");
  testAssert ([project writeSafelyToURL: url
                                 ofType: @"YCodeMakeProjectType"
                       forSaveOperation: NSSaveOperation
                                  error: &error],
              @"Saving folder settings does not replace the source directory");
  testAssert (
      [[NSString stringWithContentsOfFile: makePath
                                 encoding: NSUTF8StringEncoding
                                    error: NULL] isEqual: makefile]
          && ![manager
              fileExistsAtPath:
                  [directory stringByAppendingPathExtension: @"xcodeproj"]],
      @"Makefiles remain unchanged and no Xcode project is generated");
  [project close];
  project = [controller openDocumentWithContentsOfURL: url
                                              display: NO
                                                error: &error];
  testAssert (
      [[[project settings] objectForKey: @"Executable"] isEqual: @"run tool"] &&
          [[[project project] targets] count] == 2,
      @"Reopening restores make targets and executable settings");
  [project close];
  NSString *gnuPath =
      [directory stringByAppendingPathComponent: @"GNUmakefile"];
  [@"all:\n\t@echo gnu-build\ncheck:\n\t@echo gnu-tests\n"
      writeToFile: gnuPath
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager removeItemAtPath: settingsPath error: NULL];
  project = [controller openDocumentWithContentsOfURL: url
                                              display: NO
                                                error: &error];
  testAssert (
      [project createSettingsFile: &error] &&
          [[[project settings] objectForKey: @"TestTarget"] isEqual: @"check"],
      @"GNUmakefile settings default to the check target");
  build = [project buildSystem];
  testAssert ([[build detectedBuildSystem] isEqual: @"gnumake"] && [build test],
              @"GNUmakefile selects the GNUstep check target");
  waitForBuild (build, NO);
  testAssert ([[build buildOutput] rangeOfString: @"gnu-tests"].location
                  != NSNotFound,
              @"GNUmakefile tests run with make check");
  [project close];
  testAssert (![YCodeProject
                  isMakeProjectDirectory:
                      [directory stringByAppendingPathComponent: @"Sources"]],
              @"Reject folders without a makefile");
}

void
testBuildAndRun (NSString *temporaryDirectory)
{
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Build With Spaces"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  YCodeProject *document = [[YCodeProject alloc] init];
  PBXProject *project = AUTORELEASE ([[PBXProject alloc] init]);
  PBXNativeTarget *target = AUTORELEASE ([[PBXNativeTarget alloc] init]);
  [target setName: @"RunTarget"];
  [target setProductType: @"com.apple.product-type.application"];
  [target setProductReference: AUTORELEASE ([[PBXFileReference alloc]
                                  initWithPath: @"Run Product.app"])];
  PBXNativeTarget *otherTarget = AUTORELEASE ([PBXNativeTarget new]);
  [otherTarget setName: @"OtherTarget"];
  [otherTarget setProductType: @"com.apple.product-type.tool"];
  [project
      setTargets: [NSMutableArray arrayWithObjects: target, otherTarget, nil]];
  [document setProject: project];
  [document setProjectPath: [root stringByAppendingPathComponent:
                                     @"Run Project.xcodeproj"]];
  PBXContainer *container
      = AUTORELEASE ([[PBXContainer alloc] initWithRootObject: project]);
  [container
      setFilename: [[document projectPath]
                      stringByAppendingPathComponent: @"project.pbxproj"]];
  [project setContainer: container];
  [document setContainer: container];
  NSString *directory = [[document projectPath]
      stringByAppendingPathComponent: @"xcshareddata/xcschemes"];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *xml
      = @"<Scheme><BuildAction><BuildActionEntries><BuildActionEntry>"
        @"<BuildableReference BlueprintName='RunTarget'/>"
        @"</BuildActionEntry></BuildActionEntries></BuildAction>"
        @"<LaunchAction buildConfiguration='Debug'><BuildableProductRunnable>"
        @"<BuildableReference BlueprintName='RunTarget'/>"
        @"</BuildableProductRunnable></LaunchAction></Scheme>";
  testAssert (
      [xml writeToFile: [directory
                           stringByAppendingPathComponent: @"My App.xcscheme"]
            atomically: YES
              encoding: NSUTF8StringEncoding
                 error: NULL],
      @"Write a shared scheme with a distinct launch target");
  YCodeBuildSystem *build = [document buildSystem];
  [build
      setEnvironmentVariable: [root stringByAppendingString: @":/usr/bin:/bin"]
                      forKey: @"PATH"];
#ifdef GNUSTEP
  NSString *tool = [root stringByAppendingPathComponent: @"buildtool"];
#else
  NSString *tool = [root stringByAppendingPathComponent: @"xcodebuild"];
#endif
  writeExecutable (
      tool,
      @"#!/bin/sh\nprintf '%s\\n' \"$@\"\necho build-error >&2\n"
      @"if [ \"$MODE\" = fail ]; then exit 3; fi\n"
      @"if [ \"$MODE\" = slow ]; then echo waiting; sleep 30; touch unwanted; fi\n"
      @"mkdir -p 'build/RunTarget/Products/Run Product.app'\n"
      @"cp runner 'build/RunTarget/Products/Run Product.app/Run Product'\n");
  writeExecutable (
      [root stringByAppendingPathComponent: @"runner"],
      @"#!/bin/sh\necho application-output >&2\necho 'application output'\n"
      @"if [ \"$MODE\" = interrupt ]; then kill -INT $$; fi\n"
      @"if [ \"$MODE\" = run-fail ]; then exit 2; fi\n"
      @"if [ \"$MODE\" = exit ]; then exit 0; fi\nexec sleep 30\n");
  // An executable in the source directory must never be mistaken for the product.
  writeExecutable ([root stringByAppendingPathComponent: @"unrelated"],
                   @"#!/bin/sh\ntouch unwanted\n");
  YCodeWindowController *window = [[YCodeWindowController alloc] init];
  [window setProject: document];
  [window showWindow: nil];
  NSToolbar *toolbar = [[window window] toolbar];
  NSToolbarItem *targetItem = nil;
  NSEnumerator *items = [[toolbar items] objectEnumerator];
  NSToolbarItem *candidate;
  while ((candidate = [items nextObject]) != nil)
    if ([[candidate itemIdentifier] isEqual: @"scheme"])
      targetItem = candidate;
  NSPopUpButton *selector = (NSPopUpButton *)[targetItem view];
  NSArray *toolbarIdentifiers =
      [[toolbar items] valueForKey: @"itemIdentifier"];
  NSUInteger targetPosition = [toolbarIdentifiers indexOfObject: @"scheme"];
  testAssert (
      targetPosition != NSNotFound && targetPosition > 0 &&
          [[toolbarIdentifiers objectAtIndex: targetPosition - 1]
              isEqual: NSToolbarSeparatorItemIdentifier],
      @"Target selector follows the toolbar separator after restoring the layout");
  testAssert (
      [selector isKindOfClass: [NSPopUpButton class]] &&
          [selector numberOfItems] == 5 &&
          [selector itemWithTitle: @"Scheme — My App"] != nil,
      @"Toolbar offers Automatic, targets and a separate scheme section");
  [selector selectItemAtIndex: 1];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert ([[build targetName] isEqual: @"RunTarget"],
              @"Target dropdown selects the build and run target");
  [window runProject: nil];
  testAssert ([build isBuilding], @"Play starts an asynchronous build");
  testAssert (![selector isEnabled],
              @"Target selection is disabled during a build");
  testAssert (![build run] && ![build build],
              @"Reject duplicate operations while busy");
  waitForBuild (build, YES);
  testAssert ([build isRunning],
              @"Successful build launches the named application product");
  testAssert (
      [[build buildOutput] rangeOfString: [document projectPath]].location
          != NSNotFound,
      @"Build arguments preserve project paths containing spaces");
  testAssert ([[build buildOutput] rangeOfString: @"RunTarget"].location
                  != NSNotFound,
              @"Build selects the runnable target");
  testAssert (
      [[build buildErrors] rangeOfString: @"build-error"].location != NSNotFound
          && [[build buildErrors] rangeOfString: @"application-output"].location
                 != NSNotFound,
      @"Drain stderr from both the build and application");
  NSTextView *console = [window valueForKey: @"_consoleTextView"];
  testAssert ([[console string] rangeOfString: @"application output"].location
                  != NSNotFound,
              @"Window console receives live process output");
  [window stopProject: nil];
  waitForBuild (build, NO);
  testAssert (![build isBusy] && [build status] == YCodeBuildStatusIdle,
              @"Stop finishes the application session like a normal exit");
  testAssert (
      [selector isEnabled],
      @"Completion enables target selection without another UI action");
  testAssert ([[console string] hasSuffix: @"Project exited.\n"],
              @"Stop reports normal run completion after draining output");
  [build setEnvironmentVariable: @"interrupt" forKey: @"MODE"];
  [window runProject: nil];
  waitForBuild (build, NO);
  testAssert (![build isBusy] && [build status] == YCodeBuildStatusIdle &&
                  [selector isEnabled] &&
                  [[console string] hasSuffix: @"Project exited.\n"],
              @"Control-C finishes a run and restores the controls");
  [build setEnvironmentVariable: @"run-fail" forKey: @"MODE"];
  [window runProject: nil];
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusFailed,
              @"Other nonzero application exits still report failure");
  [build setEnvironmentVariable: @"" forKey: @"MODE"];
  [selector selectItemAtIndex: 2];
  [selector sendAction: [selector action] to: [selector target]];
  [window buildProject: nil];
  waitForBuild (build, NO);
  testAssert (
      [[build buildOutput] rangeOfString: @"OtherTarget"].location != NSNotFound
          && [[build buildOutput] rangeOfString: @"application output"].location
                 == NSNotFound,
      @"Build-only uses the target chosen in the toolbar without launching a product");
  [selector selectItemWithTitle: @"Scheme — My App"];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert ([[build scheme] isEqual: @"My App"] && ![build targetName],
              @"Selecting a scheme clears the explicit target");
  [build setEnvironmentVariable: @"exit" forKey: @"MODE"];
  [window runProject: nil];
  waitForBuild (build, NO);
  NSString *output = [build buildOutput];
  testAssert (
      [output rangeOfString: @"-scheme\nMy App\n"].location != NSNotFound &&
          [output rangeOfString: @"-target"].location == NSNotFound &&
          [output rangeOfString: @"application output"].location != NSNotFound,
      @"Run passes the scheme as one argument and launches its product");
  testAssert ([[selector titleOfSelectedItem] isEqual: @"Scheme — My App"],
              @"The scheme remains selected after Run");
  [build setEnvironmentVariable: @"" forKey: @"MODE"];
  [selector selectItemAtIndex: 2];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert (![build scheme] && [[build targetName] isEqual: @"OtherTarget"],
              @"Switching back to a target clears the scheme");
  [selector selectItemAtIndex: 0];
  [selector sendAction: [selector action] to: [selector target]];
  testAssert ([build targetName] == nil && [build scheme] == nil,
              @"Automatic restores the default target selection");
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--check-target-toolbar"])
    {
      [window close];
      [window release];
      [document close];
      [document release];
      return;
    }
  [build setEnvironmentVariable: @"fail" forKey: @"MODE"];
  [window runProject: nil];
  waitForBuild (build, NO);
  testAssert (
      [build status] == YCodeBuildStatusFailed &&
          [[build buildOutput] rangeOfString: @"application output"].location
              == NSNotFound,
      @"Failed build never launches a stale product");
  [build setEnvironmentVariable: @"slow" forKey: @"MODE"];
  [window runProject: nil];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
  while ([deadline timeIntervalSinceNow] > 0 &&
         [[build buildOutput] rangeOfString: @"waiting"].location == NSNotFound)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  [window stopProject: nil];
  waitForBuild (build, NO);
  testAssert (![build isBusy] && [build status] == YCodeBuildStatusCancelled,
              @"Stop cancels an active build including its child process");
  testAssert (
      ![manager
          fileExistsAtPath: [root stringByAppendingPathComponent: @"unwanted"]],
      @"Cancellation prevents remaining build steps and unrelated scripts never run");
  [build setEnvironmentVariable: @"exit" forKey: @"MODE"];
  [window runProject: nil];
  waitForBuild (build, NO);
  testAssert (
      [build status] == YCodeBuildStatusIdle &&
          [[build buildOutput] rangeOfString: @"application output"].location
              != NSNotFound,
      @"Play works again after cancellation and drains output before finishing");
  [window buildProject: nil];
  waitForBuild (build, NO);
  testAssert (
      [build status] == YCodeBuildStatusSuccess &&
          [[build buildOutput] rangeOfString: @"application output"].location
              == NSNotFound,
      @"Build alone does not run the application");
  [build setEnvironmentVariable: @"/nonexistent" forKey: @"PATH"];
  [window runProject: nil];
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusFailed &&
                  [[build buildErrors] length] > 0,
              @"Missing build tools fail with console diagnostics");
  [build
      setEnvironmentVariable: [root stringByAppendingString: @":/usr/bin:/bin"]
                      forKey: @"PATH"];
  [document setProjectPath:
                [root stringByAppendingPathComponent: @"Run Project.pcproj"]];
  [@"# fixture"
      writeToFile: [root stringByAppendingPathComponent: @"CMakeLists.txt"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  writeExecutable (
      [root stringByAppendingPathComponent: @"cmake"],
      @"#!/bin/sh\nif [ \"$1\" = -S ]; then sleep 0.1; touch build/CMakeCache.txt; echo configured; "
      @"else test -f build/CMakeCache.txt || exit 4; echo compiled; fi\n");
  [window runProject: nil];
  waitForBuild (build, NO);
  testAssert ([build status] == YCodeBuildStatusIdle &&
                  [[build buildOutput] rangeOfString: @"configured"].location
                      != NSNotFound
                  && [[build buildOutput] rangeOfString: @"compiled"].location
                         != NSNotFound,
              @"CMake configuration finishes before building and running");
  // Exercise the actual asynchronous build/MI transport without requiring GDB on CI.
  id savedDebuggerPath = [[[NSUserDefaults standardUserDefaults]
      objectForKey: @"DebuggerPath"] retain];
  NSString *fakeGDB = [root stringByAppendingPathComponent: @"fake gdb"];
  writeExecutable (
      fakeGDB,
      @"#!/bin/sh\ntrap '' INT\nprintf '%s\\n' \"$@\" > debugger-arguments\n"
      @"printf '(gdb) \\n'\nwhile IFS= read -r command; do\n"
      @"printf '%s\\n' \"$command\" >> debugger-commands\n"
      @"token=${command%%-*}\noperation=-${command#*-}\n"
      @"case \"$operation\" in\n-exec-run) printf '%s^running\\n' \"$token\"; printf '*running,thread-id=\"all\"\\n*stopped,reason=\"exited-normally\"\\n';;\n"
      @"-gdb-exit) exit 0;;\n*) printf '%s^done\\n' \"$token\";;\nesac\ndone\n");
  [[NSUserDefaults standardUserDefaults] setObject: fakeGDB
                                            forKey: @"DebuggerPath"];
  NSString *breakpointStorage =
      [@"YCodeDebuggerUITest:" stringByAppendingString: root];
  [[build debugger] setBreakpointStorageKey: breakpointStorage];
  NSUInteger session;
  for (session = 0; session < 2; session++)
    {
      [window debugProject: nil];
      waitForDebugger (build);
      testAssert ([build isDebugging] && [[build debugger] isReady],
                  @"Build and start a fresh debugger session");
      NSTabView *bottomTabs = [window valueForKey: @"_bottomTabView"];
      testAssert (
          [[[bottomTabs selectedTabViewItem] identifier] isEqual: @"debugger"],
          @"Starting GDB selects its dedicated tab");
      NSTextView *debugOutput =
          [window valueForKeyPath: @"_debuggerPane._debuggerTextView"];
      testAssert (
          [[debugOutput string] rangeOfString: @"Debugger ready"].location
                  != NSNotFound
              && [[console string] rangeOfString: @"Debugger ready"].location
                     == NSNotFound,
          @"Debugger output goes to its own transcript instead of the program console");
      NSString *source = [root stringByAppendingPathComponent: @"gutter.c"];
      [@"// first\nint main(void) {\n  return 0;\n}\n"
          writeToFile: source
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
      [[window editorController] openFile: source];
      YCodeEditorDocument *editorDocument =
          [[window editorController] currentDocument];
      YCEditorRulerView *ruler
          = (YCEditorRulerView *)[[editorDocument scrollView]
              verticalRulerView];
      testAssert (
          [ruler debugGutterVisible] && [ruler ruleThickness] == 72,
          @"Active debugger adds a clickable gutter to a newly opened source file");
      NSTextView *sourceView = [editorDocument textView];
      NSLayoutManager *layout = [sourceView layoutManager];
      NSUInteger glyph = [layout glyphRangeForCharacterRange: NSMakeRange (9, 1)
                                        actualCharacterRange: NULL]
                             .location;
      NSRect fragment = [layout lineFragmentRectForGlyphAtIndex: glyph
                                                 effectiveRange: NULL];
      NSPoint point = [ruler
          convertPoint: NSMakePoint (0, [sourceView textContainerOrigin].y
                                           + NSMidY (fragment))
              fromView: sourceView];
      point.x = 10;
      testAssert ([ruler sourceLineAtPoint: point] == 2,
                  @"Gutter hit testing uses source line layout");
      NSPoint clickPoint = [ruler convertPoint: point toView: nil];
      NSEvent *click =
          [NSEvent mouseEventWithType: NSLeftMouseDown
                             location: clickPoint
                        modifierFlags: 0
                            timestamp: 0
                         windowNumber: [[window window] windowNumber]
                              context: nil
                          eventNumber: 0
                           clickCount: 1
                             pressure: 1];
      [ruler mouseDown: click];
      testAssert ([[build debugger] breakpointStateAtFile: source line: 2]
                      != YCodeBreakpointNone,
                  @"Clicking the gutter creates a breakpoint in that file");
      NSString *response = [NSString
          stringWithFormat:
              @"^done,bkpt={number=\"9\",fullname=%@,line=\"2\",enabled=\"y\"}\n"
              @"*stopped,reason=\"breakpoint-hit\",frame={fullname=%@,line=\"2\"}\n",
              [NSClassFromString (@"YCodeGDBDebugger") quote: source],
              [NSClassFromString (@"YCodeGDBDebugger") quote: source]];
      [[build debugger]
          receiveData: [response dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert ([[build debugger] executionLine] == 2 &&
                      [[[build debugger] executionFile] isEqual: source],
                  @"Stopped source and breakpoint share the gutter line");
      click = [NSEvent mouseEventWithType: NSLeftMouseDown
                                 location: clickPoint
                            modifierFlags: NSShiftKeyMask
                                timestamp: 0
                             windowNumber: [[window window] windowNumber]
                                  context: nil
                              eventNumber: 0
                               clickCount: 1
                                 pressure: 1];
      [ruler mouseDown: click];
      testAssert ([[build debugger] breakpointStateAtFile: source line: 2]
                      == YCodeBreakpointInactive,
                  @"Shift-click disables the breakpoint without deleting it");
      [[build debugger] toggleBreakpointAtFile: source line: 2];
      testAssert (![build debug] && ![build run],
                  @"Debug session excludes competing builds and runs");
      [[build debugger] performAction: YCodeDebuggerRun];
      NSDate *exitDeadline = [NSDate dateWithTimeIntervalSinceNow: 4];
      while ([exitDeadline timeIntervalSinceNow] > 0 && [build isDebugging] &&
             [[build buildOutput] rangeOfString: @"exited-normally"].location
                 == NSNotFound)
        [[NSRunLoop currentRunLoop]
            runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
      [[build debugger] performAction: YCodeDebuggerStop];
      waitForBuild (build, NO);
      testAssert (![build isBusy] && ![build isDebugging]
                      && ![[build debugger] isReady],
                  @"Debugger exit drains pipes and permits another session");
      testAssert (
          [[build buildOutput] rangeOfString: @"exited-normally"].location
              != NSNotFound,
          @"MI transport reports inferior exit");
    }
  NSString *arguments =
      [NSString stringWithContentsOfFile:
                    [root stringByAppendingPathComponent: @"debugger-arguments"]
                                encoding: NSUTF8StringEncoding
                                   error: NULL];
  testAssert (
      [arguments rangeOfString: @"--interpreter=mi2\n"].location != NSNotFound
          &&
          [arguments rangeOfString: @"Run Product.app/Run Product\n"].location
              != NSNotFound,
      @"Launch GDB in MI mode with the resolved bundle executable as one argument");
  [window debugProject: nil];
  waitForDebugger (build);
  [window stopProject: nil];
  waitForBuild (build, NO);
  testAssert (![build isBusy] && [build status] == YCodeBuildStatusIdle &&
                  [selector isEnabled] &&
                  [[console string] hasSuffix: @"Project exited.\n"],
              @"Stop closes a debugger session");
  [window debugProject: nil];
  waitForDebugger (build);
  [[build debugger]
      receiveData:
          [@"*stopped,reason=\"signal-received\",signal-name=\"SIGINT\"\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  waitForBuild (build, NO);
  testAssert (
      ![build isBusy] && ![build isDebugging] &&
          [build status] == YCodeBuildStatusIdle && [selector isEnabled],
      @"Manual debugger interrupt finishes the session and restores controls");
  [[NSUserDefaults standardUserDefaults] setObject: @"/missing/ycode-gdb"
                                            forKey: @"DebuggerPath"];
  [window debugProject: nil];
  waitForBuild (build, NO);
  testAssert (
      ![build isDebugging] && [build status] == YCodeBuildStatusFailed,
      @"Missing debugger reports failure and releases session resources");
  if (savedDebuggerPath)
    [[NSUserDefaults standardUserDefaults] setObject: savedDebuggerPath
                                              forKey: @"DebuggerPath"];
  else
    [[NSUserDefaults standardUserDefaults] removeObjectForKey: @"DebuggerPath"];
  [savedDebuggerPath release];
  [[NSUserDefaults standardUserDefaults] removeObjectForKey: breakpointStorage];
  [build setTargetName: @"MissingTarget"];
  testAssert (
      ![build run] && ![build isBusy],
      @"Missing runnable targets fail without launching another product");
  [build setTargetName: nil];
  [document setProjectPath: nil];
  testAssert (![build build] && ![build isBusy],
              @"Missing project paths do not leave the build busy");
  [window setProject: nil];
  [window close];
  [window release];
  [document close];
  [document release];
}
