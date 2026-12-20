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

#import "YCodeProjectCenterImporter.h"
#import "YCodeProjectPersistence.h"
#import <XCode/XCode.h>

static NSMutableDictionary *
YCodeBuildSettingsForProduct (NSString *productName)
{
  NSMutableDictionary *settings = [NSMutableDictionary dictionary];

  [settings setObject: @"macosx" forKey: @"SDKROOT"];
  [settings setObject: @"$(inherited)" forKey: @"HEADER_SEARCH_PATHS"];
  [settings setObject: @"$(inherited)" forKey: @"LIBRARY_SEARCH_PATHS"];
  [settings setObject: productName forKey: @"PRODUCT_NAME"];
  [settings setObject: @"YES" forKey: @"GCC_ENABLE_OBJC_EXCEPTIONS"];

  return settings;
}

static XCConfigurationList *
YCodeConfigurationList (NSString *productName)
{
  XCBuildConfiguration *debug = nil;
  XCBuildConfiguration *release = nil;
  XCConfigurationList *list = nil;
  NSMutableDictionary *debugSettings = nil;
  NSMutableDictionary *releaseSettings = nil;
  NSMutableArray *configs = nil;

  debugSettings = YCodeBuildSettingsForProduct (productName);
  [debugSettings setObject: @"YES" forKey: @"GCC_GENERATE_DEBUGGING_SYMBOLS"];
  [debugSettings setObject: @"0" forKey: @"GCC_OPTIMIZATION_LEVEL"];

  releaseSettings = [NSMutableDictionary
      dictionaryWithDictionary: YCodeBuildSettingsForProduct (productName)];
  [releaseSettings setObject: @"NO" forKey: @"GCC_GENERATE_DEBUGGING_SYMBOLS"];
  [releaseSettings setObject: @"s" forKey: @"GCC_OPTIMIZATION_LEVEL"];

  debug = AUTORELEASE ([[XCBuildConfiguration alloc]
       initWithName: @"Debug"
      buildSettings: debugSettings]);
  release = AUTORELEASE ([[XCBuildConfiguration alloc]
       initWithName: @"Release"
      buildSettings: releaseSettings]);
  configs = [NSMutableArray arrayWithObjects: debug, release, nil];

  list = AUTORELEASE (
      [[XCConfigurationList alloc] initWithConfigurations: configs]);
  [list setDefaultConfigurationName: @"Debug"];
  [list setDefaultConfigurationIsVisible: @"0"];

  return list;
}

static PBXBuildFile *
YCodeBuildFile (PBXFileReference *fileRef)
{
  PBXBuildFile *buildFile = AUTORELEASE ([[PBXBuildFile alloc] init]);
  [buildFile setFileRef: fileRef];
  return buildFile;
}

static PBXFileReference *
YCodeFileReference (NSString *path)
{
  PBXFileReference *fileRef
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: path]);
  [fileRef setSourceTree: @"<group>"];
  return fileRef;
}

static PBXBuildPhase *
YCodeBuildPhase (Class phaseClass, NSMutableArray *files,
                 PBXNativeTarget *target, NSString *name)
{
  PBXBuildPhase *phase
      = AUTORELEASE ([[phaseClass alloc] initWithFiles: files
                                       buildActionMask: @"2147483647"
                                  runOnlyForDeployment: @"0"
                                                target: target
                                                  name: name]);
  return phase;
}

@implementation YCodeProjectCenterImporter

+ (PBXContainer *) loadProjectCenterProject: (NSDictionary *)projectDict
                                  fromPath: (NSString *)path
{
  NSDictionary *normalized = [self normalizedProjectCenterProject: projectDict
                                                         fromPath: path];
  if (!normalized)
    return nil;
  PBXContainer *container = [self convertProjectCenterProject: normalized];
  NSString *projectPath = YCodeProjectPackagePathForPath (path);
  [container
      setFilename: [projectPath
                      stringByAppendingPathComponent: @"project.pbxproj"]];
  [container setParameter: projectPath];
  return container;
}

+ (NSDictionary *) normalizedProjectCenterProject: (NSDictionary *)projectDict
                                        fromPath: (NSString *)path
{
  if (![projectDict isKindOfClass: [NSDictionary class]])
    return nil;
  NSMutableDictionary *normalized =
      [NSMutableDictionary dictionaryWithDictionary: projectDict];
  NSArray *listKeys = [NSArray
      arrayWithObjects: @"CLASS_FILES", @"OTHER_SOURCES", @"HEADER_FILES",
                       @"PUBLIC_HEADERS", @"IMAGES", @"INTERFACES",
                       @"LOCALIZED_RESOURCES", @"OTHER_RESOURCES",
                       @"SUPPORTING_FILES", @"DOCU_FILES", @"OTHER_FILES",
                       @"NON_PROJECT_FILES", @"FRAMEWORKS", @"LIBRARIES",
                       @"SEARCH_HEADER_DIRS", @"SEARCH_LIB_DIRS",
                       @"SUBPROJECTS", nil];
  {
    NSEnumerator *keyEnumerator = [listKeys objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        id value = [normalized objectForKey: key];
        if ([value isKindOfClass: [NSString class]])
          [normalized
              setObject: [value length] ? [NSArray arrayWithObject: value]
                                       : [NSArray array]
                 forKey: key];
      }
  }
  id graph = [normalized objectForKey: @"YCodeDependencies"];
  if (graph)
    {
      if (![graph isKindOfClass: [NSDictionary class]])
        return nil;
      NSEnumerator *nodes = [graph keyEnumerator];
      id node;
      while ((node = [nodes nextObject]))
        {
          id inputs = [graph objectForKey: node];
          if (![node isKindOfClass: [NSString class]]
              || ![inputs isKindOfClass: [NSArray class]])
            return nil;
          NSEnumerator *items = [inputs objectEnumerator];
          id input;
          while ((input = [items nextObject]))
            if (![input isKindOfClass: [NSString class]])
              return nil;
        }
    }
  NSString *legacyType = [normalized objectForKey: @"PROJECT_TYPE"];
  if ([legacyType isKindOfClass: [NSString class]])
    {
      NSDictionary *aliases = [NSDictionary
          dictionaryWithObjectsAndKeys: @"Application", @"PCAppProject",
                                       @"Tool", @"PCToolProject", @"Library",
                                       @"PCLibProject", @"Framework",
                                       @"PCFrameworkProject", @"Bundle",
                                       @"PCBundleProject", @"Aggregate",
                                       @"PCAggregateProject", @"ResourceSet",
                                       @"PCResourceSetProject", nil];
      if ([aliases objectForKey: legacyType])
        [normalized setObject: [aliases objectForKey: legacyType]
                       forKey: @"PROJECT_TYPE"];
    }
  NSString *root = [path stringByDeletingLastPathComponent];
  id localized = [normalized objectForKey: @"LOCALIZED_RESOURCES"];
  NSString *language = [normalized objectForKey: @"LANGUAGE"];
  if (![language isKindOfClass: [NSString class]] || ![language length])
    language = @"English";
  {
    NSEnumerator *keyEnumerator = [[NSArray
        arrayWithObjects: @"IMAGES", @"INTERFACES", @"OTHER_RESOURCES",
                         @"LOCALIZED_RESOURCES", nil] objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        id entries = [normalized objectForKey: key];
        if (![entries isKindOfClass: [NSArray class]])
          continue;
        NSMutableArray *resolved = [NSMutableArray array];
        {
          NSEnumerator *entryEnumerator = [entries objectEnumerator];
          id entry;
          while ((entry = [entryEnumerator nextObject]) != nil)
            {
              if (![entry isKindOfClass: [NSString class]] || ![entry length])
                return nil;
              NSString *file = entry;
              NSString *firstComponent =
                  [[file pathComponents] count]
                      ? [[file pathComponents] objectAtIndex: 0]
                      : @"";
              BOOL explicitResourcePath =
                  [firstComponent isEqual: @"Resources"] ||
                  [[firstComponent pathExtension] isEqual: @"lproj"];
              if (![file isAbsolutePath] && !explicitResourcePath)
                {
                  BOOL isLocalized = [localized isKindOfClass: [NSArray class]]
                                     && [localized containsObject: entry];
                  NSString *base
                      = isLocalized
                            ? [language
                                  stringByAppendingPathExtension: @"lproj"]
                            : @"Resources";
                  NSString *candidate =
                      [base stringByAppendingPathComponent: file];
                  if ([[NSFileManager defaultManager]
                          fileExistsAtPath:
                              [root stringByAppendingPathComponent: candidate]]
                      || ![[NSFileManager defaultManager]
                          fileExistsAtPath:
                              [root stringByAppendingPathComponent: file]])
                    file = [candidate stringByStandardizingPath];
                }
              [resolved addObject: file];
            }
        }
        [normalized setObject: resolved forKey: key];
      }
  }
  id names = [normalized objectForKey: @"SUBPROJECTS"];
  if ([names isKindOfClass: [NSArray class]])
    {
      NSMutableArray *paths = [NSMutableArray array];
      NSEnumerator *enumerator = [names objectEnumerator];
      NSString *name;
      while ((name = [enumerator nextObject]) != nil)
        {
          if (![name isKindOfClass: [NSString class]] || ![name length])
            return nil;
          NSString *extension = [name pathExtension];
          [paths
              addObject: ([extension isEqual: @"subproj"] ||
                         [extension isEqual: @"pcproj"])
                            ? name
                            : [name
                                  stringByAppendingPathExtension: @"subproj"]];
        }
      [normalized setObject: paths forKey: @"SUBPROJECTS"];
    }
  return normalized;
}

+ (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
{
  if (![projectDict isKindOfClass: [NSDictionary class]])
    return nil;
  NSString *projectName = [projectDict objectForKey: @"PROJECT_NAME"];
  NSString *projectType = [projectDict objectForKey: @"PROJECT_TYPE"];
  BOOL makeOnly = [projectType isEqual: @"Aggregate"] ||
                  [projectType isEqual: @"ResourceSet"];
  NSDictionary *productTypes = [NSDictionary
      dictionaryWithObjectsAndKeys: @"application", @"Application", @"tool",
                                   @"Tool", @"library.dynamic", @"Library",
                                   @"library.static", @"StaticLibrary",
                                   @"framework", @"Framework", @"bundle",
                                   @"Bundle", nil];
  if (![projectName isKindOfClass: [NSString class]] || ![projectName length]
      || ![projectType isKindOfClass: [NSString class]]
      || (!makeOnly && ![productTypes objectForKey: projectType]))
    return nil;
  NSArray *fileKeys = [NSArray
      arrayWithObjects: @"CLASS_FILES", @"OTHER_SOURCES", @"HEADER_FILES",
                       @"PUBLIC_HEADERS", @"IMAGES", @"INTERFACES",
                       @"LOCALIZED_RESOURCES", @"OTHER_RESOURCES",
                       @"SUPPORTING_FILES", @"DOCU_FILES", @"FRAMEWORKS",
                       @"LIBRARIES", @"SEARCH_HEADER_DIRS", @"SEARCH_LIB_DIRS",
                       @"SUBPROJECTS", @"OTHER_FILES", @"NON_PROJECT_FILES",
                       nil];
  {
    NSEnumerator *keyEnumerator = [fileKeys objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        id values = [projectDict objectForKey: key];
        if (values && ![values isKindOfClass: [NSArray class]])
          return nil;
        {
          NSEnumerator *valueEnumerator = [values objectEnumerator];
          id value;
          while ((value = [valueEnumerator nextObject]) != nil)
            if (![value isKindOfClass: [NSString class]] || ![value length])
              return nil;
        }
      }
  }
  {
    NSEnumerator *keyEnumerator = [[NSArray
        arrayWithObjects: @"COMPILEROPTIONS", @"CPPOPTIONS",
                         @"OBJC_COMPILEROPTIONS", @"LINKEROPTIONS",
                         @"BUNDLE_IDENTIFIER", nil] objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        id value = [projectDict objectForKey: key];
        if (value && ![value isKindOfClass: [NSString class]])
          return nil;
      }
  }
  PBXNativeTarget *target = nil;
  PBXGroup *mainGroup = nil;
  PBXGroup *productsGroup = nil;
  PBXFileReference *productReference = nil;
  NSMutableArray *children = nil;
  NSMutableArray *productChildren = nil;
  NSMutableArray *buildPhases = nil;
  PBXSourcesBuildPhase *sourcesPhase = nil;
  PBXResourcesBuildPhase *resourcesPhase = nil;
  PBXFrameworksBuildPhase *frameworksPhase = nil;
  NSString *productPath = nil;

  // Create project structure
  PBXProject *project = [[PBXProject alloc] init];
  [project setProjectDirPath: @""];
  [project setProjectRoot: @""];
  [project setCompatibilityVersion: @"Xcode 15.0"];
  [project setDevelopmentRegion: @"en"];
  [project
      setKnownRegions: [NSMutableArray arrayWithObjects: @"en", @"Base", nil]];
  [project setBuildConfigurationList: YCodeConfigurationList (projectName)];

  // Create main group
  mainGroup = [[PBXGroup alloc] init];
  [mainGroup setName: projectName];
  [mainGroup setSourceTree: @"<group>"];
  [project setMainGroup: mainGroup];

  PBXTarget *projectTarget
      = makeOnly ? (PBXTarget *)AUTORELEASE ([PBXAggregateTarget new])
                 : AUTORELEASE ([PBXNativeTarget new]);
  [projectTarget setName: projectName];
  [projectTarget setProductName: projectName];
  [projectTarget
      setBuildConfigurationList: YCodeConfigurationList (projectName)];
  [projectTarget setDependencies: [NSMutableArray array]];
  [project setTargets: [NSMutableArray arrayWithObject: projectTarget]];
  children = [NSMutableArray array];
  [mainGroup setChildren: children];
  if (!makeOnly)
    {
      productsGroup = [[PBXGroup alloc] init];
      [productsGroup setName: @"Products"];
      [productsGroup setSourceTree: @"<group>"];
      [project setProductRefGroup: productsGroup];
      target = (PBXNativeTarget *)projectTarget;

      [target setProductType: [@"com.apple.product-type."
                                 stringByAppendingString:
                                     [productTypes objectForKey: projectType]]];

      [target setBuildRules: [NSMutableArray array]];

      productPath = [NSString stringWithFormat: @"%@.app", projectName];
      NSString *productFileType = @"wrapper.application";
      if ([projectType isEqual: @"Tool"])
        {
          productPath = projectName;
          productFileType = @"compiled.mach-o.executable";
        }
      else if ([projectType isEqual: @"Framework"] ||
               [projectType isEqual: @"Bundle"])
        {
          NSString *extension = [projectType lowercaseString];
          productPath = [projectName stringByAppendingPathExtension: extension];
          productFileType = [@"wrapper." stringByAppendingString: extension];
        }
      else if ([projectType isEqual: @"Library"] ||
               [projectType isEqual: @"StaticLibrary"])
        {
          BOOL isStatic = [projectType isEqual: @"StaticLibrary"];
          productPath = [NSString stringWithFormat: @"lib%@.%@", projectName,
                                                   isStatic ? @"a" : @"dylib"];
          productFileType
              = isStatic ? @"archive.ar" : @"compiled.mach-o.dylib";
        }
      productReference = YCodeFileReference (productPath);
      [productReference setExplicitFileType: productFileType];
      [productReference setSourceTree: @"BUILT_PRODUCTS_DIR"];
      [target setProductReference: productReference];

      sourcesPhase = (PBXSourcesBuildPhase *)YCodeBuildPhase (
          [PBXSourcesBuildPhase class], [NSMutableArray array], target,
          @"Sources");
      resourcesPhase = (PBXResourcesBuildPhase *)YCodeBuildPhase (
          [PBXResourcesBuildPhase class], [NSMutableArray array], target,
          @"Resources");
      frameworksPhase = (PBXFrameworksBuildPhase *)YCodeBuildPhase (
          [PBXFrameworksBuildPhase class], [NSMutableArray array], target,
          @"Frameworks");
      buildPhases = [NSMutableArray
          arrayWithObjects: sourcesPhase, resourcesPhase, frameworksPhase, nil];
      [target setBuildPhases: buildPhases];

      [children addObject: productsGroup];
      productChildren = [NSMutableArray arrayWithObject: productReference];
      [productsGroup setChildren: productChildren];

      PBXBuildPhase *headersPhase
          = YCodeBuildPhase ([PBXHeadersBuildPhase class],
                             [NSMutableArray array], target, @"Headers");
      [buildPhases addObject: headersPhase];
    }
  NSMutableDictionary *references = [NSMutableDictionary dictionary];
  NSArray *categories = [NSArray
      arrayWithObjects: [NSArray arrayWithObjects: @"Sources", @"CLASS_FILES",
                                                 @"OTHER_SOURCES", nil],
                       [NSArray arrayWithObjects: @"Headers", @"HEADER_FILES",
                                                 @"PUBLIC_HEADERS", nil],
                       [NSArray arrayWithObjects: @"Resources", @"IMAGES",
                                                 @"INTERFACES",
                                                 @"LOCALIZED_RESOURCES",
                                                 @"OTHER_RESOURCES", nil],
                       [NSArray arrayWithObjects: @"Supporting Files",
                                                 @"SUPPORTING_FILES",
                                                 @"DOCU_FILES", @"OTHER_FILES",
                                                 @"NON_PROJECT_FILES", nil],
                       [NSArray arrayWithObjects: @"Subprojects",
                                                 @"SUBPROJECTS", nil],
                       [NSArray
                           arrayWithObjects: @"Frameworks", @"FRAMEWORKS", nil],
                       nil];
  NSArray *phases
      = makeOnly
            ? nil
            : [NSArray arrayWithObjects: sourcesPhase, [buildPhases lastObject],
                                        resourcesPhase, [NSNull null],
                                        [NSNull null], frameworksPhase, nil];
  NSUInteger categoryIndex = 0;
  {
    NSEnumerator *categoryEnumerator = [categories objectEnumerator];
    NSArray *category;
    while ((category = [categoryEnumerator nextObject]) != nil)
      {
        PBXGroup *group = AUTORELEASE ([[PBXGroup alloc] init]);
        [group setName: [category objectAtIndex: 0]];
        [group setSourceTree: @"<group>"];
        [group setChildren: [NSMutableArray array]];
        id phase = [phases objectAtIndex: categoryIndex++];
        NSUInteger index;
        for (index = 1; index < [category count]; index++)
          {
            NSString *key = [category objectAtIndex: index];
            {
              NSEnumerator *entryEnumerator =
                  [[projectDict objectForKey: key] objectEnumerator];
              NSString *entry;
              while ((entry = [entryEnumerator nextObject]) != nil)
                {
                  NSString *file = entry;
                  if ([key isEqual: @"FRAMEWORKS"]
                      && ![[file pathExtension] length])
                    file = [file stringByAppendingPathExtension: @"framework"];
                  PBXFileReference *reference = [references objectForKey: file];
                  if (!reference)
                    {
                      reference = YCodeFileReference (file);
                      if ([key isEqual: @"FRAMEWORKS"] &&
                          [[entry lastPathComponent] isEqual: entry])
                        {
                          [reference
                              setPath:
                                  [@"System/Library/Frameworks"
                                      stringByAppendingPathComponent: file]];
                          [reference setSourceTree: @"SDKROOT"];
                        }
                      [references setObject: reference forKey: file];
                      [[group children] addObject: reference];
                    }
                  if (phase && phase != [NSNull null])
                    {
                      PBXBuildFile *buildFile = nil;
                      {
                        NSEnumerator *existingEnumerator =
                            [[(PBXBuildPhase *)phase files] objectEnumerator];
                        PBXBuildFile *existing;
                        while ((existing = [existingEnumerator nextObject])
                               != nil)
                          if ([existing fileRef] == reference)
                            buildFile = existing;
                      }
                      if (!buildFile)
                        {
                          buildFile = YCodeBuildFile (reference);
                          [[(PBXBuildPhase *)phase files] addObject: buildFile];
                        }
                      if ([key isEqual: @"PUBLIC_HEADERS"])
                        [buildFile
                            setSettings:
                                [NSMutableDictionary
                                    dictionaryWithObject:
                                        [NSArray arrayWithObject: @"Public"]
                                                  forKey: @"ATTRIBUTES"]];
                    }
                }
            }
          }
        if ([[group children] count])
          [children addObject: group];
      }
  }
  {
    NSEnumerator *configurationEnumerator = [[[target buildConfigurationList]
        buildConfigurations] objectEnumerator];
    XCBuildConfiguration *configuration;
    while ((configuration = [configurationEnumerator nextObject]) != nil)
      {
        NSMutableDictionary *settings = [configuration buildSettings];
        NSDictionary *mapping = [NSDictionary
            dictionaryWithObjectsAndKeys: @"HEADER_SEARCH_PATHS",
                                         @"SEARCH_HEADER_DIRS",
                                         @"LIBRARY_SEARCH_PATHS",
                                         @"SEARCH_LIB_DIRS",
                                         @"PRODUCT_BUNDLE_IDENTIFIER",
                                         @"BUNDLE_IDENTIFIER", nil];
        {
          NSEnumerator *keyEnumerator = [mapping keyEnumerator];
          NSString *key;
          while ((key = [keyEnumerator nextObject]) != nil)
            {
              id value = [projectDict objectForKey: key];
              if (([value isKindOfClass: [NSArray class]] && [value count] > 0)
                  || ([value isKindOfClass: [NSString class]] &&
                      [value length] > 0))
                [settings setObject: value forKey: [mapping objectForKey: key]];
            }
        }
        NSMutableArray *cflags = [NSMutableArray array];
        {
          NSEnumerator *keyEnumerator = [[NSArray
              arrayWithObjects: @"CPPOPTIONS", @"COMPILEROPTIONS",
                               @"OBJC_COMPILEROPTIONS", nil] objectEnumerator];
          NSString *key;
          while ((key = [keyEnumerator nextObject]) != nil)
            if ([[projectDict objectForKey: key] length])
              [cflags addObject: [projectDict objectForKey: key]];
        }
        if ([cflags count])
          [settings setObject: [cflags componentsJoinedByString: @" "]
                       forKey: @"OTHER_CFLAGS"];
        NSMutableArray *ldflags = [NSMutableArray array];
        if ([[projectDict objectForKey: @"LINKEROPTIONS"] length])
          [ldflags addObject: [projectDict objectForKey: @"LINKEROPTIONS"]];
        {
          NSEnumerator *libraryEnumerator =
              [[projectDict objectForKey: @"LIBRARIES"] objectEnumerator];
          NSString *library;
          while ((library = [libraryEnumerator nextObject]) != nil)
            [ldflags addObject: [library hasPrefix: @"-l"]
                                   ? library
                                   : [@"-l" stringByAppendingString: library]];
        }
        if ([ldflags count])
          [settings setObject: [ldflags componentsJoinedByString: @" "]
                       forKey: @"OTHER_LDFLAGS"];
        {
          NSEnumerator *fileEnumerator = [[projectDict
              objectForKey: @"SUPPORTING_FILES"] objectEnumerator];
          NSString *file;
          while ((file = [fileEnumerator nextObject]) != nil)
            if ([file hasSuffix: @"Info.plist"] ||
                [[file lastPathComponent] isEqual: @"Info.plist"])
              [settings setObject: file forKey: @"INFOPLIST_FILE"];
        }
      }
  }

  PBXContainer *container = [[PBXContainer alloc] initWithRootObject: project];
  [project setContainer: container];

  RELEASE (project);
  RELEASE (mainGroup);
  RELEASE (productsGroup);

  return AUTORELEASE (container);
}

@end
