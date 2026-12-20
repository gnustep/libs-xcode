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

#import "YCodeProjectCenterExporter.h"
#import "YCodeBuildSystem.h"
#import "YCodeProjectPersistence.h"
#import <XCode/XCode.h>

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

@implementation YCodeProjectCenterExporter

- (id) initWithOwner: (YCodeProject *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (BOOL) exportProjectCenterToPath: (NSString *)path error: (NSError **)error
{
  PBXNativeTarget *target = nil;
  NSArray *targets = [[_owner project] targets];
  {
    NSEnumerator *candidateEnumerator = [targets objectEnumerator];
    PBXNativeTarget *candidate;
    while ((candidate = [candidateEnumerator nextObject]) != nil)
      if ([[candidate name] isEqual: [[_owner buildSystem] targetName]])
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
      || ([_owner isProjectCenterProject] &&
          [[path stringByStandardizingPath]
              isEqual: [[_owner projectPath] stringByStandardizingPath]]))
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
  NSDictionary *metadata =
      [[_owner settings] objectForKey: @"ProjectCenterMetadata"];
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
  [entries addObjectsFromArray: [_owner projectFileEntries]];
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
                      : [[_owner projectDirectoryPath]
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

@end
