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

#import "YCodeProjectPersistence.h"
#import "YCodeGNUstep.h"
#import "YCodeBuildSystem.h"
#import "YCodeProjectCenterImporter.h"
#import <XCode/XCode.h>

NSString *
YCodeProjectPackagePathForPath (NSString *path)
{
  if (path == nil || [path length] == 0)
    {
      return nil;
    }

  if ([[path pathExtension] isEqualToString: @"pbxproj"])
    {
      return [path stringByDeletingLastPathComponent];
    }

  if ([[path pathExtension] isEqualToString: @"pcproj"])
    {
      return [[path stringByDeletingPathExtension]
          stringByAppendingPathExtension: @"xcodeproj"];
    }

  if ([[path pathExtension] isEqualToString: @"xcodeproj"])
    {
      return path;
    }

  return [path stringByAppendingPathExtension: @"xcodeproj"];
}

void
YCodeAppendProjectFile (NSMutableDictionary *dictionary, NSString *key,
                        NSString *file)
{
  NSMutableArray *files = [dictionary objectForKey: key];
  if ([file length] && ![files containsObject: file])
    [files addObject: file];
}

BOOL
YCodeProjectSaveError (NSError **error, NSString *message)
{
  if (error)
    *error = [NSError
        errorWithDomain: NSCocoaErrorDomain
                   code: NSFileWriteUnknownError
               userInfo: [NSDictionary
                            dictionaryWithObject: message
                                          forKey: NSLocalizedDescriptionKey]];
  return NO;
}

static NSArray *
YCodeProjectCenterFiles (NSDictionary *metadata, NSString *key)
{
  id files = [metadata objectForKey: key];
  if ([files isKindOfClass: [NSString class]])
    return [files length] ? [NSArray arrayWithObject: files] : [NSArray array];
  return files;
}

static void
YCodeAddMembership (NSMutableDictionary *result, NSString *key,
                    NSString *value)
{
  NSArray *files = YCodeProjectCenterFiles (result, key);
  [result setObject: files ? [NSMutableArray arrayWithArray: files]
                          : [NSMutableArray array]
             forKey: key];
  YCodeAppendProjectFile (result, key, value);
}

static NSString *
YCodeMembershipKey (NSString *file, BOOL resourceSet)
{
  NSString *extension = [[file pathExtension] lowercaseString];
  if ([extension isEqual: @"subproj"] || [extension isEqual: @"pcproj"])
    return @"SUBPROJECTS";
  if ([extension isEqual: @"m"] || [extension isEqual: @"mm"])
    return @"CLASS_FILES";
  if ([[NSArray arrayWithObjects: @"c", @"cc", @"cpp", @"cxx", @"cp", @"c++",
                                 nil] containsObject: extension])
    return @"OTHER_SOURCES";
  if ([[NSArray arrayWithObjects: @"h", @"hpp", @"hh", nil]
          containsObject: extension])
    return @"HEADER_FILES";
  if ([[NSArray arrayWithObjects: @"gorm", @"xib", @"nib", @"gsmarkup", nil]
          containsObject: extension])
    return @"INTERFACES";
  /* Some image backends advertise text and source file extensions. */
  if ([[NSArray arrayWithObjects: @"png", @"tiff", @"tif", @"gif", @"jpg",
                                 @"jpeg", @"bmp", @"svg", @"icns", @"ico",
                                 @"webp", @"xpm", nil]
          containsObject: extension])
    return @"IMAGES";
  if ([extension isEqual: @"framework"])
    return @"FRAMEWORKS";
  if (resourceSet || [file hasPrefix: @"Resources/"] ||
      [extension isEqual: @"plist"] || [extension isEqual: @"strings"])
    return @"OTHER_RESOURCES";
  return @"SUPPORTING_FILES";
}

/* Only the delimited file lists in Ycode templates belong to the editor.
 * Never interpolate make syntax from a project or a dropped filename. */
NSString *
YCodeMembershipBlock (NSDictionary *normalized, BOOL legacy)
{
  NSString *name = [normalized objectForKey: @"PROJECT_NAME"];
  NSCharacterSet *unsafe = [[NSCharacterSet
      characterSetWithCharactersInString:
          @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_./+-"]
      invertedSet];
  if (![name length] ||
      [name rangeOfCharacterFromSet: unsafe].location != NSNotFound)
    return nil;
  NSMutableDictionary *lists = [NSMutableDictionary dictionary];
  NSArray *keys = [NSArray
      arrayWithObjects: @"CLASS_FILES", @"OTHER_SOURCES", @"HEADER_FILES",
                       @"IMAGES", @"INTERFACES", @"OTHER_RESOURCES",
                       @"LOCALIZED_RESOURCES", @"SUBPROJECTS", nil];
  NSEnumerator *enumerator = [keys objectEnumerator];
  NSString *key;
  while ((key = [enumerator nextObject]) != nil)
    {
      NSString *sourceKey = key;
      if ([key isEqual: @"HEADER_FILES"] &&
          [normalized objectForKey: @"YCodeManagedSettings"] &&
          [[NSArray
              arrayWithObjects: @"Library", @"StaticLibrary", @"Framework", nil]
              containsObject: [normalized objectForKey: @"PROJECT_TYPE"]])
        sourceKey = @"PUBLIC_HEADERS";
      NSEnumerator *files =
          [[normalized objectForKey: sourceKey] objectEnumerator];
      NSString *file;
      while ((file = [files nextObject]) != nil)
        {
          if ([file rangeOfCharacterFromSet: unsafe].location != NSNotFound)
            return nil;
          NSString *variable = @"RESOURCE_FILES";
          if ([normalized objectForKey: @"YCodeLocalizedLists"] &&
              [[normalized objectForKey: @"LOCALIZED_RESOURCES"]
                  containsObject: file])
            {
              if (![key isEqual: @"LOCALIZED_RESOURCES"])
                continue;
              variable = @"LOCALIZED_RESOURCE_FILES";
              if ([[file pathComponents] count] > 1 &&
                  [[[file pathComponents] firstObject] hasSuffix: @".lproj"])
                file = [file substringFromIndex: [[[file pathComponents]
                                                    firstObject] length]
                                                + 1];
            }
          else if ([key isEqual: @"CLASS_FILES"])
            variable = [[file pathExtension] isEqual: @"mm"] ? @"OBJCC_FILES"
                                                            : @"OBJC_FILES";
          else if ([key isEqual: @"OTHER_SOURCES"])
            variable =
                [[file pathExtension] isEqual: @"c"] ? @"C_FILES" : @"CC_FILES";
          else if ([key isEqual: @"HEADER_FILES"] ||
                   [key isEqual: @"SUBPROJECTS"])
            variable = key;
          if (![lists objectForKey: variable])
            [lists setObject: [NSMutableArray array] forKey: variable];
          YCodeAppendProjectFile (lists, variable, file);
        }
    }
  NSMutableString *block =
      [NSMutableString stringWithString: @"# Begin Ycode project files\n"];
  enumerator = [[[lists allKeys] sortedArrayUsingSelector: @selector (compare:)]
      objectEnumerator];
  while ((key = [enumerator nextObject]) != nil)
    {
      NSString *prefix = [key isEqual: @"SUBPROJECTS"]
                             ? @""
                             : [name stringByAppendingString: @"_"];
      [block appendFormat: @"%@%@ = %@\n", prefix, key,
                          [[lists objectForKey: key]
                              componentsJoinedByString: @" "]];
    }
  NSDictionary *links = [normalized objectForKey: @"YCodeDependencies"];
  if ([links count]
      && (legacy
          || ![[normalized objectForKey: @"PROJECT_TYPE"]
              isEqual: @"Aggregate"]))
    [block appendString: @"override GNUSTEP_USE_PARALLEL_AGGREGATE = no\n"];
  else if ([links count])
    {
      /* GNUstep's parallel-subdirectories.make delegates these targets
         to a recursive make. Keep install/uninstall in GNUstep's serial order. */
      [block
          appendString:
              @"override GNUSTEP_USE_PARALLEL_AGGREGATE = yes\nifeq ($(_GNUSTEP_MAKE_PARALLEL),yes)\n"];
      NSEnumerator *children =
          [[normalized objectForKey: @"SUBPROJECTS"] objectEnumerator];
      NSString *child;
      while ((child = [children nextObject]))
        {
          [block
              appendFormat:
                  @".PHONY: %@.ycode-complete\ninternal-master-subdirectories-all: %@.ycode-complete\n%@.ycode-complete: %@.all.subdirectories\n\t@echo 'Ycode built %@'\n",
                  child, child, child, child, child];
          NSEnumerator *deps = [[links objectForKey: child] objectEnumerator];
          NSString *dep;
          while ((dep = [deps nextObject]))
            {
              if (![[normalized objectForKey: @"SUBPROJECTS"]
                      containsObject: dep])
                return nil;
              [block
                  appendFormat:
                      @"%@.all.subdirectories: %@.all.subdirectories\n%@.check.subdirectories: %@.check.subdirectories\n",
                      child, dep, child, dep];
            }
        }
      [block appendString: @"endif\n"];
    }
  [block appendString: @"# End Ycode project files\n"];
  return block;
}

NSString *
YCodeMakeMembership (NSDictionary *normalized)
{
  return YCodeMembershipBlock (normalized, NO);
}

@interface YCodeProject (Persistence)
- (BOOL) loadProjectCenterProjectAtPath: (NSString *)path;
@end

@implementation YCodeProjectPersistence

- (id) initWithOwner: (YCodeProject *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

/* Store portable paths when the executable belongs to this project. */
- (NSString *) relativeSettingsExecutable: (NSString *)path
{
  NSString *root = [[[_owner projectDirectoryPath] stringByStandardizingPath]
      stringByAppendingString: @"/"];
  path = [path stringByStandardizingPath];
  return [path hasPrefix: root] ? [path substringFromIndex: [root length]]
                               : path;
}

- (NSString *) settingsExecutablePath
{
  id configured = [[_owner settings] objectForKey: @"Executable"];
  if ([configured isKindOfClass: [NSString class]] && [configured length])
    return configured;
  NSString *executable = [[_owner buildSystem] findExecutable];
  if (executable)
    return [self relativeSettingsExecutable: executable];

  if (![_owner isDirectoryProject])
    {
      NSEnumerator *targets = [[[_owner project] targets] objectEnumerator];
      PBXNativeTarget *target;
      NSString *selection = [[_owner buildSystem] targetName];
      if ([selection length] && [_owner isProjectCenterProject] &&
          [[_owner buildTargetNames] containsObject: selection])
        selection = nil;
      NSMutableArray *products = [NSMutableArray array];
      while ((target = [targets nextObject]) != nil)
        {
          if (![target isKindOfClass: [PBXNativeTarget class]]
              || ([selection length] && ![[target name] isEqual: selection]))
            continue;
          NSString *product = [[target productReference] path];
          if (![product length])
            continue;
          if ([[target productType]
                  isEqual: @"com.apple.product-type.application"])
            [products
                addObject: [product stringByAppendingPathComponent:
                                       [[product lastPathComponent]
                                           stringByDeletingPathExtension]]];
          else if ([[target productType]
                       isEqual: @"com.apple.product-type.tool"])
            [products
                addObject: [@"obj" stringByAppendingPathComponent: product]];
        }
      return [products count] == 1 ? [products objectAtIndex: 0] : nil;
    }

  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [_owner projectDirectoryPath];
  NSDirectoryEnumerator *enumerator = [manager enumeratorAtPath: root];
  NSMutableArray *applications = [NSMutableArray array];
  NSMutableArray *tools = [NSMutableArray array];
  NSString *relative;
  while ((relative = [enumerator nextObject]) != nil)
    {
      NSString *path = [root stringByAppendingPathComponent: relative];
      NSDictionary *attributes = [manager attributesOfItemAtPath: path
                                                           error: NULL];
      if ([[relative lastPathComponent] hasPrefix: @"."] ||
          [[attributes objectForKey: NSFileType]
              isEqual: NSFileTypeSymbolicLink])
        {
          if ([[attributes objectForKey: NSFileType]
                  isEqual: NSFileTypeDirectory])
            [enumerator skipDescendents];
          continue;
        }
      if ([[[relative pathExtension] lowercaseString] isEqual: @"app"])
        {
          [enumerator skipDescendents];
          executable = [[NSBundle bundleWithPath: path] executablePath];
          if (![manager isExecutableFileAtPath: executable])
            {
              NSString *name =
                  [[relative lastPathComponent] stringByDeletingPathExtension];
              executable = [path stringByAppendingPathComponent: name];
              if (![manager isExecutableFileAtPath: executable])
                executable =
                    [[path stringByAppendingPathComponent: @"Contents/MacOS"]
                        stringByAppendingPathComponent: name];
            }
          if ([manager isExecutableFileAtPath: executable])
            [applications
                addObject: [self relativeSettingsExecutable: executable]];
        }
      else if ([[attributes objectForKey: NSFileType] isEqual: NSFileTypeRegular]
               && ![[relative pathExtension] length]
               && ([[relative pathComponents] containsObject: @"obj"] ||
                   [[relative pathComponents] containsObject: @"build"])
               && [manager isExecutableFileAtPath: path])
        {
          [tools addObject: relative];
        }
    }
  if ([applications count] == 1)
    return [applications objectAtIndex: 0];
  return [applications count] == 0 && [tools count] == 1
             ? [tools objectAtIndex: 0]
             : nil;
}

- (BOOL) createBuildtoolConfiguration: (NSError **)error
{
  NSString *path = [[_owner projectDirectoryPath]
      stringByAppendingPathComponent: @"buildtool.plist"];
  if (![[_owner projectPath] length] ||
      [[NSFileManager defaultManager] fileExistsAtPath: path])
    {
      if (error)
        *error = [NSError
            errorWithDomain: NSCocoaErrorDomain
                       code: NSFileWriteUnknownError
                   userInfo:
                       [NSDictionary
                           dictionaryWithObject:
                               @"Open a saved project without an existing buildtool.plist before creating a configuration."
                                         forKey: NSLocalizedDescriptionKey]];
      return NO;
    }
  return [@"{\n}\n" writeToFile: path
                     atomically: YES
                       encoding: NSUTF8StringEncoding
                          error: error];
}

- (BOOL) canCreateSettingsFile
{
  return ([_owner isDirectoryProject] || [_owner isProjectCenterProject]) &&
         [[_owner projectPath] length] > 0
         && ![[NSFileManager defaultManager]
             fileExistsAtPath:
                 [[_owner projectDirectoryPath]
                     stringByAppendingPathComponent: @".ycode.plist"]];
}

- (BOOL) saveSettingsFile: (NSError **)error
{
  NSMutableDictionary *settings =
      [NSMutableDictionary dictionaryWithDictionary: [_owner settings]];
  [settings removeObjectForKey: @"ProjectCenterMetadata"];
  NSString *executable = [self settingsExecutablePath];
  if ([executable length])
    [settings setObject: executable forKey: @"Executable"];
  if (![settings objectForKey: @"CleanTarget"])
    [settings setObject: @"clean" forKey: @"CleanTarget"];
  if (![settings objectForKey: @"TestTarget"])
    {
      BOOL gnumake = [[NSFileManager defaultManager]
          fileExistsAtPath: [[_owner projectDirectoryPath]
                               stringByAppendingPathComponent: @"GNUmakefile"]];
      [settings setObject: gnumake ? @"check" : @"test" forKey: @"TestTarget"];
    }
  NSData *data = [NSPropertyListSerialization
      dataWithPropertyList: settings
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: error];
  if (!data
      || ![data writeToFile: [[_owner projectDirectoryPath]
                                stringByAppendingPathComponent: @".ycode.plist"]
                    options: NSDataWritingAtomic
                      error: error])
    return NO;
  [[_owner settings] addEntriesFromDictionary: settings];
  return YES;
}

- (BOOL) createSettingsFile: (NSError **)error
{
  if (![self canCreateSettingsFile])
    {
      if (error)
        *error = [NSError
            errorWithDomain: NSCocoaErrorDomain
                       code: NSFileWriteUnknownError
                   userInfo:
                       [NSDictionary
                           dictionaryWithObject:
                               @"Settings can only be created for a directory or ProjectCenter project without an existing .ycode.plist."
                                         forKey: NSLocalizedDescriptionKey]];
      return NO;
    }
  return [self saveSettingsFile: error];
}

/* Retain original spellings, order, overlapping categories and singleton
 * fields. Rebuilding the dictionary from PBX phases would lose these. */
- (NSDictionary *) projectCenterMembership: (NSDictionary *)original
                               normalized: (NSDictionary *)normalized
{
  NSMutableDictionary *result =
      [NSMutableDictionary dictionaryWithDictionary: original];
  NSMutableArray *paths = [NSMutableArray array];
  NSEnumerator *entries = [[_owner projectFileEntries] objectEnumerator];
  NSDictionary *entry;
  while ((entry = [entries nextObject]) != nil)
    {
      PBXFileReference *file = [entry objectForKey: @"file"];
      if (![[file sourceTree] isEqual: @"BUILT_PRODUCTS_DIR"])
        [paths addObject: [file path]];
    }
  NSSet *present = [NSSet setWithArray: paths];
  NSMutableSet *known = [NSMutableSet set];
  NSArray *keys = [NSArray
      arrayWithObjects: @"CLASS_FILES", @"OTHER_SOURCES", @"HEADER_FILES",
                       @"PUBLIC_HEADERS", @"IMAGES", @"INTERFACES",
                       @"LOCALIZED_RESOURCES", @"OTHER_RESOURCES",
                       @"SUPPORTING_FILES", @"DOCU_FILES", @"OTHER_FILES",
                       @"NON_PROJECT_FILES", @"FRAMEWORKS", @"SUBPROJECTS",
                       nil];
  NSEnumerator *enumerator = [keys objectEnumerator];
  NSString *key;
  while ((key = [enumerator nextObject]) != nil)
    {
      NSArray *files = YCodeProjectCenterFiles (original, key);
      NSArray *resolved = [normalized objectForKey: key];
      NSMutableArray *kept = [NSMutableArray array];
      NSUInteger index;
      for (index = 0; index < [files count]; index++)
        {
          NSString *path = [resolved objectAtIndex: index];
          if ([key isEqual: @"FRAMEWORKS"])
            {
              if (![[path pathExtension] length])
                path = [path stringByAppendingPathExtension: @"framework"];
              if ([[path lastPathComponent] isEqual: path])
                path = [@"System/Library/Frameworks"
                    stringByAppendingPathComponent: path];
            }
          [known addObject: path];
          if ([present containsObject: path])
            [kept addObject: [files objectAtIndex: index]];
        }
      if ([kept count] != [files count])
        [result setObject: kept forKey: key];
    }
  NSString *language = [normalized objectForKey: @"LANGUAGE"];
  if (![language isKindOfClass: [NSString class]] || ![language length])
    language = @"English";
  NSString *prefix = [language stringByAppendingString: @".lproj/"];
  enumerator = [paths objectEnumerator];
  NSString *path;
  while ((path = [enumerator nextObject]) != nil)
    {
      if ([known containsObject: path])
        continue;
      BOOL localized = [path hasPrefix: prefix];
      key = YCodeMembershipKey (path,
                                localized ||
                                    [[normalized objectForKey: @"PROJECT_TYPE"]
                                        isEqual: @"ResourceSet"]);
      NSString *value = path;
      if ([[path pathExtension] isEqual: @"subproj"])
        value = [path stringByDeletingPathExtension];
      if ([path hasPrefix: @"Resources/"]
          && ([key isEqual: @"OTHER_RESOURCES"] || [key isEqual: @"IMAGES"] ||
              [key isEqual: @"INTERFACES"]))
        value = [path substringFromIndex: [@"Resources/" length]];
      if (localized
          && ([key isEqual: @"IMAGES"] || [key isEqual: @"INTERFACES"] ||
              [key isEqual: @"OTHER_RESOURCES"]))
        {
          value = [path substringFromIndex: [prefix length]];
          YCodeAddMembership (result, @"LOCALIZED_RESOURCES", value);
        }
      YCodeAddMembership (result, key, value);
    }
  return result;
}

- (BOOL) saveProjectCenterOrder: (NSArray *)order
                         links: (NSDictionary *)links
                         error: (NSError **)error
{
  NSFileManager *manager = [NSFileManager defaultManager];
  BOOL directory = NO;
  if (![manager fileExistsAtPath: [_owner projectPath] isDirectory: &directory])
    return YCodeProjectSaveError (
        error,
        @"The ProjectCenter project has moved or been deleted. Restore it before saving.");
  NSString *file = directory
                       ? [[_owner projectPath]
                             stringByAppendingPathComponent: @"PC.project"]
                       : [_owner projectPath];
  NSDictionary *original =
      [[_owner settings] objectForKey: @"ProjectCenterMetadata"];
  if (!original
      || ![[NSDictionary dictionaryWithContentsOfFile: file] isEqual: original])
    return YCodeProjectSaveError (
        error,
        @"The ProjectCenter file changed on disk or cannot be read. Review the external changes and reopen the project before saving.");
  NSDictionary *normalized = [YCodeProjectCenterImporter
      normalizedProjectCenterProject: original
                            fromPath: [_owner projectPath]];
  NSMutableDictionary *output = [NSMutableDictionary
      dictionaryWithDictionary: [self projectCenterMembership: original
                                                  normalized: normalized]];
  NSArray *paths = [[YCodeProjectCenterImporter
      normalizedProjectCenterProject: output
                            fromPath: [_owner projectPath]]
      objectForKey: @"SUBPROJECTS"];
  if (order)
    {
      if ([paths count] != [order count]
          || ![[NSSet setWithArray: paths] isEqual: [NSSet setWithArray: order]])
        return YCodeProjectSaveError (
            error, @"Subproject membership changed. Reload the graph.");
      NSArray *names = YCodeProjectCenterFiles (output, @"SUBPROJECTS");
      NSMutableArray *sorted = [NSMutableArray array];
      NSEnumerator *items = [order objectEnumerator];
      NSString *item;
      while ((item = [items nextObject]))
        [sorted addObject: [names objectAtIndex: [paths indexOfObject: item]]];
      [output setObject: sorted forKey: @"SUBPROJECTS"];
      paths = order;
    }
  else
    links = [original objectForKey: @"YCodeDependencies"];
  if (links)
    {
      NSMutableDictionary *remaining = [NSMutableDictionary dictionary];
      NSEnumerator *items = [paths objectEnumerator];
      NSString *item;
      while ((item = [items nextObject]))
        {
          NSMutableArray *inputs = [NSMutableArray array];
          NSEnumerator *deps = [[links objectForKey: item] objectEnumerator];
          NSString *dep;
          while ((dep = [deps nextObject]))
            if ([paths containsObject: dep])
              {
                if ([paths indexOfObject: dep] >= [paths indexOfObject: item])
                  return YCodeProjectSaveError (
                      error, @"A prerequisite must precede its consumer.");
                [inputs addObject: dep];
              }
          if ([inputs count])
            [remaining setObject: inputs forKey: item];
        }
      if ([remaining count])
        [output setObject: remaining forKey: @"YCodeDependencies"];
      else
        [output removeObjectForKey: @"YCodeDependencies"];
    }
  if (![output isEqual: original])
    {
      NSString *makePath = [[_owner projectDirectoryPath]
          stringByAppendingPathComponent: @"GNUmakefile"];
      NSString *make = [NSString stringWithContentsOfFile: makePath
                                                 encoding: NSUTF8StringEncoding
                                                    error: NULL];
      BOOL managed
          = make &&
            [make rangeOfString: @"# Begin Ycode project files\n"].location
                != NSNotFound;
      if (order && !managed)
        return YCodeProjectSaveError (
            error,
            @"The GNUmakefile has no Ycode file list. Its build order is managed manually.");
      if (managed)
        {
          NSString *before = YCodeMakeMembership (normalized);
          NSString *after = YCodeMakeMembership ([YCodeProjectCenterImporter
              normalizedProjectCenterProject: output
                                    fromPath: [_owner projectPath]]);
          if (!before || !after)
            return YCodeProjectSaveError (
                error,
                @"The generated GNUmakefile requires simple file paths. Remove spaces and make metacharacters from the added paths or manage the file lists manually.");
          if ([make rangeOfString: before].location == NSNotFound)
            before = YCodeMembershipBlock (normalized, YES);
          if (!before || [make rangeOfString: before].location == NSNotFound)
            return YCodeProjectSaveError (
                error,
                @"The Ycode file list in GNUmakefile was edited. Restore the generated list or remove its markers to manage it manually.");
          NSString *updated =
              [make stringByReplacingOccurrencesOfString: before
                                              withString: after];
          managed = ![updated isEqual: make];
          if (managed
              && ![updated writeToFile: makePath
                            atomically: YES
                              encoding: NSUTF8StringEncoding
                                 error: error])
            return NO;
        }
      if (![output writeToFile: file atomically: YES])
        {
          if (managed
              && ![make writeToFile: makePath
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: NULL])
            return YCodeProjectSaveError (
                error,
                @"Could not write the project or restore GNUmakefile. Check both file lists before building.");
          return YCodeProjectSaveError (
              error,
              @"Could not write the ProjectCenter project. Check the file and directory permissions.");
        }
      [[_owner settings] setObject: output forKey: @"ProjectCenterMetadata"];
    }
  [_owner updateChangeCount: NSChangeCleared];
  return YES;
}

- (NSArray *) subprojectPaths
{
  return [[YCodeProjectCenterImporter
      normalizedProjectCenterProject: [[_owner settings]
                                         objectForKey: @"ProjectCenterMetadata"]
                            fromPath: [_owner projectPath]]
      objectForKey: @"SUBPROJECTS"];
}

- (BOOL) saveSubprojects: (NSArray *)paths
           dependencies: (NSDictionary *)links
                  error: (NSError **)error
{
  if (![_owner isProjectCenterProject] || [_owner isDocumentEdited] ||
      [[_owner buildSystem] isBusy])
    return NO;
  if (![self saveProjectCenterOrder: paths links: links error: error])
    return NO;
  /* Rebuild the navigator from the saved order, preserving the editor tabs. */
  return [_owner loadProjectCenterProjectAtPath: [_owner projectPath]];
}

- (BOOL) saveProjectToPath: (NSString *)path
{
  return [self saveProjectToPath: path error: NULL];
}

- (BOOL) saveProjectToPath: (NSString *)path error: (NSError **)error
{
  if ([_owner isProjectCenterProject] &&
      [[path stringByStandardizingPath]
          isEqual: [[_owner projectPath] stringByStandardizingPath]])
    return [self saveProjectCenterOrder: nil links: nil error: error];
  if ([[path pathExtension] isEqual: @"pcproj"])
    return [_owner exportProjectCenterToPath: path error: error];
  if ([_owner isProjectCenterProject] &&
      [[[[_owner project] targets] lastObject]
          isKindOfClass: [PBXAggregateTarget class]])
    return YCodeProjectSaveError (
        error,
        @"Aggregate and Resource Set projects use GNUstep make. Use Save Project to keep their ProjectCenter format.");
  if ([_owner isDirectoryProject])
    {
      if (![[path stringByStandardizingPath] isEqual: [_owner projectPath]])
        return NO;
      BOOL saved = [self saveSettingsFile: error];
      if (saved)
        [_owner updateChangeCount: NSChangeCleared];
      return saved;
    }
  NSString *projectPath = YCodeProjectPackagePathForPath (path);
  NSString *projectFile = nil;
  BOOL isDirectory = NO;
  BOOL saved = NO;
  BOOL relocatedImport = [_owner isProjectCenterProject]
                         && ![[projectPath stringByDeletingLastPathComponent]
                             isEqual: [_owner projectDirectoryPath]];
  NSString *originalGroupPath = [[[[_owner project] mainGroup] path] copy];
  NSMutableArray *originalSettings = [NSMutableArray array];

  if (![_owner container] || projectPath == nil)
    {
      RELEASE (originalGroupPath);
      return NO;
    }

  if ([[NSFileManager defaultManager] fileExistsAtPath: projectPath
                                           isDirectory: &isDirectory]
      && !isDirectory)
    {
      RELEASE (originalGroupPath);
      return NO;
    }

  if (![[NSFileManager defaultManager] fileExistsAtPath: projectPath])
    {
      if (![[NSFileManager defaultManager] createDirectoryAtPath: projectPath
                                     withIntermediateDirectories: YES
                                                      attributes: nil
                                                           error: nil])
        {
          RELEASE (originalGroupPath);
          return NO;
        }
    }

  @try
    {
      if (relocatedImport)
        {
          NSString *sourceRoot = [_owner projectDirectoryPath];
          [[[_owner project] mainGroup] setPath: sourceRoot];
          {
            NSEnumerator *targetEnumerator =
                [[[_owner project] targets] objectEnumerator];
            PBXNativeTarget *target;
            while ((target = [targetEnumerator nextObject]) != nil)
              {
                {
                  NSEnumerator *configurationEnumerator =
                      [[[target buildConfigurationList] buildConfigurations]
                          objectEnumerator];
                  XCBuildConfiguration *configuration;
                  while ((configuration = [configurationEnumerator nextObject])
                         != nil)
                    {
                      NSMutableDictionary *settings =
                          [configuration buildSettings];
                      [originalSettings
                          addObject: [NSArray arrayWithObjects:
                                                 configuration,
                                                 [NSDictionary
                                                     dictionaryWithDictionary:
                                                         settings],
                                                 nil]];
                      {
                        NSEnumerator *keyEnumerator =
                            [[NSArray arrayWithObjects: @"HEADER_SEARCH_PATHS",
                                                       @"LIBRARY_SEARCH_PATHS",
                                                       nil] objectEnumerator];
                        NSString *key;
                        while ((key = [keyEnumerator nextObject]) != nil)
                          {
                            id paths = [settings objectForKey: key];
                            if (![paths isKindOfClass: [NSArray class]])
                              continue;
                            NSMutableArray *resolved = [NSMutableArray array];
                            {
                              NSEnumerator *entryEnumerator =
                                  [paths objectEnumerator];
                              NSString *entry;
                              while ((entry = [entryEnumerator nextObject])
                                     != nil)
                                [resolved
                                    addObject:
                                        ([entry isAbsolutePath] ||
                                         [entry hasPrefix: @"$"])
                                            ? entry
                                            : [sourceRoot
                                                  stringByAppendingPathComponent:
                                                      entry]];
                            }
                            [settings setObject: resolved forKey: key];
                          }
                      }
                      NSString *info =
                          [settings objectForKey: @"INFOPLIST_FILE"];
                      if ([info length] && ![info isAbsolutePath]
                          && ![info hasPrefix: @"$"])
                        [settings
                            setObject: [sourceRoot
                                          stringByAppendingPathComponent: info]
                               forKey: @"INFOPLIST_FILE"];
                    }
                }
              }
          }
        }
      projectFile =
          [projectPath stringByAppendingPathComponent: @"project.pbxproj"];
      [[_owner container] setParameter: projectPath];
      [[_owner container] setFilename: projectFile];

      if ([_owner project])
        {
          [[_owner project] setContainer: [_owner container]];
        }

      BOOL success = [[_owner container] save];
      saved = success;

      if (success)
        {
          [_owner updateChangeCount: NSChangeCleared];
          [_owner setProjectPath: projectPath];
          [_owner setFileURL: [NSURL fileURLWithPath: projectPath]];
          [_owner setFileType: @"YCodeXcodeProjectType"];
        }

      return success;
    }
  @catch (NSException *exception)
    {
      NSLog (@"Error saving project: %@", [exception reason]);
      return NO;
    }
  @finally
    {
      if (relocatedImport && !saved)
        {
          [[[_owner project] mainGroup] setPath: originalGroupPath];
          {
            NSEnumerator *entryEnumerator =
                [originalSettings objectEnumerator];
            NSArray *entry;
            while ((entry = [entryEnumerator nextObject]) != nil)
              [[entry objectAtIndex: 0]
                  setBuildSettings:
                      [NSMutableDictionary
                          dictionaryWithDictionary: [entry objectAtIndex: 1]]];
          }
        }
      RELEASE (originalGroupPath);
    }
}

@end
