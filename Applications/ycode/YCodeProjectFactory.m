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

#import "YCodeProjectFactory.h"
#import "YCodeGNUstep.h"
#import <XCode/XCode.h>

/* Run configuration tools directly, preserving PATH and DEVELOPER_DIR. Never
 * embed tool output or installation paths in shell commands. */
static NSString *
YCodeConfigurationToolOutput (NSString *tool, NSArray *arguments)
{
  NSTask *task = AUTORELEASE ([[NSTask alloc] init]);
  NSPipe *pipe = [NSPipe pipe];
#ifdef _WIN32
  [task setLaunchPath: tool];
  [task setArguments: arguments];
#else
  [task setLaunchPath: @"/usr/bin/env"];
  NSMutableArray *resolved = [NSMutableArray arrayWithObject: tool];
  [resolved addObjectsFromArray: arguments];
  [task setArguments: resolved];
#endif
  [task setStandardOutput: pipe];
  [task setStandardError: [NSFileHandle fileHandleWithNullDevice]];
  @try
    {
      [task launch];
      NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
      [task waitUntilExit];
      if ([task terminationStatus] != 0)
        return nil;
      NSString *output
          = AUTORELEASE ([[NSString alloc] initWithData: data
                                               encoding: NSUTF8StringEncoding]);
      output = [output stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      return [output length] ? output : nil;
    }
  @catch (NSException *exception)
    {
      return nil;
    }
}

@implementation YCodeProjectFactory

/* These helpers accept search roots so packaged frameworks, flat GNUstep
 * installations, and SDK paths can be checked without host-specific prefixes. */
+ (BOOL) framework: (NSString *)name
    availableInDirectories: (NSArray *)directories
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSEnumerator *roots = [directories objectEnumerator];
  NSString *root;
  while ((root = [roots nextObject]) != nil)
    {
      NSString *framework =
          [root stringByAppendingPathComponent:
                    [name stringByAppendingPathExtension: @"framework"]];
      NSString *header = [framework
          stringByAppendingPathComponent:
              [@"Headers" stringByAppendingPathComponent:
                              [name stringByAppendingPathExtension: @"h"]]];
      if (![manager isReadableFileAtPath: header])
        continue;
      NSArray *binaries = [NSArray
          arrayWithObjects: name, [NSString stringWithFormat: @"%@.tbd", name],
                           [NSString stringWithFormat: @"lib%@.so", name],
                           [NSString stringWithFormat: @"lib%@.dylib", name],
                           [NSString stringWithFormat: @"lib%@.a", name],
                           [NSString stringWithFormat: @"%@.dll", name], nil];
      NSEnumerator *files = [binaries objectEnumerator];
      NSString *file;
      while ((file = [files nextObject]) != nil)
        if ([manager
                isReadableFileAtPath: [framework
                                         stringByAppendingPathComponent: file]])
          return YES;
    }
  return NO;
}

+ (BOOL) uiKitAvailableWithHeaders: (NSArray *)headers
                        libraries: (NSArray *)libraries
{
  NSFileManager *manager = [NSFileManager defaultManager];
  BOOL headerFound = NO;
  NSEnumerator *paths = [headers objectEnumerator];
  NSString *path;
  while ((path = [paths nextObject]) != nil)
    if ([manager isReadableFileAtPath:
                     [path stringByAppendingPathComponent: @"UIKit/UIKit.h"]])
      headerFound = YES;
  if (!headerFound)
    return NO;
  paths = [libraries objectEnumerator];
  while ((path = [paths nextObject]) != nil)
    {
      NSEnumerator *names = [[NSArray
          arrayWithObjects: @"libUIKit.so", @"libUIKit.dylib", @"libUIKit.a",
                           @"libUIKit.dll.a", @"UIKit.lib", @"UIKit.dll", nil]
          objectEnumerator];
      NSString *name;
      while ((name = [names nextObject]) != nil)
        if ([manager
                isReadableFileAtPath: [path
                                         stringByAppendingPathComponent: name]])
          return YES;
    }
  return NO;
}

+ (NSString *) uiKitSimulatorSDKPath
{
  NSString *sdk = YCodeConfigurationToolOutput (
      @"xcrun", [NSArray arrayWithObjects: @"--sdk", @"iphonesimulator",
                                          @"--show-sdk-path", nil]);
  if (![sdk isAbsolutePath])
    return nil;
  return
      [self framework: @"UIKit"
          availableInDirectories:
              [NSArray arrayWithObject: [sdk stringByAppendingPathComponent:
                                                @"System/Library/Frameworks"]]]
          ? sdk
          : nil;
}

+ (BOOL) supportsUIKitApplications
{
#ifdef GNUSTEP
  NSMutableArray *frameworks = [NSMutableArray array];
  NSMutableArray *headers = [NSMutableArray array];
  NSMutableArray *libraries = [NSMutableArray array];
  NSEnumerator *directories = [NSSearchPathForDirectoriesInDomains (
      NSLibraryDirectory, NSAllDomainsMask, YES) objectEnumerator];
  NSString *directory;
  while ((directory = [directories nextObject]) != nil)
    {
      [frameworks
          addObject: [directory stringByAppendingPathComponent: @"Frameworks"]];
      [headers
          addObject: [directory stringByAppendingPathComponent: @"Headers"]];
      [libraries
          addObject: [directory stringByAppendingPathComponent: @"Libraries"]];
    }
  NSEnumerator *domains = [[NSArray
      arrayWithObjects: @"USER", @"LOCAL", @"SYSTEM", nil] objectEnumerator];
  NSString *domain;
  while ((domain = [domains nextObject]) != nil)
    {
      NSString *path = YCodeConfigurationToolOutput (
          @"gnustep-config",
          [NSArray
              arrayWithObject:
                  [NSString stringWithFormat: @"--variable=GNUSTEP_%@_HEADERS",
                                             domain]]);
      if ([path isAbsolutePath])
        [headers addObject: path];
      path = YCodeConfigurationToolOutput (
          @"gnustep-config",
          [NSArray
              arrayWithObject: [NSString stringWithFormat:
                                            @"--variable=GNUSTEP_%@_LIBRARIES",
                                            domain]]);
      if ([path isAbsolutePath])
        [libraries addObject: path];
    }
  return [self framework: @"UIKit" availableInDirectories: frameworks] ||
         [self uiKitAvailableWithHeaders: headers libraries: libraries];
#else
  return [self uiKitSimulatorSDKPath] != nil;
#endif
}

+ (BOOL) supportsUIKitApplicationsInFormat: (NSString *)format
{
#ifndef GNUSTEP
  if (![format isEqual: @"Xcode"])
    return NO;
#endif
  return [[NSArray arrayWithObjects: @"Xcode", @"ProjectCenter", @"GNUmakefile",
                                    nil] containsObject: format]
         && [self supportsUIKitApplications];
}

+ (NSArray *) newProjectTypes
{
  return [[self standardProjectTypes]
      arrayByAddingObjectsFromArray: [[[YCodeProject projectTypeBundles]
                                        allKeys]
                                        sortedArrayUsingSelector: @selector
                                        (compare:)]];
}

+ (NSArray *) standardProjectTypes
{
  return [NSArray arrayWithObjects: @"Application", @"Tool", @"Bundle",
                                   @"Framework", @"Library", @"StaticLibrary",
                                   @"Aggregate", @"ResourceSet", nil];
}

+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
{
  return [self createNewProjectAtPath: path
                                 name: name
                                 type: type
                          productType: @"Application"];
}

+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType
{
  return [self createNewProjectAtPath: path
                                 name: name
                                 type: type
                          productType: productType
                 applicationFramework: @"AppKit"];
}

+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType
                    applicationFramework: (NSString *)applicationFramework
{
  NSDictionary *bundleType = productType ? [[YCodeProject projectTypeBundles]
                                               objectForKey: productType]
                                         : nil;
  if (bundleType)
    {
      if (![applicationFramework isEqual: @"AppKit"])
        return nil;
      productType = [bundleType objectForKey: @"Base"];
    }
  BOOL uiKit = [applicationFramework isEqual: @"UIKit"];
  BOOL webObjects = [applicationFramework isEqual: @"GSWebWO"];
  BOOL gsWeb = webObjects || [applicationFramework isEqual: @"GSWeb"];
  NSString *component = webObjects ? @"Main.wo" : @"Main.gswc";
  if ((gsWeb
       && (![productType isEqual: @"Application"]
           || ![type isEqual: @"GNUmakefile"]))
      || (!uiKit && !gsWeb && ![applicationFramework isEqual: @"AppKit"])
      || (uiKit
          && (![productType isEqual: @"Application"]
              || ![self supportsUIKitApplicationsInFormat: type])))
    return nil;
  NSFileManager *manager = [NSFileManager defaultManager];
  BOOL aggregate = [productType isEqual: @"Aggregate"];
  BOOL resourceSet = [productType isEqual: @"ResourceSet"];
  BOOL makeOnly = aggregate || resourceSet;
  if (makeOnly && ![type isEqual: @"ProjectCenter"])
    return nil;
  if (![[self standardProjectTypes] containsObject: productType]
      || ![path length] || ![name length]
      || ![[name lastPathComponent] isEqual: name] || [name isEqual: @"."] ||
      [name isEqual: @".."] || [name rangeOfString: @"\\"].location != NSNotFound
      || (![type isEqual: @"Xcode"] && ![type isEqual: @"ProjectCenter"]
          && ![type isEqual: @"GNUmakefile"]))
    return nil;
  NSMutableString *productName = [NSMutableString string];
  NSCharacterSet *allowed = [NSCharacterSet
      characterSetWithCharactersInString:
          @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"];
  NSUInteger characterIndex;
  for (characterIndex = 0; characterIndex < [name length]; characterIndex++)
    {
      unichar character = [name characterAtIndex: characterIndex];
      if ([allowed characterIsMember: character])
        [productName appendFormat: @"%C", character];
      else
        [productName appendString: @"_"];
    }
  BOOL isDirectory = NO;
  if ([manager fileExistsAtPath: path isDirectory: &isDirectory])
    {
      NSArray *contents = [manager contentsOfDirectoryAtPath: path error: NULL];
      if (!isDirectory || !contents || [contents count])
        return nil;
    }
  if (![manager createDirectoryAtPath: path
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL])
    return nil;

  BOOL application = [productType isEqual: @"Application"];
  BOOL tool = [productType isEqual: @"Tool"];
  BOOL bundle = [productType isEqual: @"Bundle"];
  BOOL framework = [productType isEqual: @"Framework"];
  NSMutableDictionary *files = [NSMutableDictionary dictionary];
  NSArray *sources;
  NSArray *headers;
  NSArray *resources = [NSArray array];
  if (application)
    {
      NSString *templates = [[NSBundle mainBundle] pathForResource: @"Templates"
                                                            ofType: nil];
      if (!templates)
        return nil;
      NSMutableArray *templateFiles =
          [NSMutableArray arrayWithObjects: @"main.m", @"AppController.h",
                                           @"AppController.m", nil];
      if (gsWeb)
        [templateFiles
            setArray: [NSArray arrayWithObjects: @"main.m", @"Application.h",
                                               @"Application.m", @"Main.h",
                                               @"Main.m", @"Session.h",
                                               @"Session.m", @"DirectAction.h",
                                               @"DirectAction.m", component,
                                               @"README.md", nil]];
      if (!uiKit && !gsWeb)
        [templateFiles addObject: @"MainMenu.xib"];
      NSEnumerator *enumerator = [templateFiles objectEnumerator];
      NSString *file;
      while ((file = [enumerator nextObject]) != nil)
        {
          NSString *source = [[templates
              stringByAppendingPathComponent: webObjects
                                                 ? @"WebObjectsApplication"
                                             : gsWeb ? @"GSWebApplication"
                                             : uiKit ? @"UIKitApplication"
                                                     : @"Application"]
              stringByAppendingPathComponent: file];
          if (![manager
                  copyItemAtPath: source
                          toPath: [path stringByAppendingPathComponent: file]
                           error: NULL])
            return nil;
        }
      sources = [NSArray arrayWithObjects: @"main.m", @"AppController.m", nil];
      headers = [NSArray arrayWithObject: @"AppController.h"];
      if (gsWeb)
        {
          sources =
              [NSArray arrayWithObjects: @"main.m", @"Application.m", @"Main.m",
                                        @"Session.m", @"DirectAction.m", nil];
          headers =
              [NSArray arrayWithObjects: @"Application.h", @"Main.h",
                                        @"Session.h", @"DirectAction.h", nil];
          resources = [NSArray arrayWithObject: @"README.md"];
        }
      else if (!uiKit)
        resources = [NSArray arrayWithObject: @"MainMenu.xib"];
    }
  else if (makeOnly)
    {
      sources = [NSArray array];
      headers = [NSArray array];
      if (resourceSet
          && ![manager createDirectoryAtPath:
                           [path stringByAppendingPathComponent: @"Resources"]
                 withIntermediateDirectories: NO
                                  attributes: nil
                                       error: NULL])
        return nil;
    }
  else if (tool)
    {
      [files
          setObject:
              @"#import <Foundation/Foundation.h>\n\nint main(int argc, const char *argv[])\n{\n  NSAutoreleasePool *pool = [NSAutoreleasePool new];\n  NSLog(@\"Hello, world!\");\n  [pool drain];\n  return 0;\n}\n"
             forKey: @"main.m"];
      sources = [NSArray arrayWithObject: @"main.m"];
      headers = [NSArray array];
    }
  else
    {
      [files
          setObject:
              @"#import <Foundation/Foundation.h>\n\n@interface ProjectObject : NSObject\n@end\n"
             forKey: @"ProjectObject.h"];
      [files
          setObject:
              @"#import \"ProjectObject.h\"\n\n@implementation ProjectObject\n@end\n"
             forKey: @"ProjectObject.m"];
      sources = [NSArray arrayWithObject: @"ProjectObject.m"];
      headers = [NSArray arrayWithObject: @"ProjectObject.h"];
    }
  NSMutableDictionary *info = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: productName, @"CFBundleExecutable",
                                   productName, @"NSExecutable", name,
                                   @"CFBundleName", @"1.0", @"CFBundleVersion",
                                   nil];
  if (application)
    {
      [info setObject: gsWeb   ? @"Application"
                      : uiKit ? @"UIApplication"
                              : @"NSApplication"
               forKey: @"NSPrincipalClass"];
      if (!uiKit && !gsWeb)
        [info setObject: @"MainMenu" forKey: @"NSMainNibFile"];
      [info setObject: @"APPL" forKey: @"CFBundlePackageType"];
      if (gsWeb)
        [info setObject: [NSDictionary
                            dictionaryWithObjectsAndKeys:
                                @"127.0.0.1",
                                webObjects ? @"WOHost" : @"GSWHost", @"9001",
                                webObjects ? @"WOPort" : @"GSWPort", @"YES",
                                webObjects ? @"WODirectConnectEnabled"
                                           : @"GSWDirectConnectEnabled",
                                nil]
                 forKey: @"defaults"];
      if (uiKit)
        {
          NSString *identifier = [@"org.gnustep."
              stringByAppendingString:
                  [productName stringByReplacingOccurrencesOfString: @"_"
                                                         withString: @"-"]];
          [info setObject: identifier forKey: @"CFBundleIdentifier"];
          [info setObject: @"1.0" forKey: @"CFBundleShortVersionString"];
          [info setObject: [NSDictionary dictionary] forKey: @"UILaunchScreen"];
          [info setObject: [NSArray
                              arrayWithObjects:
                                  @"UIInterfaceOrientationPortrait",
                                  @"UIInterfaceOrientationPortraitUpsideDown",
                                  @"UIInterfaceOrientationLandscapeLeft",
                                  @"UIInterfaceOrientationLandscapeRight", nil]
                   forKey: @"UISupportedInterfaceOrientations"];
        }
    }
  else if (bundle)
    [info setObject: @"ProjectObject" forKey: @"NSPrincipalClass"];
  NSString *infoFile = [productName stringByAppendingString: @"Info.plist"];
  if (bundleType)
    {
      NSDictionary *templates = [bundleType objectForKey: @"Files"];
      NSEnumerator *names = [[[templates allKeys]
          sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
      NSString *entry;
      while ((entry = [names nextObject]))
        {
          if ([entry isEqual: infoFile])
            return nil;
          if (![files objectForKey: entry])
            {
              if ([[entry pathExtension] isEqual: @"m"])
                sources = [sources arrayByAddingObject: entry];
              else if ([[entry pathExtension] isEqual: @"h"])
                headers = [headers arrayByAddingObject: entry];
              else
                resources = [resources arrayByAddingObject: entry];
            }
          [files
              setObject:
                  [[templates objectForKey: entry]
                      stringByReplacingOccurrencesOfString: @"__PRODUCT_NAME__"
                                                withString: productName]
                 forKey: entry];
        }
    }
  if (!makeOnly
      && ![info writeToFile: [path stringByAppendingPathComponent: infoFile]
                 atomically: YES])
    return nil;
  NSEnumerator *enumerator = [files keyEnumerator];
  NSString *file;
  while ((file = [enumerator nextObject]) != nil)
    if (![[files objectForKey: file]
            writeToFile: [path stringByAppendingPathComponent: file]
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL])
      return nil;

  NSMutableDictionary *metadata = [NSMutableDictionary
      dictionaryWithObjectsAndKeys:
          productName, @"PROJECT_NAME", productType, @"PROJECT_TYPE", sources,
          @"CLASS_FILES", headers, @"HEADER_FILES", resources, @"INTERFACES",
          [NSArray arrayWithObject: infoFile], @"SUPPORTING_FILES",
          [NSArray arrayWithObject: application ? (webObjects ? @"WebObjects"
                                                  : gsWeb    ? @"GSWeb"
                                                  : uiKit    ? @"UIKit"
                                                             : @"AppKit")
                                               : @"Foundation"],
          @"FRAMEWORKS", nil];
  if ([type isEqual: @"ProjectCenter"])
    [metadata
        setObject: [NSArray arrayWithObjects: @"all", @"clean", @"check", nil]
           forKey: @"BUILDER_TARGETS"];
  if (makeOnly)
    {
      [metadata removeObjectForKey: @"SUPPORTING_FILES"];
      [metadata removeObjectForKey: @"FRAMEWORKS"];
    }
  if (framework)
    [metadata setObject: headers forKey: @"PUBLIC_HEADERS"];
  if (application)
    [metadata setObject: gsWeb   ? @"Application"
                        : uiKit ? @"UIApplication"
                                : @"NSApplication"
                 forKey: @"PRINCIPAL_CLASS"];
  else if (bundle)
    [metadata setObject: @"ProjectObject" forKey: @"PRINCIPAL_CLASS"];
  NSString *package =
      [path stringByAppendingPathComponent:
                [name stringByAppendingPathExtension: [type isEqual: @"Xcode"]
                                                         ? @"xcodeproj"
                                                         : @"pcproj"]];
  YCodeProject *document = AUTORELEASE ([[YCodeProject alloc] init]);
  if (![type isEqual: @"GNUmakefile"])
    {
      if (![document convertProjectCenterProject: metadata fromPath: package])
        return nil;
      [[[document project] mainGroup] setName: name];
      PBXTarget *target = [[[document project] targets] objectAtIndex: 0];
      enumerator = [[[target buildConfigurationList] buildConfigurations]
          objectEnumerator];
      XCBuildConfiguration *configuration;
      while ((configuration = [enumerator nextObject]) != nil)
        {
          [[configuration buildSettings] setObject: @"NO"
                                            forKey: @"CLANG_ENABLE_OBJC_ARC"];
          if (uiKit && [type isEqual: @"Xcode"])
            {
              NSMutableDictionary *settings = [configuration buildSettings];
              /* Apple resolves these relative to its selected SDK. GNUstep's
               * buildtool maps framework names to its own compiler/link flags. */
              [settings setObject: @"iphonesimulator" forKey: @"SDKROOT"];
              [settings setObject: @"iphoneos iphonesimulator"
                           forKey: @"SUPPORTED_PLATFORMS"];
              [settings setObject: @"1,2" forKey: @"TARGETED_DEVICE_FAMILY"];
              [settings setObject: @"14.0"
                           forKey: @"IPHONEOS_DEPLOYMENT_TARGET"];
              [settings setObject: [info objectForKey: @"CFBundleIdentifier"]
                           forKey: @"PRODUCT_BUNDLE_IDENTIFIER"];
              [settings setObject: @"Automatic" forKey: @"CODE_SIGN_STYLE"];
            }
        }
    }
  if ([type isEqual: @"Xcode"])
    {
      if (![document saveProjectToPath: package])
        return nil;
    }
  else
    {
      if ([type isEqual: @"ProjectCenter"])
        {
          if (![manager createDirectoryAtPath: package
                  withIntermediateDirectories: YES
                                   attributes: nil
                                        error: NULL]
              || ![metadata
                  writeToFile: [package
                                  stringByAppendingPathComponent: @"PC.project"]
                   atomically: YES])
            return nil;
          [[document settings] setObject: metadata
                                  forKey: @"ProjectCenterMetadata"];
        }
      NSString *kind = aggregate     ? @"PACKAGE"
                       : resourceSet ? @"RESOURCE_SET"
                       : gsWeb       ? @"GSWAPP"
                       : application ? @"APP"
                       : tool        ? @"TOOL"
                       : bundle      ? @"BUNDLE"
                       : framework   ? @"FRAMEWORK"
                                     : @"LIBRARY";
      NSString *makeType = aggregate     ? @"aggregate"
                           : resourceSet ? @"resource-set"
                           : gsWeb       ? @"gswapp"
                           : application ? @"application"
                           : tool        ? @"tool"
                           : bundle      ? @"bundle"
                           : framework   ? @"framework"
                                         : @"library";
      NSMutableString *makefile = [NSMutableString
          stringWithFormat:
              @"ifeq ($(GNUSTEP_MAKEFILES),)\n GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)\nendif\n"
               "include $(GNUSTEP_MAKEFILES)/common.make\n\n%@_NAME = %@\n",
              kind, productName];
      if ([type isEqual: @"ProjectCenter"])
        {
          [makefile appendString: YCodeMakeMembership (metadata)];
          if (resourceSet)
            [makefile
                appendFormat:
                    @"%@_INSTALL_DIR = $(GNUSTEP_LIBRARY)/Libraries/Resources/%@\n",
                    productName, productName];
          [makefile appendString: @"-include GNUmakefile.preamble\n"];
        }
      else
        [makefile
            appendFormat:
                @"%@_OBJC_FILES = %@\n%@_HEADER_FILES = %@\n%@_RESOURCE_FILES = %@\n",
                productName, [sources componentsJoinedByString: @" "],
                productName, [headers componentsJoinedByString: @" "],
                productName, [resources componentsJoinedByString: @" "]];

      if (gsWeb)
        {
          [makefile
              appendFormat:
                  @"%@_PRINCIPAL_CLASS = Application\n%@_HAS_GSWCOMPONENTS = YES\n%@_COMPONENTS = %@\n%@_GSWAPP_INFO_PLIST = %@\n",
                  productName, productName, productName, component,
                  productName, infoFile];
          [makefile
              appendString:
                  webObjects
                      ? @"include $(GNUSTEP_MAKEFILES)/Auxiliary/gsweb_wo.make\n"
                      : @"ADDITIONAL_GSW_LIBS += -lGSWeb\n"];
        }
      if (application && !uiKit && !gsWeb)
        [makefile
            appendFormat: @"%@_MAIN_MODEL_FILE = MainMenu\n", productName];
      if (uiKit)
        [makefile appendFormat: @"%@_GUI_LIBS += -lUIKit\n", productName];
      if (bundle)
        [makefile
            appendFormat: @"%@_PRINCIPAL_CLASS = ProjectObject\n", productName];
      if ([productType isEqual: @"StaticLibrary"])
        [makefile appendString: @"shared = no\n"];
      [makefile
          appendFormat: @"\ninclude $(GNUSTEP_MAKEFILES)/%@.make\n", makeType];
      if ([type isEqual: @"ProjectCenter"])
        [makefile appendString: @"-include GNUmakefile.postamble\n"];
      if (![makefile
              writeToFile: [path stringByAppendingPathComponent: @"GNUmakefile"]
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: NULL])
        return nil;
    }
  if ([type isEqual: @"GNUmakefile"])
    {
      if (gsWeb)
        {
          NSDictionary *settings = [NSDictionary
              dictionaryWithObjectsAndKeys:
                  [productName stringByAppendingPathExtension: @"gswa"],
                  @"Executable", [NSArray arrayWithObject: @"all"],
                  @"MakeTargets", @"all", @"BuildTarget", @"clean",
                  @"CleanTarget", nil];
          if (![settings writeToFile: [path stringByAppendingPathComponent:
                                               @".ycode.plist"]
                          atomically: YES])
            return nil;
        }
      if (![document readFromURL: [NSURL fileURLWithPath: path]
                          ofType: @"YCodeMakeProjectType"
                           error: NULL])
        return nil;
      [document setFileType: @"YCodeMakeProjectType"];
      return document;
    }
  [document setFileURL: [NSURL fileURLWithPath: package]];
  [document setFileType: [type isEqual: @"Xcode"]
                            ? @"YCodeXcodeProjectType"
                            : @"YCodeProjectCenterProjectType"];
  return document;
}

@end
