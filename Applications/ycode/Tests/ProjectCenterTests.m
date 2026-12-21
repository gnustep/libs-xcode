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
#include <objc/runtime.h>

void
testProjectCenterManagement (NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [directory stringByAppendingPathComponent: @"Suite"];
  YCodeProject *suite = [YCodeProject createNewProjectAtPath: root
                                                        name: @"Suite"
                                                        type: @"ProjectCenter"
                                                 productType: @"Aggregate"];
  NSString *package = [suite projectPath];
  NSString *file = [package stringByAppendingPathComponent: @"PC.project"];
  NSString *makePath = [root stringByAppendingPathComponent: @"GNUmakefile"];
  NSString *make = [NSString stringWithContentsOfFile: makePath
                                             encoding: NSUTF8StringEncoding
                                                error: NULL];
  NSString *custom = @"\ncustom::\n\t@echo preserved\n";
  [[make stringByAppendingString: custom] writeToFile: makePath
                                          atomically: YES
                                            encoding: NSUTF8StringEncoding
                                               error: NULL];
  NSString *child = [root stringByAppendingPathComponent: @"Child.subproj"];
  [manager createDirectoryAtPath: child
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"all::\n\t@echo built > marker\n"
      writeToFile: [child stringByAppendingPathComponent: @"GNUmakefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  NSString *childFile = [child stringByAppendingPathComponent: @"PC.project"];
  NSDictionary *childMetadata = [NSDictionary
      dictionaryWithObjectsAndKeys: @"Child", @"PROJECT_NAME", @"PCToolProject",
                                   @"PROJECT_TYPE",
                                   [NSArray
                                       arrayWithObjects: @"all", @"clean", nil],
                                   @"BUILDER_TARGETS", nil];
  [childMetadata writeToFile: childFile atomically: YES];
  NSDocumentController *controller =
      [YCodeDocumentController sharedDocumentController];
  YCodeProject *openedChild =
      [controller openDocumentWithContentsOfURL: [NSURL fileURLWithPath: child]
                                        display: NO
                                          error: NULL];
  testAssert (
      [openedChild isProjectCenterProject] &&
          [[openedChild projectDirectoryPath] isEqual: child] &&
          [[openedChild buildTargetNames]
              isEqual: [childMetadata objectForKey: @"BUILDER_TARGETS"]],
      @"Opening a subproject resolves PC.project and native make goals");
  [openedChild close];
  [suite addFilesToProject: [NSArray arrayWithObjects: child, childFile, nil]];
  testAssert ([suite saveProjectToPath: package] &&
                  [[suite projectPath] isEqual: package]
                  && ![suite isDocumentEdited],
              @"Save an aggregate without converting it");
  NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile: file];
  testAssert (
      [[saved objectForKey: @"SUBPROJECTS"]
          isEqual: [NSArray arrayWithObject: @"Child"]],
      @"ProjectCenter stores unique subproject names without the suffix");
  make = [NSString stringWithContentsOfFile: makePath
                                   encoding: NSUTF8StringEncoding
                                      error: NULL];
  testAssert (
      [make hasSuffix: custom] &&
          [make rangeOfString: @"SUBPROJECTS = Child.subproj\n"].location
              != NSNotFound,
      @"GNUmakefile contains the child directory and preserves custom rules");
  NSDictionary *settings = [NSDictionary
      dictionaryWithObjectsAndKeys: [NSArray arrayWithObjects: @"all", @"custom",
                                                             @"all", nil],
                                   @"MakeTargets", @"custom", @"BuildTarget",
                                   @"runner", @"Executable", nil];
  [settings writeToFile: [root stringByAppendingPathComponent: @".ycode.plist"]
             atomically: YES];
  writeExecutable ([root stringByAppendingPathComponent: @"runner"],
                   @"#!/bin/sh\necho suite-run\n");
  YCodeProject *reopened = AUTORELEASE ([YCodeProject new]);
  testAssert (
      [reopened readFromURL: [suite fileURL] ofType: [suite fileType] error: NULL]
          && [[[reopened projectFileEntries] valueForKey: @"path"]
              containsObject: child]
          && [[[reopened buildSystem] detectedBuildSystem] isEqual: @"gnumake"],
      @"Reopen subproject references as real directories with a make build");
#ifdef GNUSTEP
  testAssert ([[reopened buildTargetNames]
                  isEqual: [NSArray arrayWithObjects: @"all", @"custom", nil]],
              @"ProjectCenter offers distinct configured make goals");
  testAssert ([reopened runProject],
              @"Run the configured ProjectCenter executable");
  waitForBuild ([reopened buildSystem], NO);
  NSString *output = [[reopened buildSystem] buildOutput];
  testAssert ([output rangeOfString: @"preserved"].location != NSNotFound &&
                  [output rangeOfString: @"suite-run"].location != NSNotFound,
              @"Automatic uses BuildTarget and launches Executable");
  [[reopened buildSystem] setTargetName: @"all"];
  testAssert ([reopened buildProject], @"Start a GNUstep aggregate build");
  waitForBuild ([reopened buildSystem], NO);
  testAssert (
      [manager
          fileExistsAtPath: [child stringByAppendingPathComponent: @"marker"]],
      @"GNUstep make builds the child");
#endif
  [reopened removeFilesFromProject: [NSArray arrayWithObject: child]];
  testAssert ([reopened saveProjectToPath: package] &&
                  [manager fileExistsAtPath: child]
                  && ![[[NSDictionary dictionaryWithContentsOfFile: file]
                      objectForKey: @"SUBPROJECTS"] count],
              @"Remove a child without deleting its directory");
  [suite addFilesToProject: [NSArray arrayWithObject: @"Another.subproj"]];
  testAssert (![suite saveProjectToPath: package] && [suite isDocumentEdited],
              @"A stale window cannot overwrite newer membership");
  [suite updateChangeCount: NSChangeCleared];

  root = [directory stringByAppendingPathComponent: @"Assets"];
  YCodeProject *assets = [YCodeProject createNewProjectAtPath: root
                                                         name: @"Assets"
                                                         type: @"ProjectCenter"
                                                  productType: @"ResourceSet"];
  NSString *resource =
      [root stringByAppendingPathComponent: @"Resources/Notes.txt"];
  [@"contents" writeToFile: resource
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  [assets
      addFilesToProject: [NSArray arrayWithObjects: resource,
                                                  @"English.lproj/Main.gorm",
                                                  nil]];
  testAssert ([assets saveProjectToPath: [assets projectPath]] &&
                  [assets saveProjectToPath: [assets projectPath]],
              @"Repeated resource set saves succeed");
  saved = [NSDictionary
      dictionaryWithContentsOfFile:
          [[assets projectPath] stringByAppendingPathComponent: @"PC.project"]];
  testAssert ([[saved objectForKey: @"INTERFACES"]
                  isEqual: [NSArray arrayWithObject: @"Main.gorm"]]
                  && [[saved objectForKey: @"LOCALIZED_RESOURCES"]
                      isEqual: [saved objectForKey: @"INTERFACES"]]
                  && [[saved objectForKey: @"OTHER_RESOURCES"]
                      isEqual: [NSArray arrayWithObject: @"Notes.txt"]],
              @"Resource sets retain ProjectCenter resource paths");
  makePath = [root stringByAppendingPathComponent: @"GNUmakefile"];
  make = [NSString stringWithContentsOfFile: makePath
                                   encoding: NSUTF8StringEncoding
                                      error: NULL];
  testAssert (
      [make
          rangeOfString:
              @"Assets_RESOURCE_FILES = English.lproj/Main.gorm Resources/Notes.txt"]
              .location
          != NSNotFound,
      @"Resource set make rules use the resource directory");

  root = [directory stringByAppendingPathComponent: @"NewTool"];
  YCodeProject *tool = [YCodeProject createNewProjectAtPath: root
                                                       name: @"NewTool"
                                                       type: @"ProjectCenter"
                                                productType: @"Tool"];
  NSString *source = [root stringByAppendingPathComponent: @"Extra.c"];
  [@"int extra(void) { return 7; }\n" writeToFile: source
                                       atomically: YES
                                         encoding: NSUTF8StringEncoding
                                            error: NULL];
  [tool addFilesToProject: [NSArray arrayWithObject: source]];
  testAssert ([tool saveProjectToPath: [tool projectPath]],
              @"Save new C source membership");
  makePath = [root stringByAppendingPathComponent: @"GNUmakefile"];
  make = [NSString stringWithContentsOfFile: makePath
                                   encoding: NSUTF8StringEncoding
                                      error: NULL];
  testAssert (
      [make rangeOfString: @"NewTool_C_FILES = Extra.c\n"].location
              != NSNotFound
          && [make rangeOfString: @"NewTool_OBJC_FILES = main.m\n"].location
                 != NSNotFound,
      @"GNUstep make handles C and Objective-C separately");
  file = [[tool projectPath] stringByAppendingPathComponent: @"PC.project"];
  NSData *snapshot = [NSData dataWithContentsOfFile: file];
  NSString *edited = [make stringByReplacingOccurrencesOfString: @"Extra.c"
                                                     withString: @"Custom.c"];
  [edited writeToFile: makePath
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  [tool removeFilesFromProject: [NSArray arrayWithObject: source]];
  NSError *error = nil;
  testAssert (
      ![tool saveProjectToPath: [tool projectPath] error: &error] && error &&
          [tool isDocumentEdited] &&
          [[NSData dataWithContentsOfFile: file] isEqual: snapshot] &&
          [[NSString stringWithContentsOfFile: makePath
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: edited],
      @"Conflicting make edits leave both files intact and retain pending edits");
  [make writeToFile: makePath
         atomically: YES
           encoding: NSUTF8StringEncoding
              error: NULL];
  testAssert (
      [tool saveProjectToPath: [tool projectPath]] &&
          [manager fileExistsAtPath: source] &&
          [[NSString stringWithContentsOfFile: makePath
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] rangeOfString: @"Extra.c"]
                  .location
              == NSNotFound,
      @"Retry removes the reference and the build input without deleting the source");
}

void
testProjectCenterImport (NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *package =
      [directory stringByAppendingPathComponent: @"Imported Project.pcproj"];
  [manager createDirectoryAtPath: package
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *projectFile =
      [package stringByAppendingPathComponent: @"PC.project"];
  NSString *sourcePath =
      [directory stringByAppendingPathComponent: @"Imported Source.m"];
  [@"int main(void) { return 0; }\n" writeToFile: sourcePath
                                      atomically: YES
                                        encoding: NSUTF8StringEncoding
                                           error: NULL];
  NSMutableDictionary *contents = [NSMutableDictionary
      dictionaryWithObjectsAndKeys:
          @"Imported Tool", @"PROJECT_NAME", @"Tool", @"PROJECT_TYPE",
          [NSArray arrayWithObject: @"Imported Source.m"], @"CLASS_FILES",
          [NSArray arrayWithObject: @"Imported Source.m"], @"OTHER_SOURCES",
          [NSArray arrayWithObject: @"Public.h"], @"HEADER_FILES",
          [NSArray arrayWithObject: @"Public.h"], @"PUBLIC_HEADERS",
          [NSArray arrayWithObject: @"Images/Icon.png"], @"IMAGES",
          [NSArray arrayWithObject: @"English.lproj/Main.gorm"], @"INTERFACES",
          [NSArray arrayWithObject: @"English.lproj/Localizable.strings"],
          @"LOCALIZED_RESOURCES", [NSArray arrayWithObject: @"data.txt"],
          @"OTHER_RESOURCES", [NSArray arrayWithObject: @"ImportedInfo.plist"],
          @"SUPPORTING_FILES", [NSArray arrayWithObject: @"README"],
          @"DOCU_FILES", [NSArray arrayWithObject: @"Foundation"],
          @"FRAMEWORKS", [NSArray arrayWithObject: @"gnustep-base"],
          @"LIBRARIES", [NSArray arrayWithObject: @"Include Files"],
          @"SEARCH_HEADER_DIRS", [NSArray arrayWithObject: @"Library Files"],
          @"SEARCH_LIB_DIRS", @"-DIMPORT_TEST=1", @"COMPILEROPTIONS",
          @"-Wl,--as-needed", @"LINKEROPTIONS", nil];
  [contents writeToFile: projectFile atomically: YES];
  NSData *original = [NSData dataWithContentsOfFile: projectFile];
  YCodeProject *document = [[YCodeProject alloc] init];
  NSError *error = nil;
  testAssert ([document readFromURL: [NSURL fileURLWithPath: package]
                             ofType: @"YCodeProjectCenterProjectType"
                              error: &error],
              @"Import a ProjectCenter package");
  PBXProject *project = [document project];
  PBXNativeTarget *target = [[project targets] lastObject];
  testAssert ([[target productType] isEqual: @"com.apple.product-type.tool"] &&
                  [[[target productReference] path] isEqual: @"Imported Tool"],
              @"Import preserves the ProjectCenter product type and name");
  PBXFileReference *source = nil;
  NSUInteger sources = 0, headers = 0, resources = 0, frameworks = 0;
  {
    NSEnumerator *phaseEnumerator = [[target buildPhases] objectEnumerator];
    PBXBuildPhase *phase;
    while ((phase = [phaseEnumerator nextObject]) != nil)
      {
        if ([phase isKindOfClass: [PBXSourcesBuildPhase class]])
          {
            sources = [[phase files] count];
            source = [[[phase files] lastObject] fileRef];
          }
        else if ([phase isKindOfClass: [PBXHeadersBuildPhase class]])
          {
            headers = [[phase files] count];
            testAssert (
                [[[[[phase files] lastObject] settings]
                    objectForKey: @"ATTRIBUTES"] containsObject: @"Public"],
                @"Imported public headers retain their visibility");
          }
        else if ([phase isKindOfClass: [PBXResourcesBuildPhase class]])
          resources = [[phase files] count];
        else if ([phase isKindOfClass: [PBXFrameworksBuildPhase class]])
          frameworks = [[phase files] count];
      }
  }
  testAssert (sources == 1 && headers == 1 && resources == 4
                  && frameworks == 1,
              @"Import separates build phases and removes duplicate entries");
  [document makeWindowControllers];
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  YCodeProjectNavigatorItem *item = [navigator itemForObject: source];
  testAssert (
      item != nil &&
          [[navigator resolvedFilePathForNavigatorItem: item]
              isEqual: sourcePath],
      @"Imported navigator references resolve outside the pcproj package, including spaces");
  testAssert (
      [[navigator outlineView] rowForItem: item] >= 0,
      @"Imported source files are visible immediately without expanding hidden groups");
  testAssert ([[document editorController]
                  openFile: [navigator resolvedFilePathForNavigatorItem: item]],
              @"Imported source opens in the editor");
  NSDictionary *settings =
      [[[target buildConfigurationList] defaultConfiguration] buildSettings];
  testAssert (
      [[settings objectForKey: @"HEADER_SEARCH_PATHS"]
          isEqual: [contents objectForKey: @"SEARCH_HEADER_DIRS"]]
          &&
          [[settings objectForKey: @"OTHER_CFLAGS"] isEqual: @"-DIMPORT_TEST=1"]
          && [[settings objectForKey: @"OTHER_LDFLAGS"]
              isEqual: @"-Wl,--as-needed -lgnustep-base"]
          && [[settings objectForKey: @"INFOPLIST_FILE"]
              isEqual: @"ImportedInfo.plist"],
      @"Import retains search paths, compiler and linker flags, libraries, and Info.plist");
  NSString *converted = [[package stringByDeletingPathExtension]
      stringByAppendingPathExtension: @"xcodeproj"];
  testAssert (
      [document saveProjectToPath: package] &&
          [[document projectPath] isEqual: package]
          && ![manager fileExistsAtPath: converted] &&
          [[NSData dataWithContentsOfFile: projectFile] isEqual: original],
      @"Saving unchanged ProjectCenter membership preserves bytes and format");
  testAssert ([document saveProjectToPath: converted],
              @"Save imported project as Xcode format");
  testAssert (
      [[document projectPath] isEqual: converted] &&
          [[[document fileURL] path] isEqual: converted] &&
          [[NSData dataWithContentsOfFile: projectFile] isEqual: original] &&
          [[manager contentsOfDirectoryAtPath: package error: NULL] count] == 1,
      @"Conversion saves beside the original package without changing PC.project");
  YCodeProject *reopened = [[YCodeProject alloc] init];
  testAssert ([reopened readFromURL: [NSURL fileURLWithPath: converted]
                             ofType: @"YCodeXcodeProjectType"
                              error: NULL]
                  && [[reopened projectDirectoryPath] isEqual: directory],
              @"Reopen the saved import with the same source root");
  PBXNativeTarget *reopenedTarget = [[[reopened project] targets] lastObject];
  testAssert ([[reopenedTarget productType] isEqual: [target productType]] &&
                  [[reopenedTarget buildPhases] count] == 4,
              @"Imported target survives serialization");
  [reopened close];
  [reopened release];
  YCodeProject *relocated = [[YCodeProject alloc] init];
  [relocated readFromURL: [NSURL fileURLWithPath: package]
                  ofType: @"YCodeProjectCenterProjectType"
                   error: NULL];
  NSString *relocatedPath = [directory
      stringByAppendingPathComponent: @"Elsewhere/Imported.xcodeproj"];
  testAssert ([relocated saveProjectToPath: relocatedPath],
              @"Save an import in another directory");
  [relocated close];
  [relocated release];
  relocated = [[YCodeProject alloc] init];
  testAssert ([relocated readFromURL: [NSURL fileURLWithPath: relocatedPath]
                              ofType: @"YCodeXcodeProjectType"
                               error: NULL],
              @"Reopen a relocated import");
  [relocated makeWindowControllers];
  PBXNativeTarget *relocatedTarget =
      [[[relocated project] targets] lastObject];
  PBXFileReference *relocatedSource =
      [[[[[relocatedTarget buildPhases] objectAtIndex: 0] files] lastObject]
          fileRef];
  YCodeProjectNavigatorController *relocatedNavigator =
      [relocated navigatorController];
  testAssert (
      [[relocatedNavigator
          resolvedFilePathForNavigatorItem: [relocatedNavigator
                                               itemForObject: relocatedSource]]
          isEqual: sourcePath],
      @"Relocated import still points to its original source files");
  testAssert (
      [[[[[relocatedTarget buildConfigurationList] defaultConfiguration]
          buildSettings] objectForKey: @"HEADER_SEARCH_PATHS"]
          isEqual: [NSArray arrayWithObject: [directory
                                               stringByAppendingPathComponent:
                                                   @"Include Files"]]],
      @"Relocated import retains its header search directory");
  [relocated close];
  [relocated release];
  NSArray *types = [NSArray arrayWithObjects: @"Application", @"Framework",
                                             @"Library", @"Bundle", nil];
  {
    NSEnumerator *typeEnumerator = [types objectEnumerator];
    NSString *type;
    while ((type = [typeEnumerator nextObject]) != nil)
      {
        [contents setObject: type forKey: @"PROJECT_TYPE"];
        [contents writeToFile: projectFile atomically: YES];
        YCodeProject *variant = [[YCodeProject alloc] init];
        testAssert (
            [variant readFromURL: [NSURL fileURLWithPath: package]
                          ofType: @"YCodeProjectCenterProjectType"
                           error: NULL],
            [NSString
                stringWithFormat: @"Import ProjectCenter %@ target", type]);
        [variant close];
        [variant release];
      }
  }
  {
    NSEnumerator *invalidEnumerator = [[NSArray
        arrayWithObjects: [NSDictionary dictionary],
                         [NSDictionary dictionaryWithObjectsAndKeys:
                                           @"Bad", @"PROJECT_NAME", @"Tool",
                                           @"PROJECT_TYPE",
                                           [NSNumber numberWithInt: 42],
                                           @"CLASS_FILES", nil],
                         nil] objectEnumerator];
    id invalid;
    while ((invalid = [invalidEnumerator nextObject]) != nil)
      {
        [invalid writeToFile: projectFile atomically: YES];
        error = nil;
        testAssert (
            ![document readFromURL: [NSURL fileURLWithPath: package]
                            ofType: @"YCodeProjectCenterProjectType"
                             error: &error]
                && error != nil && [document project] == project &&
                [[[document fileURL] path] isEqual: converted],
            @"Malformed imports fail without replacing the loaded project");
      }
  }
  [document close];
  [document release];
}

void
testProjectCenterExport (NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root =
      [directory stringByAppendingPathComponent: @"ProjectCenter Export"];
  [manager createDirectoryAtPath:
               [root stringByAppendingPathComponent: @"Resources"]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager createDirectoryAtPath:
               [root stringByAppendingPathComponent: @"English.lproj/Main.gorm"]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  {
    NSEnumerator *nameEnumerator = [[NSArray
        arrayWithObjects: @"Main.m", @"Public.h", @"Resources/Icon.png",
                         @"Notes.txt", nil] objectEnumerator];
    NSString *name;
    while ((name = [nameEnumerator nextObject]) != nil)
      [@"fixture" writeToFile: [root stringByAppendingPathComponent: name]
                   atomically: YES
                     encoding: NSUTF8StringEncoding
                        error: NULL];
  }
  NSString *legacyPath =
      [root stringByAppendingPathComponent: @"Legacy.pcproj"];
  NSDictionary *metadata = [NSDictionary
      dictionaryWithObjectsAndKeys: @"Legacy", @"PROJECT_NAME", @"PCAppProject",
                                   @"PROJECT_TYPE", @"Main.m", @"CLASS_FILES",
                                   @"Public.h", @"HEADER_FILES", @"Public.h",
                                   @"PUBLIC_HEADERS", @"Icon.png", @"IMAGES",
                                   @"Main.gorm", @"INTERFACES", @"Main.gorm",
                                   @"LOCALIZED_RESOURCES", @"Notes.txt",
                                   @"OTHER_FILES", @"English", @"LANGUAGE",
                                   @"-lgnustep-base -lgnustep-gui",
                                   @"LINKEROPTIONS", @"Preserve this metadata",
                                   @"PROJECT_COPYRIGHT", nil];
  [metadata writeToFile: legacyPath atomically: YES];
  NSString *customMake = [root stringByAppendingPathComponent: @"GNUmakefile"];
  [@"# Handwritten\nall::\n\t@true\n" writeToFile: customMake
                                       atomically: YES
                                         encoding: NSUTF8StringEncoding
                                            error: NULL];
  NSData *beforeSave = [NSData dataWithContentsOfFile: customMake];
  YCodeProject *document = [[YCodeProject alloc] init];
  testAssert (
      [document readFromURL: [NSURL fileURLWithPath: legacyPath]
                     ofType: @"YCodeProjectCenterProjectType"
                      error: NULL],
      @"Read a legacy flat pcproj with singleton file lists and legacy product type");
  NSString *extra = [root stringByAppendingPathComponent: @"Extra File.c"];
  [document addFilesToProject: [NSArray arrayWithObject: extra]];
  testAssert ([document writeSafelyToURL: [NSURL fileURLWithPath: legacyPath]
                                  ofType: @"YCodeProjectCenterProjectType"
                        forSaveOperation: NSSaveOperation
                                   error: NULL],
              @"Save flat ProjectCenter files through NSDocument");
  NSMutableDictionary *expected =
      [NSMutableDictionary dictionaryWithDictionary: metadata];
  [expected setObject: [NSArray arrayWithObject: @"Extra File.c"]
               forKey: @"OTHER_SOURCES"];
  testAssert (
      [[NSDictionary dictionaryWithContentsOfFile: legacyPath]
          isEqual: expected],
      @"Flat saves preserve original categories, aliases and singleton values");
  testAssert ([[NSData dataWithContentsOfFile: customMake] isEqual: beforeSave],
              @"Leave handwritten GNUmakefiles byte-for-byte intact");
  [document removeFilesFromProject: [NSArray arrayWithObject: extra]];
  testAssert ([document saveProjectToPath: legacyPath]
                  && ![document isDocumentEdited],
              @"Remove a flat project reference");
  [document makeWindowControllers];
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  NSMutableArray *expectedPaths = [NSMutableArray array];
  {
    NSEnumerator *groupEnumerator =
        [[[[document project] mainGroup] children] objectEnumerator];
    PBXGroup *group;
    while ((group = [groupEnumerator nextObject]) != nil)
      {
        {
          NSEnumerator *referenceEnumerator =
              [[group children] objectEnumerator];
          PBXFileReference *reference;
          while ((reference = [referenceEnumerator nextObject]) != nil)
            {
              if ([[reference sourceTree] isEqual: @"BUILT_PRODUCTS_DIR"])
                continue;
              YCodeProjectNavigatorItem *item =
                  [navigator itemForObject: reference];
              NSString *path =
                  [navigator resolvedFilePathForNavigatorItem: item];
              testAssert (
                  [[navigator outlineView] rowForItem: item] >= 0,
                  @"Imported sources, headers, resources, and supporting files are visible");
              testAssert (
                  [manager fileExistsAtPath: path],
                  @"ProjectCenter category paths locate the actual files");
              if (path)
                [expectedPaths addObject: path];
            }
        }
      }
  }
  testAssert (
      [expectedPaths count] == 5 &&
          [expectedPaths containsObject: [root stringByAppendingPathComponent:
                                                  @"Resources/Icon.png"]]
          &&
          [expectedPaths containsObject: [root stringByAppendingPathComponent:
                                                  @"English.lproj/Main.gorm"]],
      @"Import resolves Resources and localized interface files without duplicates");
  [document updateChangeCount: NSChangeDone];
  NSString *exportPath =
      [root stringByAppendingPathComponent: @"Exports/Exported.pcproj"];
  NSError *error = nil;
  testAssert ([document exportProjectCenterToPath: exportPath error: &error]
                  && error == nil,
              @"Export a ProjectCenter package to another directory");
  testAssert (
      [[document projectPath] isEqual: legacyPath] &&
          [document isDocumentEdited],
      @"Export leaves the current project identity and unsaved state intact");
  NSDictionary *exported = [NSDictionary
      dictionaryWithContentsOfFile:
          [exportPath stringByAppendingPathComponent: @"PC.project"]];
  testAssert (
      [[exported objectForKey: @"PROJECT_COPYRIGHT"]
          isEqual: @"Preserve this metadata"]
          && [[exported objectForKey: @"CLASS_FILES"] count] == 1 &&
          [[exported objectForKey: @"PUBLIC_HEADERS"] count] == 1 &&
          [[exported objectForKey: @"LIBRARIES"] count] == 2,
      @"Export retains file membership, public headers, libraries, and ProjectCenter metadata");
  YCodeProject *reopened = [[YCodeProject alloc] init];
  testAssert ([reopened readFromURL: [NSURL fileURLWithPath: exportPath]
                             ofType: @"YCodeProjectCenterProjectType"
                              error: NULL],
              @"Reimport the exported ProjectCenter package");
  [reopened makeWindowControllers];
  NSMutableArray *actualPaths = [NSMutableArray array];
  {
    NSEnumerator *groupEnumerator =
        [[[[reopened project] mainGroup] children] objectEnumerator];
    PBXGroup *group;
    while ((group = [groupEnumerator nextObject]) != nil)
      {
        {
          NSEnumerator *referenceEnumerator =
              [[group children] objectEnumerator];
          PBXFileReference *reference;
          while ((reference = [referenceEnumerator nextObject]) != nil)
            {
              NSString *path = [[reopened navigatorController]
                  resolvedFilePathForNavigatorItem:
                      [[reopened navigatorController]
                          itemForObject: reference]];
              if (path)
                [actualPaths addObject: path];
            }
        }
      }
  }
  testAssert ([[actualPaths sortedArrayUsingSelector: @selector (compare:)]
                  isEqual: [expectedPaths
                              sortedArrayUsingSelector: @selector (compare:)]],
              @"Export and reimport preserve every original file location");
  [reopened close];
  [reopened release];
  NSString *blocked =
      [root stringByAppendingPathComponent: @"Notes.txt/Blocked.pcproj"];
  error = nil;
  testAssert (![document exportProjectCenterToPath: blocked error: &error]
                  && error != nil,
              @"Export reports an unwritable destination");
  NSMenu *fileMenu = [[[NSApp mainMenu] itemWithTitle: @"File"] submenu];
  id exportItem = [fileMenu itemWithTitle: @"Export ProjectCenter Project..."];
  testAssert (exportItem != nil
                  && sel_isEqual ([exportItem action],
                                  @selector (exportProjectCenter:)),
              @"File menu exposes ProjectCenter export");
  [document updateChangeCount: NSChangeCleared];
  [document close];
  [document release];
}
