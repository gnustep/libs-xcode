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

#import "YCodeProject.h"
#import "YCodeWorkspace.h"
#import "YCodeProjectSettings.h"
#import "YCodeDependencyEditor.h"
#import "YCodeUMLDiagram.h"
#import "YCodeGNUstep.h"
#import "YCodePreferences.h"
#import "YCodeFileWatcher.h"
#import "YCodeWindowController.h"
#import "YCodeProjectNavigatorController.h"
#import "YCodeEditorController.h"
#import "YCodeBuildSystem.h"
#import <XCode/PBXProject.h>
#import <XCode/PBXContainer.h>
#import <XCode/PBXFileReference.h>
#import <XCode/PBXTarget.h>
#import <XCode/PBXGroup.h>
#import <XCode/PBXFileSystemSynchronizedRootGroup.h>
#import <XCode/PBXBuildFile.h>
#import <XCode/PBXSourcesBuildPhase.h>
#import <XCode/PBXResourcesBuildPhase.h>
#import <XCode/PBXHeadersBuildPhase.h>
#import <XCode/PBXFrameworksBuildPhase.h>
#import <XCode/PBXNativeTarget.h>
#import <XCode/PBXAggregateTarget.h>
#import <XCode/PBXCoder.h>
#import <XCode/XCBuildConfiguration.h>
#import <XCode/XCConfigurationList.h>

/* Resolve group-relative references without depending on the visible outline. */
static NSString *
YCodeReferencePath (id object, NSString *parent, NSString *root)
{
  NSString *path = [object path];
  NSString *tree = [object sourceTree];
  if ([path isAbsolutePath])
    return [path stringByStandardizingPath];
  NSString *base = nil;
  if (![tree length] || [tree isEqual: @"<group>"])
    base = parent;
  else if ([tree isEqual: @"SOURCE_ROOT"])
    base = root;
  if (!base)
    return nil;
  return [path length] ? [[base stringByAppendingPathComponent: path]
                             stringByStandardizingPath]
                       : base;
}

static void
YCodeCollectFileEntries (PBXGroup *group, NSString *parent, NSString *root,
                         NSMutableArray *entries, YCodeProject *listing)
{
  NSString *directory = YCodeReferencePath (group, parent, root);
  {
    NSArray *children = listing ? [listing navigatorChildrenForGroup: group
                                                              atPath: directory]
                                : [group children];
    NSEnumerator *childEnumerator = [children objectEnumerator];
    id child;
    while ((child = [childEnumerator nextObject]) != nil)
      {
        if ([child isKindOfClass: [PBXGroup class]])
          YCodeCollectFileEntries (child, directory, root, entries, listing);
        else if ([child isKindOfClass: [PBXFileReference class]])
          {
            NSMutableDictionary *entry = [NSMutableDictionary
                dictionaryWithObjectsAndKeys: child, @"file", group, @"group",
                                             nil];
            NSString *path = YCodeReferencePath (child, directory, root);
            if (path)
              [entry setObject: path forKey: @"path"];
            [entries addObject: entry];
          }
      }
  }
}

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

static NSString *
YCodeProjectFilePathForPath (NSString *path)
{
  if (path == nil || [path length] == 0)
    {
      return nil;
    }

  if ([[path pathExtension] isEqualToString: @"pbxproj"])
    {
      return path;
    }

  if ([[path pathExtension] isEqualToString: @"pcproj"])
    {
      return [[[path stringByDeletingPathExtension]
          stringByAppendingPathExtension: @"xcodeproj"]
          stringByAppendingPathComponent: @"project.pbxproj"];
    }

  if ([[path pathExtension] isEqualToString: @"xcodeproj"])
    {
      return [path stringByAppendingPathComponent: @"project.pbxproj"];
    }

  return [[path stringByAppendingPathExtension: @"xcodeproj"]
      stringByAppendingPathComponent: @"project.pbxproj"];
}

static NSString *
YCodeRelativeFilePath (NSString *path, NSString *directory)
{
  NSArray *fileParts = [[path stringByStandardizingPath] pathComponents];
  NSArray *baseParts = [[directory stringByStandardizingPath] pathComponents];
  NSUInteger common = 0;
  while (common < [fileParts count] && common < [baseParts count] &&
         [[fileParts objectAtIndex: common] isEqual: [baseParts
                                                       objectAtIndex: common]])
    common++;
  if (common == 0)
    return path;
  NSMutableArray *parts = [NSMutableArray array];
  NSUInteger i;
  for (i = common; i < [baseParts count]; i++)
    [parts addObject: @".."];
  for (i = common; i < [fileParts count]; i++)
    [parts addObject: [fileParts objectAtIndex: i]];
  return [parts count] ? [NSString pathWithComponents: parts] : @".";
}

static void
YCodeAppendProjectFile (NSMutableDictionary *dictionary, NSString *key,
                        NSString *file)
{
  NSMutableArray *files = [dictionary objectForKey: key];
  if ([file length] && ![files containsObject: file])
    [files addObject: file];
}

static NSArray *
YCodeSettingWords (id value)
{
  if ([value isKindOfClass: [NSArray class]])
    return value;
  if (![value isKindOfClass: [NSString class]])
    return [NSArray array];
  NSMutableArray *words = [NSMutableArray array];
  NSMutableString *word = [NSMutableString string];
  unichar quote = 0;
  BOOL escaped = NO, started = NO;
  NSUInteger i;
  for (i = 0; i < [value length]; i++)
    {
      unichar c = [value characterAtIndex: i];
      if (escaped)
        {
          [word appendFormat: @"%C", c];
          escaped = NO;
          started = YES;
        }
      else if (c == '\\' && quote != '\'')
        {
          escaped = YES;
          started = YES;
        }
      else if (quote)
        {
          if (c == quote)
            quote = 0;
          else
            [word appendFormat: @"%C", c];
        }
      else if (c == '\'' || c == '"')
        {
          quote = c;
          started = YES;
        }
      else if ([[NSCharacterSet whitespaceAndNewlineCharacterSet]
                   characterIsMember: c])
        {
          if (started)
            {
              [words addObject: [NSString stringWithString: word]];
              [word setString: @""];
              started = NO;
            }
        }
      else
        {
          [word appendFormat: @"%C", c];
          started = YES;
        }
    }
  if (escaped)
    [word appendString: @"\\"];
  if (started)
    [words addObject: word];
  return words;
}

static NSString *
YCodeQuotedFlags (NSArray *words)
{
  NSMutableArray *quoted = [NSMutableArray array];
  {
    NSEnumerator *wordEnumerator = [words objectEnumerator];
    NSString *word;
    while ((word = [wordEnumerator nextObject]) != nil)
      {
        NSString *escaped =
            [word stringByReplacingOccurrencesOfString: @"\\"
                                            withString: @"\\\\"];
        escaped = [escaped stringByReplacingOccurrencesOfString: @"\""
                                                     withString: @"\\\""];
        [quoted addObject: [NSString stringWithFormat: @"\"%@\"", escaped]];
      }
  }
  return [quoted componentsJoinedByString: @" "];
}

static NSString *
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

/* Use disk paths, without interpreting make syntax or following directory symlinks.
   Unchanged directories reuse their listings and file objects. */
static PBXGroup *
YCodeDirectoryGroup (NSString *path, NSMutableDictionary *watchers,
                     YCodeFileWatcher *sharedWatcher, NSDictionary *oldGroups,
                     NSMutableDictionary *groups, NSSet *changed)
{
  if (watchers)
    {
#if defined(__linux__)
      if ([sharedWatcher addDirectory: path])
        [watchers setObject: sharedWatcher forKey: path];
#else
      YCodeFileWatcher *watcher = [watchers objectForKey: path];
      if (!watcher)
        watcher
            = AUTORELEASE ([[YCodeFileWatcher alloc] initWithDirectory: path
                                                                 paths: nil]);
      if (watcher)
        {
          [watchers setObject: watcher forKey: path];
        }
#endif
    }
  PBXGroup *group = [oldGroups objectForKey: path];
  BOOL scan = !group || !changed || [changed containsObject: path];
  if (!group)
    {
      group = AUTORELEASE ([PBXGroup new]);
      [group setName: [path lastPathComponent]];
      [group setPath: [path lastPathComponent]];
      [group setSourceTree: @"<group>"];
    }
  [groups setObject: group forKey: path];
  NSMutableArray *children = [NSMutableArray array];
  if (!scan)
    {
      NSEnumerator *enumerator = [[group children] objectEnumerator];
      id child;
      while ((child = [enumerator nextObject]) != nil)
        if ([child isKindOfClass: [PBXGroup class]])
          YCodeDirectoryGroup (
              [path stringByAppendingPathComponent: [child path]], watchers,
              sharedWatcher, oldGroups, groups, changed);
      return group;
    }
  NSMutableDictionary *oldChildren = [NSMutableDictionary dictionary];
  NSEnumerator *enumerator = [[group children] objectEnumerator];
  id child;
  while ((child = [enumerator nextObject]) != nil)
    if ([child path])
      [oldChildren setObject: child forKey: [child path]];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSEnumerator *names = [[[manager contentsOfDirectoryAtPath: path error: NULL]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      if ([name hasPrefix: @"."] || [name isEqual: @"obj"] ||
          [name isEqual: @"build"])
        continue;
      NSString *file = [path stringByAppendingPathComponent: name];
      NSDictionary *attributes = [manager attributesOfItemAtPath: file
                                                           error: NULL];
      if ([[attributes objectForKey: NSFileType] isEqual: NSFileTypeDirectory]
          && ![[NSWorkspace sharedWorkspace] isFilePackageAtPath: file])
        [children addObject: YCodeDirectoryGroup (file, watchers, sharedWatcher,
                                                 oldGroups, groups, changed)];
      else
        {
          PBXFileReference *reference = [oldChildren objectForKey: name];
          if (![reference isKindOfClass: [PBXFileReference class]])
            {
              reference = AUTORELEASE ([PBXFileReference new]);
              [reference setName: name];
              [reference setPath: name];
              [reference setSourceTree: @"<group>"];
            }
          [children addObject: reference];
        }
    }
  [group setChildren: children];
  return group;
}

static BOOL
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

@implementation YCodeProject

/* Synchronized folders have no stored file references. Keep their disk listing
   separate from the build model so saving does not turn it into explicit files. */
- (NSArray *) navigatorChildrenForGroup: (PBXGroup *)group
                                atPath: (NSString *)path
{
  if (![group isKindOfClass: [PBXFileSystemSynchronizedRootGroup class]])
    return [group children];
  if (![path length])
    return [NSArray array];
  PBXGroup *listing = YCodeDirectoryGroup (
      path, nil, nil, nil, [NSMutableDictionary dictionary], nil);
  return [listing children];
}

+ (BOOL) isMakeProjectDirectory: (NSString *)path
{
  BOOL directory = NO;
  NSFileManager *manager = [NSFileManager defaultManager];
  if (![manager fileExistsAtPath: path isDirectory: &directory] || !directory)
    return NO;
  NSEnumerator *names =
      [[NSArray arrayWithObjects: @"GNUmakefile", @"makefile", @"Makefile", nil]
          objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      if ([manager fileExistsAtPath: [path stringByAppendingPathComponent: name]
                        isDirectory: &directory]
          && !directory)
        return YES;
    }
  return NO;
}

+ (BOOL) isProjectDirectory: (NSString *)path
{
  BOOL directory = NO;
  return [[NSFileManager defaultManager] fileExistsAtPath: path
                                              isDirectory: &directory]
         && directory
         && ![[NSWorkspace sharedWorkspace] isFilePackageAtPath: path];
}

- (BOOL) isProjectCenterProject
{
  return [[_projectPath pathExtension] isEqual: @"pcproj"] ||
         [[_projectPath lastPathComponent] isEqual: @"PC.project"];
}

- (NSArray *) buildTargetNames
{
  if (![self isProjectCenterProject]
      || ![_settings objectForKey: @"ProjectCenterMetadata"])
    {
      NSMutableArray *names = [NSMutableArray array];
      NSEnumerator *targets = [[_project targets] objectEnumerator];
      PBXTarget *target;
      while ((target = [targets nextObject]) != nil)
        if ([[target name] length])
          [names addObject: [target name]];
      return names;
    }
  id names = [_settings objectForKey: @"MakeTargets"];
  if (!names)
    names = [[_settings objectForKey: @"ProjectCenterMetadata"]
        objectForKey: @"BUILDER_TARGETS"];
  NSMutableArray *targets = [NSMutableArray array];
  if ([names isKindOfClass: [NSArray class]])
    {
      NSEnumerator *enumerator = [names objectEnumerator];
      id name;
      while ((name = [enumerator nextObject]) != nil)
        if ([name isKindOfClass: [NSString class]] && [name length]
            && ![targets containsObject: name])
          [targets addObject: name];
    }
  return targets;
}

- (BOOL) isDirectoryProject
{
  return _directoryProject;
}

- (void) refreshChangedDirectoryFiles
{
  if (!_directoryProject)
    return;
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (refreshChangedDirectoryFiles)
                                             object: nil];
  _directoryRefreshPending = NO;
  NSMutableDictionary *groups = [NSMutableDictionary dictionary];
  YCodeFileWatcher *sharedWatcher = nil;
#if defined(__linux__)
  if (_watchingDirectories)
    {
      sharedWatcher = [_directoryWatchers objectForKey: _projectPath];
      if (!sharedWatcher)
        {
          sharedWatcher = AUTORELEASE ([[YCodeFileWatcher alloc]
              initWithDirectory: _projectPath
                          paths: nil]);
          if (sharedWatcher)
            [_directoryWatchers setObject: sharedWatcher forKey: _projectPath];
        }
    }
#endif
  PBXGroup *group = YCodeDirectoryGroup (
      _projectPath, _watchingDirectories ? _directoryWatchers : nil,
      sharedWatcher, _directoryGroups, groups,
      [_changedDirectories count] ? _changedDirectories : nil);
  if ([self isWorkspace])
    {
      NSMutableArray *references = [NSMutableArray array];
      NSEnumerator *members = [[self workspaceProjects] objectEnumerator];
      NSString *member;
      while ((member = [members nextObject]))
        {
          PBXFileReference *reference = AUTORELEASE ([PBXFileReference new]);
          [reference setName: member];
          [reference setPath: [self workspaceMember: member]];
          [reference setSourceTree: @"<absolute>"];
          [references addObject: reference];
        }
      [group setName: @"Projects"];
      [group setChildren: references];
    }
  [_changedDirectories removeAllObjects];
  NSEnumerator *keys = [[_directoryWatchers allKeys] objectEnumerator];
  NSString *path;
  while ((path = [keys nextObject]) != nil)
    if (![groups objectForKey: path])
      {
        YCodeFileWatcher *watcher = [_directoryWatchers objectForKey: path];
#if defined(__linux__)
        [watcher removeDirectory: path];
#else
        [watcher stop];
#endif
        [_directoryWatchers removeObjectForKey: path];
      }
  ASSIGN (_directoryGroups, groups);
  [group setPath: @""];
  [_project setMainGroup: group];
  [_navigatorController projectDidChange];
}

- (void) refreshDirectoryFiles
{
  [_changedDirectories removeAllObjects];
  [self refreshChangedDirectoryFiles];
}

+ (NSArray *) readableTypes
{
  return [NSArray arrayWithObjects: @"YCodeXcodeProjectType",
                                   @"YCodeProjectCenterProjectType",
                                   @"YCodeMakeProjectType", @"xcodeproj",
                                   @"pcproj", nil];
}

+ (NSArray *) writableTypes
{
  return [self readableTypes];
}

+ (BOOL) isNativeType: (NSString *)type
{
  return ([type isEqualToString: @"YCodeMakeProjectType"] ||
          [type isEqualToString: @"YCodeXcodeProjectType"] ||
          [type isEqualToString: @"xcodeproj"]);
}

#pragma mark - Class Methods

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
      arrayByAddingObjectsFromArray: [[[self projectTypeBundles] allKeys]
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
  NSDictionary *bundleType
      = productType ? [[self projectTypeBundles] objectForKey: productType]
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
  YCodeProject *document = AUTORELEASE ([[self alloc] init]);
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

- (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
                                     fromPath: (NSString *)path
{
  PBXContainer *container = [self loadProjectCenterProject: projectDict
                                                  fromPath: path];

  if (container != nil)
    {
      [self setContainer: container];
      [self setProject: [container rootObject]];
      [self setProjectPath: path];
    }

  return container;
}

- (PBXContainer *) loadProjectCenterProject: (NSDictionary *)projectDict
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

- (NSDictionary *) normalizedProjectCenterProject: (NSDictionary *)projectDict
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

- (id) init
{
  self = [super init];
  if (self)
    {
      // UI fields must not register changes against the project document.
      // Each source/supporting file owns its own undo history.
      [self setHasUndoManager: NO];
      _settings = [[NSMutableDictionary alloc] init];
      _directoryWatchers = [[NSMutableDictionary alloc] init];
      _directoryGroups = [NSMutableDictionary new];
      _changedDirectories = [NSMutableSet new];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (directoryChanged:)
                 name: @"YCodeDirectoryDidChange"
               object: nil];

      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (fileWatchingPreferencesChanged:)
                 name: YCodeFileWatchingPreferencesDidChangeNotification
               object: nil];

      // Initialize controllers
      _navigatorController = [[YCodeProjectNavigatorController alloc] init];
      [_navigatorController setProject: self];

      _editorController = [[YCodeEditorController alloc] init];
      [_editorController setProject: self];

      _buildSystem = [[YCodeBuildSystem alloc] initWithProject: self];
    }
  return self;
}

- (void) dealloc
{
  [self stopWatchingFiles];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  RELEASE (_directoryWatchers);
  RELEASE (_directoryGroups);
  RELEASE (_changedDirectories);
  RELEASE (_project);
  RELEASE (_container);
  RELEASE (_projectPath);
  RELEASE (_navigatorController);
  RELEASE (_editorController);
  RELEASE (_umlDiagram);
  RELEASE (_dependencyEditor);
  RELEASE (_buildSettingsEditor);
  RELEASE (_buildSystem);
  RELEASE (_settings);
  [super dealloc];
}

#pragma mark - NSDocument overrides

- (BOOL) canCloseDocument
{
  if (_dependencyEditor && ![_dependencyEditor canClose])
    return NO;
  if (_buildSettingsEditor && ![_buildSettingsEditor canClose])
    return NO;
  if (![_editorController canCloseFiles])
    return NO;
  return [super canCloseDocument];
}

- (void) close
{
  [_umlDiagram close];
  [_dependencyEditor close];
  [_buildSettingsEditor close];
  [self stopWatchingFiles];
  [_editorController closeFindPanel];
  [_buildSystem stop];
  [_buildSystem setDelegate: nil];
  [super close];
}

- (NSString *) windowNibName
{
  return nil;
}

- (void) makeWindowControllers
{
  YCodeWindowController *controller = nil;

  controller = [[YCodeWindowController alloc] init];
  [controller setProject: self];
  [self addWindowController: controller];
  RELEASE (controller);
}

- (BOOL) readFromURL: (NSURL *)url
             ofType: (NSString *)typeName
              error: (NSError **)outError
{
  NSString *path = [url path];
  BOOL success = NO;

  if (path == nil || [path length] == 0)
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject:
                  @"The project URL does not contain a valid file path"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileReadInvalidFileNameError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if ([[path pathExtension] isEqual: @"xcworkspace"]
      && ![[NSFileManager defaultManager]
          fileExistsAtPath: [path stringByAppendingPathComponent:
                                     @"contents.xcworkspacedata"]])
    return YCodeProjectSaveError (
        outError, @"The workspace has no contents.xcworkspacedata file.");
  if (([[path pathExtension] isEqual: @"xcworkspace"] ||
       [[self class] isProjectDirectory: path])
      && ![[NSArray arrayWithObjects: @"xcodeproj", @"pcproj", nil]
          containsObject: [path pathExtension]])
    {
      _directoryProject = YES;
      [self setProjectPath: [path stringByStandardizingPath]];
      NSDictionary *settings = [NSDictionary
          dictionaryWithContentsOfFile:
              [path stringByAppendingPathComponent: @".ycode.plist"]];
      [_settings removeAllObjects];
      if (settings)
        [_settings addEntriesFromDictionary: settings];
      PBXProject *project = AUTORELEASE ([PBXProject new]);
      [project setProjectDirPath: @""];
      [project setProjectRoot: @""];
      NSMutableArray *targets = [NSMutableArray array];
      id names = [_settings objectForKey: @"MakeTargets"];
      if ([names isKindOfClass: [NSArray class]])
        {
          NSEnumerator *enumerator = [names objectEnumerator];
          id name;
          while ((name = [enumerator nextObject]) != nil)
            {
              if (![name isKindOfClass: [NSString class]] || ![name length])
                continue;
              PBXTarget *target = AUTORELEASE ([PBXTarget new]);
              [target setName: name];
              [targets addObject: target];
            }
        }
      [project setTargets: targets];
      [self setProject: project];
      [self startWatchingFiles];
      success = YES;
    }
  else if ([[path pathExtension] isEqualToString: @"xcodeproj"])
    {
      success = [self loadXcodeProjectAtPath: path];
    }
  else if ([[path pathExtension] isEqualToString: @"pcproj"] ||
           [[path lastPathComponent] isEqual: @"PC.project"])
    {
      success = [self loadProjectCenterProjectAtPath: path];
    }
  else
    {
      if (outError)
        {
          NSDictionary *userInfo =
              [NSDictionary dictionaryWithObject: @"Unsupported project format"
                                          forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileReadUnsupportedSchemeError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if (success)
    {
      [self setFileURL: url];
      return YES;
    }

  if (outError)
    {
      NSDictionary *userInfo = [NSDictionary
          dictionaryWithObject: @"The selected project could not be opened"
                        forKey: NSLocalizedDescriptionKey];
      *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                      code: NSFileReadUnknownError
                                  userInfo: userInfo];
    }
  return NO;
}

- (BOOL) writeSafelyToURL: (NSURL *)url
                  ofType: (NSString *)type
        forSaveOperation: (NSSaveOperationType)operation
                   error: (NSError **)error
{
  if (_directoryProject || [[[url path] pathExtension] isEqual: @"pcproj"]
      || ([[url path] isEqual: _projectPath] && [self isProjectCenterProject]))
    return [self writeToURL: url ofType: type error: error];
  return [super writeSafelyToURL: url
                          ofType: type
                forSaveOperation: operation
                           error: error];
}

- (BOOL) writeToURL: (NSURL *)url
            ofType: (NSString *)typeName
             error: (NSError **)outError
{
  NSString *path = [url path];

  if (path == nil || [path length] == 0)
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject:
                  @"The project URL does not contain a valid file path"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileWriteInvalidFileNameError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if (_directoryProject || [self isProjectCenterProject] ||
      [[path pathExtension] isEqual: @"pcproj"])
    return [self saveProjectToPath: path error: outError];

  if (_container == nil)
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject: @"No project container to save"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileWriteUnknownError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if (![self saveProjectToPath: path])
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject: @"The project could not be saved"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileWriteUnknownError
                                      userInfo: userInfo];
        }
      return NO;
    }

  return YES;
}

#pragma mark - Project Loading

- (BOOL) loadXcodeProjectAtPath: (NSString *)path
{
  PBXCoder *coder = nil;
  BOOL success = NO;

  if (path == nil || [path length] == 0)
    {
      return NO;
    }

  @try
    {
      NSString *projectFile = YCodeProjectFilePathForPath (path);
      if (projectFile == nil)
        {
          return NO;
        }

      coder = [[PBXCoder alloc] initWithContentsOfFile: projectFile];
      if (coder)
        {
          PBXContainer *container = [coder unarchive];
          PBXProject *project = [container rootObject];
          if ([project isKindOfClass: [PBXProject class]] &&
              [[project mainGroup] isKindOfClass: [PBXGroup class]])
            {
              [container setFilename: projectFile];
              [container setParameter: YCodeProjectPackagePathForPath (path)];
              [project setContainer: container];
              [self setContainer: container];
              _directoryProject = NO;
              [self setProjectPath: YCodeProjectPackagePathForPath (path)];
              [self setProject: project];
              [_settings removeObjectForKey: @"ProjectCenterMetadata"];

              // Start watching files
              [self startWatchingFiles];

              success = YES;
            }
        }
    }
  @catch (NSException *exception)
    {
      NSLog (@"Error loading Xcode project: %@", [exception reason]);
    }
  @finally
    {
      RELEASE (coder);
    }
  return success;
}

- (BOOL) loadProjectCenterProjectAtPath: (NSString *)path
{
  if (path == nil || [path length] == 0)
    {
      return NO;
    }

  @try
    {
      BOOL directory = NO;
      [[NSFileManager defaultManager] fileExistsAtPath: path
                                           isDirectory: &directory];
      NSString *projectFile
          = directory ? [path stringByAppendingPathComponent: @"PC.project"]
                      : path;
      NSDictionary *projectDict =
          [NSDictionary dictionaryWithContentsOfFile: projectFile];
      if (projectDict)
        {
          PBXContainer *container = [self loadProjectCenterProject: projectDict
                                                          fromPath: path];
          if (container)
            {
              _directoryProject = NO;
              [_settings removeAllObjects];
              NSDictionary *settings = [NSDictionary
                  dictionaryWithContentsOfFile:
                      [[path stringByDeletingLastPathComponent]
                          stringByAppendingPathComponent: @".ycode.plist"]];
              if (settings)
                [_settings addEntriesFromDictionary: settings];
              [self setContainer: container];
              [self setProjectPath: path];
              [_settings setObject: projectDict
                            forKey: @"ProjectCenterMetadata"];
              [self setProject: [container rootObject]];
              [self startWatchingFiles];
              return YES;
            }
        }
    }
  @catch (NSException *exception)
    {
      NSLog (@"Error importing ProjectCenter project: %@", [exception reason]);
    }
  return NO;
}

- (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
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
                            [[phase files] objectEnumerator];
                        PBXBuildFile *existing;
                        while ((existing = [existingEnumerator nextObject])
                               != nil)
                          if ([existing fileRef] == reference)
                            buildFile = existing;
                      }
                      if (!buildFile)
                        {
                          buildFile = YCodeBuildFile (reference);
                          [[phase files] addObject: buildFile];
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

#pragma mark - Project Saving

- (BOOL) exportProjectCenterToPath: (NSString *)path error: (NSError **)error
{
  PBXNativeTarget *target = nil;
  NSArray *targets = [_project targets];
  {
    NSEnumerator *candidateEnumerator = [targets objectEnumerator];
    PBXNativeTarget *candidate;
    while ((candidate = [candidateEnumerator nextObject]) != nil)
      if ([[candidate name] isEqual: [_buildSystem targetName]])
        target = candidate;
  }
  if (!target && [targets count] == 1)
    target = [targets objectAtIndex: 0];
  NSDictionary *types = [NSDictionary
      dictionaryWithObjectsAndKeys: @"Application",
                                   @"com.apple.product-type.application",
                                   @"Tool", @"com.apple.product-type.tool",
                                   @"Library",
                                   @"com.apple.product-type.library.dynamic",
                                   @"Library",
                                   @"com.apple.product-type.library.static",
                                   @"Framework",
                                   @"com.apple.product-type.framework",
                                   @"Bundle", @"com.apple.product-type.bundle",
                                   nil];
  NSString *type =
      [target productType] ? [types objectForKey: [target productType]] : nil;
  if (![path length] || !type
      || ([self isProjectCenterProject] &&
          [[path stringByStandardizingPath]
              isEqual: [_projectPath stringByStandardizingPath]]))
    {
      if (error)
        *error = [NSError
            errorWithDomain: NSCocoaErrorDomain
                       code: NSFileWriteUnknownError
                   userInfo:
                       [NSDictionary
                           dictionaryWithObject:
                               @"Select a supported product target and a different destination. Use Save Project to update the open project."
                                         forKey: NSLocalizedDescriptionKey]];
      return NO;
    }
  NSString *destination = [path stringByDeletingLastPathComponent];
  NSDictionary *metadata = [_settings objectForKey: @"ProjectCenterMetadata"];
  NSMutableDictionary *output
      = metadata ? [NSMutableDictionary dictionaryWithDictionary: metadata]
                 : [NSMutableDictionary dictionary];
  NSArray *keys = [NSArray
      arrayWithObjects: @"CLASS_FILES", @"OTHER_SOURCES", @"HEADER_FILES",
                       @"PUBLIC_HEADERS", @"IMAGES", @"INTERFACES",
                       @"LOCALIZED_RESOURCES", @"OTHER_RESOURCES",
                       @"SUPPORTING_FILES", @"DOCU_FILES", @"OTHER_FILES",
                       @"NON_PROJECT_FILES", @"FRAMEWORKS", @"LIBRARIES",
                       @"SUBPROJECTS", nil];
  {
    NSEnumerator *keyEnumerator = [keys objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      [output setObject: [NSMutableArray array] forKey: key];
  }
  [output setObject: [target name] forKey: @"PROJECT_NAME"];
  [output setObject: type forKey: @"PROJECT_TYPE"];
  NSString *language = [output objectForKey: @"LANGUAGE"];
  if (![language isKindOfClass: [NSString class]] || ![language length])
    language = @"English";
  [output setObject: language forKey: @"LANGUAGE"];
  NSString *languageDirectory =
      [language stringByAppendingPathExtension: @"lproj"];
  NSMutableArray *entries = [NSMutableArray array];
  YCodeCollectFileEntries ([_project mainGroup], [self projectDirectoryPath],
                           [self projectDirectoryPath], entries, nil);
  NSMutableDictionary *paths = [NSMutableDictionary dictionary];
  NSMutableSet *used = [NSMutableSet set];
  {
    NSEnumerator *entryEnumerator = [entries objectEnumerator];
    NSDictionary *entry;
    while ((entry = [entryEnumerator nextObject]) != nil)
      if ([entry objectForKey: @"path"])
        [paths
            setObject: [entry objectForKey: @"path"]
               forKey: [NSValue valueWithPointer: [entry objectForKey: @"file"]]];
  }
  {
    NSEnumerator *phaseEnumerator = [[target buildPhases] objectEnumerator];
    PBXBuildPhase *phase;
    while ((phase = [phaseEnumerator nextObject]) != nil)
      {
        {
          NSEnumerator *buildFileEnumerator = [[phase files] objectEnumerator];
          PBXBuildFile *buildFile;
          while ((buildFile = [buildFileEnumerator nextObject]) != nil)
            {
              PBXFileReference *reference = [buildFile fileRef];
              NSValue *identity = [NSValue valueWithPointer: reference];
              NSString *absolute = [paths objectForKey: identity];
              NSString *file
                  = absolute ? YCodeRelativeFilePath (absolute, destination)
                             : [reference path];
              NSString *extension = [[file pathExtension] lowercaseString];
              NSString *key = nil;
              if ([phase isKindOfClass: [PBXSourcesBuildPhase class]])
                key = ([extension isEqual: @"m"] || [extension isEqual: @"mm"])
                          ? @"CLASS_FILES"
                          : @"OTHER_SOURCES";
              else if ([phase isKindOfClass: [PBXHeadersBuildPhase class]])
                {
                  key = @"HEADER_FILES";
                  if ([[[buildFile settings] objectForKey: @"ATTRIBUTES"]
                          containsObject: @"Public"])
                    YCodeAppendProjectFile (output, @"PUBLIC_HEADERS", file);
                }
              else if ([phase isKindOfClass: [PBXResourcesBuildPhase class]])
                {
                  if (!absolute)
                    continue;
                  BOOL localized = [[absolute pathComponents]
                      containsObject: languageDirectory];
                  file = YCodeRelativeFilePath (
                      absolute, [destination stringByAppendingPathComponent:
                                                 localized ? languageDirectory
                                                           : @"Resources"]);
                  if (localized)
                    YCodeAppendProjectFile (output, @"LOCALIZED_RESOURCES",
                                            file);
                  if ([[NSArray arrayWithObjects: @"gorm", @"nib", @"xib",
                                                 @"gsmarkup", nil]
                          containsObject: extension])
                    key = @"INTERFACES";
                  else if ([[NSImage imageFileTypes] containsObject: extension])
                    key = @"IMAGES";
                  else
                    key = @"OTHER_RESOURCES";
                }
              else if ([phase isKindOfClass: [PBXFrameworksBuildPhase class]])
                {
                  if ([extension isEqual: @"framework"])
                    {
                      key = @"FRAMEWORKS";
                      if ([[reference sourceTree] isEqual: @"SDKROOT"])
                        file = [[file lastPathComponent]
                            stringByDeletingPathExtension];
                    }
                  else
                    {
                      key = @"LIBRARIES";
                      file = [[file lastPathComponent]
                          stringByDeletingPathExtension];
                      if ([file hasPrefix: @"lib"])
                        file = [file substringFromIndex: 3];
                    }
                }
              if (key)
                {
                  YCodeAppendProjectFile (output, key, file);
                  [used addObject: identity];
                }
            }
        }
      }
  }
  {
    NSEnumerator *entryEnumerator = [entries objectEnumerator];
    NSDictionary *entry;
    while ((entry = [entryEnumerator nextObject]) != nil)
      {
        PBXFileReference *reference = [entry objectForKey: @"file"];
        NSString *absolute = [entry objectForKey: @"path"];
        if (!absolute ||
            [used containsObject: [NSValue valueWithPointer: reference]])
          continue;
        NSString *file = YCodeRelativeFilePath (absolute, destination);
        NSString *extension = [[file pathExtension] lowercaseString];
        NSString *key = [[NSArray arrayWithObjects: @"h", @"hpp", @"hh", nil]
                            containsObject: extension]
                            ? @"HEADER_FILES"
                            : @"SUPPORTING_FILES";
        if ([extension isEqual: @"pcproj"] || [extension isEqual: @"subproj"])
          {
            key = @"SUBPROJECTS";
            if ([extension isEqual: @"subproj"])
              file = [file stringByDeletingPathExtension];
          }
        YCodeAppendProjectFile (output, key, file);
      }
  }
  NSDictionary *settings =
      [[[target buildConfigurationList] defaultConfiguration] buildSettings];
  {
    NSEnumerator *keyEnumerator = [[NSArray
        arrayWithObjects: @"HEADER_SEARCH_PATHS", @"LIBRARY_SEARCH_PATHS", nil]
        objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        id value = [settings objectForKey: key];
        NSArray *values = YCodeSettingWords (value);
        NSMutableArray *rebased = [NSMutableArray array];
        {
          NSEnumerator *itemEnumerator = [values objectEnumerator];
          NSString *item;
          while ((item = [itemEnumerator nextObject]) != nil)
            {
              if ([item isEqual: @"$(inherited)"] ||
                  [item isEqual: @"${inherited}"])
                continue;
              NSString *absolute =
                  [item isAbsolutePath]
                      ? item
                      : [[self projectDirectoryPath]
                            stringByAppendingPathComponent: item];
              [rebased addObject: [item hasPrefix: @"$"]
                                     ? item
                                     : YCodeRelativeFilePath (absolute,
                                                              destination)];
            }
        }
        [output setObject: rebased
                   forKey: [key isEqual: @"HEADER_SEARCH_PATHS"]
                              ? @"SEARCH_HEADER_DIRS"
                              : @"SEARCH_LIB_DIRS"];
      }
  }
  {
    NSEnumerator *keyEnumerator =
        [[NSArray arrayWithObjects: @"OTHER_CFLAGS", @"OTHER_LDFLAGS", nil]
            objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        id value = [settings objectForKey: key];
        if ([key isEqual: @"OTHER_LDFLAGS"])
          {
            NSMutableArray *remaining = [NSMutableArray array];
            {
              NSEnumerator *flagEnumerator =
                  [YCodeSettingWords (value) objectEnumerator];
              NSString *flag;
              while ((flag = [flagEnumerator nextObject]) != nil)
                {
                  if ([flag hasPrefix: @"-l"] && [flag length] > 2)
                    YCodeAppendProjectFile (output, @"LIBRARIES",
                                            [flag substringFromIndex: 2]);
                  else if (![flag isEqual: @"$(inherited)"]
                           && ![flag isEqual: @"${inherited}"])
                    [remaining addObject: flag];
                }
            }
            value = YCodeQuotedFlags (remaining);
          }
        else if ([value isKindOfClass: [NSArray class]])
          value = YCodeQuotedFlags (value);
        [output setObject: value ? value : @""
                   forKey: [key isEqual: @"OTHER_CFLAGS"] ? @"COMPILEROPTIONS"
                                                        : @"LINKEROPTIONS"];
      }
  }
  [output setObject: @"" forKey: @"CPPOPTIONS"];
  [output setObject: @"" forKey: @"OBJC_COMPILEROPTIONS"];
  if ([settings objectForKey: @"PRODUCT_BUNDLE_IDENTIFIER"])
    [output setObject: [settings objectForKey: @"PRODUCT_BUNDLE_IDENTIFIER"]
               forKey: @"BUNDLE_IDENTIFIER"];
  BOOL directory = NO;
  NSFileManager *manager = [NSFileManager defaultManager];
  BOOL exists = [manager fileExistsAtPath: path isDirectory: &directory];
  if (!exists
      && ![manager createDirectoryAtPath: path
             withIntermediateDirectories: YES
                              attributes: nil
                                   error: error])
    return NO;
  NSString *file = (!exists || directory)
                       ? [path stringByAppendingPathComponent: @"PC.project"]
                       : path;
  BOOL success = [output writeToFile: file atomically: YES];
  if (!success && error)
    *error = [NSError
        errorWithDomain: NSCocoaErrorDomain
                   code: NSFileWriteUnknownError
               userInfo:
                   [NSDictionary
                       dictionaryWithObject:
                           @"The ProjectCenter project could not be written."
                                     forKey: NSLocalizedDescriptionKey]];
  return success;
}

/* Store portable paths when the executable belongs to this project. */
- (NSString *) relativeSettingsExecutable: (NSString *)path
{
  NSString *root = [[[self projectDirectoryPath] stringByStandardizingPath]
      stringByAppendingString: @"/"];
  path = [path stringByStandardizingPath];
  return [path hasPrefix: root] ? [path substringFromIndex: [root length]]
                               : path;
}

- (NSString *) settingsExecutablePath
{
  id configured = [_settings objectForKey: @"Executable"];
  if ([configured isKindOfClass: [NSString class]] && [configured length])
    return configured;
  NSString *executable = [_buildSystem findExecutable];
  if (executable)
    return [self relativeSettingsExecutable: executable];

  if (!_directoryProject)
    {
      NSEnumerator *targets = [[_project targets] objectEnumerator];
      PBXNativeTarget *target;
      NSString *selection = [_buildSystem targetName];
      if ([selection length] && [self isProjectCenterProject] &&
          [[self buildTargetNames] containsObject: selection])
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
  NSString *root = [self projectDirectoryPath];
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
  NSString *path = [[self projectDirectoryPath]
      stringByAppendingPathComponent: @"buildtool.plist"];
  if (![_projectPath length] ||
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
  return (_directoryProject || [self isProjectCenterProject]) &&
         [_projectPath length] > 0
         && ![[NSFileManager defaultManager]
             fileExistsAtPath:
                 [[self projectDirectoryPath]
                     stringByAppendingPathComponent: @".ycode.plist"]];
}

- (BOOL) saveSettingsFile: (NSError **)error
{
  NSMutableDictionary *settings =
      [NSMutableDictionary dictionaryWithDictionary: _settings];
  [settings removeObjectForKey: @"ProjectCenterMetadata"];
  NSString *executable = [self settingsExecutablePath];
  if ([executable length])
    [settings setObject: executable forKey: @"Executable"];
  if (![settings objectForKey: @"CleanTarget"])
    [settings setObject: @"clean" forKey: @"CleanTarget"];
  if (![settings objectForKey: @"TestTarget"])
    {
      BOOL gnumake = [[NSFileManager defaultManager]
          fileExistsAtPath: [[self projectDirectoryPath]
                               stringByAppendingPathComponent: @"GNUmakefile"]];
      [settings setObject: gnumake ? @"check" : @"test" forKey: @"TestTarget"];
    }
  NSData *data = [NSPropertyListSerialization
      dataWithPropertyList: settings
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: error];
  if (!data
      || ![data writeToFile: [[self projectDirectoryPath]
                                stringByAppendingPathComponent: @".ycode.plist"]
                    options: NSDataWritingAtomic
                      error: error])
    return NO;
  [_settings addEntriesFromDictionary: settings];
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
  NSEnumerator *entries = [[self projectFileEntries] objectEnumerator];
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
  if (![manager fileExistsAtPath: _projectPath isDirectory: &directory])
    return YCodeProjectSaveError (
        error,
        @"The ProjectCenter project has moved or been deleted. Restore it before saving.");
  NSString *file
      = directory ? [_projectPath stringByAppendingPathComponent: @"PC.project"]
                  : _projectPath;
  NSDictionary *original = [_settings objectForKey: @"ProjectCenterMetadata"];
  if (!original
      || ![[NSDictionary dictionaryWithContentsOfFile: file] isEqual: original])
    return YCodeProjectSaveError (
        error,
        @"The ProjectCenter file changed on disk or cannot be read. Review the external changes and reopen the project before saving.");
  NSDictionary *normalized =
      [self normalizedProjectCenterProject: original fromPath: _projectPath];
  NSMutableDictionary *output = [NSMutableDictionary
      dictionaryWithDictionary: [self projectCenterMembership: original
                                                  normalized: normalized]];
  NSArray *paths = [[self normalizedProjectCenterProject: output
                                                fromPath: _projectPath]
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
      NSString *makePath = [[self projectDirectoryPath]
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
          NSString *after = YCodeMakeMembership ([self
              normalizedProjectCenterProject: output
                                    fromPath: _projectPath]);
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
      [_settings setObject: output forKey: @"ProjectCenterMetadata"];
    }
  [self updateChangeCount: NSChangeCleared];
  return YES;
}

- (NSArray *) subprojectPaths
{
  return [[self
      normalizedProjectCenterProject: [_settings
                                         objectForKey: @"ProjectCenterMetadata"]
                            fromPath: _projectPath]
      objectForKey: @"SUBPROJECTS"];
}

- (BOOL) saveSubprojects: (NSArray *)paths
           dependencies: (NSDictionary *)links
                  error: (NSError **)error
{
  if (![self isProjectCenterProject] || [self isDocumentEdited] ||
      [_buildSystem isBusy])
    return NO;
  if (![self saveProjectCenterOrder: paths links: links error: error])
    return NO;
  /* Rebuild the navigator from the saved order, preserving the editor tabs. */
  return [self loadProjectCenterProjectAtPath: _projectPath];
}

- (BOOL) saveProjectToPath: (NSString *)path
{
  return [self saveProjectToPath: path error: NULL];
}

- (BOOL) saveProjectToPath: (NSString *)path error: (NSError **)error
{
  if ([self isProjectCenterProject] &&
      [[path stringByStandardizingPath]
          isEqual: [_projectPath stringByStandardizingPath]])
    return [self saveProjectCenterOrder: nil links: nil error: error];
  if ([[path pathExtension] isEqual: @"pcproj"])
    return [self exportProjectCenterToPath: path error: error];
  if ([self isProjectCenterProject] &&
      [[[_project targets] lastObject]
          isKindOfClass: [PBXAggregateTarget class]])
    return YCodeProjectSaveError (
        error,
        @"Aggregate and Resource Set projects use GNUstep make. Use Save Project to keep their ProjectCenter format.");
  if (_directoryProject)
    {
      if (![[path stringByStandardizingPath] isEqual: _projectPath])
        return NO;
      BOOL saved = [self saveSettingsFile: error];
      if (saved)
        [self updateChangeCount: NSChangeCleared];
      return saved;
    }
  NSString *projectPath = YCodeProjectPackagePathForPath (path);
  NSString *projectFile = nil;
  BOOL isDirectory = NO;
  BOOL saved = NO;
  BOOL relocatedImport = [self isProjectCenterProject]
                         && ![[projectPath stringByDeletingLastPathComponent]
                             isEqual: [self projectDirectoryPath]];
  NSString *originalGroupPath = [[[_project mainGroup] path] copy];
  NSMutableArray *originalSettings = [NSMutableArray array];

  if (!_container || projectPath == nil)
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
          NSString *sourceRoot = [self projectDirectoryPath];
          [[_project mainGroup] setPath: sourceRoot];
          {
            NSEnumerator *targetEnumerator =
                [[_project targets] objectEnumerator];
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
      [_container setParameter: projectPath];
      [_container setFilename: projectFile];

      if (_project)
        {
          [_project setContainer: _container];
        }

      BOOL success = [_container save];
      saved = success;

      if (success)
        {
          [self updateChangeCount: NSChangeCleared];
          [self setProjectPath: projectPath];
          [self setFileURL: [NSURL fileURLWithPath: projectPath]];
          [self setFileType: @"YCodeXcodeProjectType"];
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
          [[_project mainGroup] setPath: originalGroupPath];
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

#pragma mark - Accessors

- (PBXProject *) project
{
  return _project;
}

- (void) setProject: (PBXProject *)project
{
  ASSIGN (_project, project);

  // Notify controllers
  [_navigatorController projectDidChange];
}

- (PBXContainer *) container
{
  return _container;
}

- (void) setContainer: (PBXContainer *)container
{
  ASSIGN (_container, container);
}

- (NSString *) projectPath
{
  return _projectPath;
}

- (void) setProjectPath: (NSString *)path
{
  ASSIGN (_projectPath, path);
}

- (NSString *) projectDirectoryPath
{
  if (_directoryProject)
    return _projectPath;
  if (_projectPath)
    {
      return [_projectPath stringByDeletingLastPathComponent];
    }
  return nil;
}

- (YCodeProjectNavigatorController *) navigatorController
{
  return _navigatorController;
}

- (YCodeEditorController *) editorController
{
  return _editorController;
}

- (YCodeBuildSystem *) buildSystem
{
  return _buildSystem;
}

#pragma mark - Project Operations

- (BOOL) buildProject
{
  if (_buildSystem)
    {
      return [_buildSystem build];
    }
  return NO;
}

- (BOOL) cleanProject
{
  if (_buildSystem)
    {
      return [_buildSystem clean];
    }
  return NO;
}

- (BOOL) runProject
{
  if (_buildSystem)
    {
      return [_buildSystem run];
    }
  return NO;
}

#pragma mark - File Management

- (NSArray *) diagramSourcePaths
{
  NSString *root = [self projectDirectoryPath];
  NSMutableArray *entries = [NSMutableArray array];
  YCodeCollectFileEntries ([_project mainGroup], root, root, entries, self);
  NSMutableSet *paths = [NSMutableSet set];
  NSEnumerator *items = [entries objectEnumerator];
  NSDictionary *entry;
  NSArray *extensions =
      [NSArray arrayWithObjects: @"m", @"mm", @"h", @"hh", @"hpp", nil];
  while ((entry = [items nextObject]))
    {
      NSString *path = [entry objectForKey: @"path"];
      if (path &&
          [extensions containsObject: [[path pathExtension] lowercaseString]])
        [paths addObject: path];
    }
  return [[paths allObjects] sortedArrayUsingSelector: @selector (compare:)];
}

- (NSArray *) projectFileEntries
{
  NSMutableArray *entries = [NSMutableArray array];
  NSString *root = [self projectDirectoryPath];
  YCodeCollectFileEntries ([_project mainGroup], root, root, entries, nil);
  return entries;
}

- (void) addFilesToProject: (NSArray *)filePaths
{
  if (_directoryProject)
    {
      [self refreshDirectoryFiles];
      return;
    }
  PBXGroup *mainGroup = [_project mainGroup];
  if (!mainGroup || ![filePaths count])
    return;
  NSMutableSet *knownPaths = [NSMutableSet set];
  {
    NSEnumerator *entryEnumerator =
        [[self projectFileEntries] objectEnumerator];
    NSDictionary *entry;
    while ((entry = [entryEnumerator nextObject]) != nil)
      if ([entry objectForKey: @"path"])
        [knownPaths addObject: [entry objectForKey: @"path"]];
  }
  BOOL changed = NO;
  {
    NSEnumerator *filePathEnumerator = [filePaths objectEnumerator];
    NSString *filePath;
    while ((filePath = [filePathEnumerator nextObject]) != nil)
      {
        if (![filePath length])
          continue;
        NSString *absolute =
            [filePath isAbsolutePath]
                ? filePath
                : [[self projectDirectoryPath]
                      stringByAppendingPathComponent: filePath];
        absolute = [absolute stringByStandardizingPath];
        if ([self isProjectCenterProject]
            && ([[absolute pathExtension] isEqual: @"pcproj"] ||
                [[absolute lastPathComponent] isEqual: @"PC.project"])
            && [[[absolute stringByDeletingLastPathComponent] pathExtension]
                isEqual: @"subproj"])
          absolute = [absolute stringByDeletingLastPathComponent];
        if ([self isProjectCenterProject]
            && ([absolute isEqual: _projectPath] ||
                [absolute isEqual: [self projectDirectoryPath]]))
          continue;
        if (!absolute || [knownPaths containsObject: absolute])
          continue;
        NSString *root =
            [[self projectDirectoryPath] stringByAppendingString: @"/"];
        BOOL local = root && [absolute hasPrefix: root];
        NSString *storedPath
            = local ? [absolute substringFromIndex: [root length]] : absolute;
        PBXFileReference *fileRef =
            [[PBXFileReference alloc] initWithPath: storedPath];
        [fileRef setSourceTree: local ? @"SOURCE_ROOT" : @"<absolute>"];
        if (![mainGroup children])
          [mainGroup setChildren: [NSMutableArray array]];
        [[mainGroup children] addObject: fileRef];
        [self addFileToBuildPhases: fileRef];
        RELEASE (fileRef);
        [knownPaths addObject: absolute];
        changed = YES;
      }
  }
  if (changed)
    {
      [self updateChangeCount: NSChangeDone];
      [_navigatorController projectDidChange];
    }
}

- (void) removeFileReferencesFromProject: (NSArray *)references
{
  if (![references count])
    return;
  BOOL changed = NO;
  {
    NSEnumerator *entryEnumerator =
        [[self projectFileEntries] objectEnumerator];
    NSDictionary *entry;
    while ((entry = [entryEnumerator nextObject]) != nil)
      {
        if ([references containsObject: [entry objectForKey: @"file"]])
          {
            PBXGroup *group = [entry objectForKey: @"group"];
            [[group children]
                removeObjectIdenticalTo: [entry objectForKey: @"file"]];
            changed = YES;
          }
      }
  }
  if (!changed)
    return;
  {
    NSEnumerator *targetEnumerator = [[_project targets] objectEnumerator];
    PBXTarget *target;
    while ((target = [targetEnumerator nextObject]) != nil)
      {
        NSEnumerator *phaseEnumerator =
            [[target buildPhases] objectEnumerator];
        PBXBuildPhase *phase;
        while ((phase = [phaseEnumerator nextObject]) != nil)
          {
            NSEnumerator *fileEnumerator =
                [[NSArray arrayWithArray: [phase files] ?: [NSArray array]]
                    objectEnumerator];
            PBXBuildFile *file;
            while ((file = [fileEnumerator nextObject]) != nil)
              if ([references containsObject: [file fileRef]])
                [[phase files] removeObjectIdenticalTo: file];
          }
      }
  }
  [self updateChangeCount: NSChangeDone];
  [_navigatorController projectDidChange];
}

/* Detach the subtree, preserving references still used elsewhere in the project. */
- (void) removeGroupFromProject: (PBXGroup *)group
{
  if (!group || group == [_project mainGroup]
      || group == [_project productRefGroup] || [self isDirectoryProject])
    return;
  NSMutableArray *pending =
      [NSMutableArray arrayWithObject: [_project mainGroup]];
  PBXGroup *parent = nil;
  while ([pending count] && !parent)
    {
      PBXGroup *candidate = [pending lastObject];
      [pending removeLastObject];
      NSEnumerator *children = [[candidate children] objectEnumerator];
      id child;
      while ((child = [children nextObject]))
        {
          if (child == group)
            parent = candidate;
          else if ([child isKindOfClass: [PBXGroup class]])
            [pending addObject: child];
        }
    }
  if (!parent)
    return;
  NSMutableArray *groups = [NSMutableArray arrayWithObject: group];
  NSMutableArray *references = [NSMutableArray array];
  NSUInteger index;
  for (index = 0; index < [groups count]; index++)
    {
      NSEnumerator *children =
          [[[groups objectAtIndex: index] children] objectEnumerator];
      id child;
      while ((child = [children nextObject]))
        {
          if ([child isKindOfClass: [PBXGroup class]])
            [groups addObject: child];
          else if ([child isKindOfClass: [PBXFileReference class]])
            [references addObject: child];
        }
    }
  [[parent children] removeObjectIdenticalTo: group];
  NSEnumerator *entries = [[self projectFileEntries] objectEnumerator];
  NSDictionary *entry;
  while ((entry = [entries nextObject]))
    [references removeObjectIdenticalTo: [entry objectForKey: @"file"]];
  NSEnumerator *targets = [[_project targets] objectEnumerator];
  PBXTarget *target;
  while ((target = [targets nextObject]))
    {
      [[target fileSystemSynchronizedGroups] removeObjectsInArray: groups];
      NSEnumerator *phases = [[target buildPhases] objectEnumerator];
      PBXBuildPhase *phase;
      while ((phase = [phases nextObject]))
        {
          NSEnumerator *files =
              [[NSArray arrayWithArray: [phase files]] objectEnumerator];
          PBXBuildFile *file;
          while ((file = [files nextObject]))
            if ([references containsObject: [file fileRef]])
              [[phase files] removeObjectIdenticalTo: file];
        }
    }
  [self updateChangeCount: NSChangeDone];
  [_navigatorController projectDidChange];
}

- (void) removeFileReferenceFromProject: (PBXFileReference *)reference
{
  if (reference)
    [self removeFileReferencesFromProject: [NSArray arrayWithObject: reference]];
}

- (void) removeFilesFromProject: (NSArray *)filePaths
{
  NSMutableSet *paths = [NSMutableSet set];
  {
    NSEnumerator *pathEnumerator = [filePaths objectEnumerator];
    NSString *path;
    while ((path = [pathEnumerator nextObject]) != nil)
      {
        if (![path length])
          continue;
        NSString *absolute = [path isAbsolutePath]
                                 ? path
                                 : [[self projectDirectoryPath]
                                       stringByAppendingPathComponent: path];
        if (absolute)
          [paths addObject: [absolute stringByStandardizingPath]];
      }
  }
  NSMutableArray *references = [NSMutableArray array];
  {
    NSEnumerator *entryEnumerator =
        [[self projectFileEntries] objectEnumerator];
    NSDictionary *entry;
    while ((entry = [entryEnumerator nextObject]) != nil)
      if ([entry objectForKey: @"path"] &&
          [paths containsObject: [entry objectForKey: @"path"]])
        [references addObject: [entry objectForKey: @"file"]];
  }
  [self removeFileReferencesFromProject: references];
}

- (BOOL) addGroupToProject: (NSString *)groupName
{
  if (_directoryProject)
    {
      if (![groupName length]
          || ![[groupName lastPathComponent] isEqual: groupName] ||
          [groupName isEqual: @"."] || [groupName isEqual: @".."])
        return NO;
      BOOL created = [[NSFileManager defaultManager]
                createDirectoryAtPath:
                    [_projectPath stringByAppendingPathComponent: groupName]
          withIntermediateDirectories: NO
                           attributes: nil
                                error: NULL];
      if (created)
        [self refreshDirectoryFiles];
      return created;
    }
  if ([self isProjectCenterProject] || ![_project mainGroup]
      || ![groupName length])
    {
      return NO;
    }

  PBXGroup *newGroup = [[PBXGroup alloc] init];
  [newGroup setName: groupName];

  PBXGroup *mainGroup = [_project mainGroup];
  NSMutableArray *children = [mainGroup children];

  if (children == nil)
    {
      children = [NSMutableArray array];
      [mainGroup setChildren: children];
    }
  [children addObject: newGroup];

  [self updateChangeCount: NSChangeDone];
  [_navigatorController projectDidChange];
  RELEASE (newGroup);
  return YES;
}

- (void) addFileToBuildPhases: (PBXFileReference *)fileRef
{
  NSString *extension = [[[fileRef path] pathExtension] lowercaseString];
  NSArray *targets = [_project targets];

  NSEnumerator *targetEnum = [targets objectEnumerator];
  PBXTarget *target;

  while ((target = [targetEnum nextObject]) != nil)
    {
      NSEnumerator *phaseEnum = [[target buildPhases] objectEnumerator];
      PBXBuildPhase *phase = nil;
      PBXBuildPhase *destinationPhase = nil;

      if ([extension isEqualToString: @"m"] || [extension isEqualToString: @"mm"]
          || [extension isEqualToString: @"c"] ||
          [extension isEqualToString: @"cpp"] ||
          [extension isEqualToString: @"cc"] ||
          [extension isEqualToString: @"cp"] ||
          [extension isEqualToString: @"cxx"] ||
          [extension isEqualToString: @"c++"])
        {
          while ((phase = [phaseEnum nextObject]) != nil)
            {
              if ([phase isKindOfClass: [PBXSourcesBuildPhase class]])
                {
                  destinationPhase = phase;
                  break;
                }
            }
        }
      else if ([extension isEqualToString: @"xib"] ||
               [extension isEqualToString: @"nib"] ||
               [extension isEqualToString: @"plist"] ||
               [extension isEqualToString: @"png"])
        {
          while ((phase = [phaseEnum nextObject]) != nil)
            {
              if ([phase isKindOfClass: [PBXResourcesBuildPhase class]])
                {
                  destinationPhase = phase;
                  break;
                }
            }
        }

      if (destinationPhase != nil)
        {
          PBXBuildFile *buildFile = [[PBXBuildFile alloc] init];
          NSMutableArray *files = [destinationPhase files];

          if (files == nil)
            {
              files = [NSMutableArray array];
              [destinationPhase setFiles: files];
            }
          [buildFile setFileRef: fileRef];
          [files addObject: buildFile];
          RELEASE (buildFile);
        }
    }
}

- (YCodeDependencyEditor *) dependencyEditor
{
  return _dependencyEditor;
}

- (void) showUMLDiagram
{
  if (!_umlDiagram)
    _umlDiagram = [[YCodeUMLDiagram alloc] initWithProject: self];
  [_umlDiagram show];
}

- (void) showDependencies
{
  if (!_dependencyEditor)
    _dependencyEditor = [[YCodeDependencyEditor alloc] initWithProject: self];
  [_dependencyEditor show];
}

- (void) showSettingsForTarget: (NSString *)identifier
{
  if (!_buildSettingsEditor)
    _buildSettingsEditor = [[YCodeProjectSettings alloc] initWithProject: self];
  [_buildSettingsEditor showTarget: identifier];
}

- (void) showBuildSettings
{
  if ([self isProjectCenterProject])
    {
      [self showGNUstepInspector];
      return;
    }
  if (![[_projectPath pathExtension] isEqual: @"xcodeproj"])
    return;
  if (!_buildSettingsEditor)
    _buildSettingsEditor = [[YCodeProjectSettings alloc] initWithProject: self];
  [_buildSettingsEditor show];
}

#pragma mark - Settings

- (NSMutableDictionary *) settings
{
  return _settings;
}

- (void) setSettings: (NSMutableDictionary *)settings
{
  ASSIGN (_settings, settings);
}

#pragma mark - File Watching

- (void) directoryChanged: (NSNotification *)notification
{
  YCodeFileWatcher *watcher = [notification object];
  if (!_watchingDirectories ||
      [_directoryWatchers objectForKey: [watcher directory]] != watcher)
    return;
  NSArray *directories = [[notification userInfo] objectForKey: @"directories"];
  if ([directories count])
    [_changedDirectories addObjectsFromArray: directories];
  else
    [_changedDirectories addObject: [watcher directory]];
  if (_directoryRefreshPending)
    return;
  _directoryRefreshPending = YES;
  [self performSelector: @selector (refreshChangedDirectoryFiles)
             withObject: nil
             afterDelay: 0.1];
}

- (void) fileWatchingPreferencesChanged: (NSNotification *)notification
{
  if (!_fileWatchingRequested)
    return;
  if ([YCodePreferences fileWatchingEnabled])
    [self startWatchingFiles];
  else
    {
      [self stopWatchingFiles];
      _fileWatchingRequested = YES;
    }
}

- (void) startWatchingFiles
{
  _fileWatchingRequested = YES;
  _watchingDirectories
      = _directoryProject && [YCodePreferences fileWatchingEnabled];
  if (_directoryProject)
    [self refreshDirectoryFiles];
  [_editorController startWatchingFiles];
}

- (void) stopWatchingFiles
{
  _fileWatchingRequested = NO;
  _watchingDirectories = NO;
  _directoryRefreshPending = NO;
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (refreshChangedDirectoryFiles)
                                             object: nil];
  [[_directoryWatchers allValues] makeObjectsPerformSelector: @selector (stop)];
  [_directoryWatchers removeAllObjects];
  [_changedDirectories removeAllObjects];
  [_editorController stopWatchingFiles];
}

@end
