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

#import "YCodeProjectFileManager.h"
#import "YCodeProjectNavigatorController.h"
#import <XCode/XCode.h>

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

@implementation YCodeProjectFileManager

- (id) initWithOwner: (YCodeProject *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (NSArray *) diagramSourcePaths
{
  NSString *root = [_owner projectDirectoryPath];
  NSMutableArray *entries = [NSMutableArray array];
  YCodeCollectFileEntries ([[_owner project] mainGroup], root, root, entries,
                           _owner);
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
  NSString *root = [_owner projectDirectoryPath];
  YCodeCollectFileEntries ([[_owner project] mainGroup], root, root, entries,
                           nil);
  return entries;
}

- (void) addFilesToProject: (NSArray *)filePaths
{
  if ([_owner isDirectoryProject])
    {
      [_owner refreshDirectoryFiles];
      return;
    }
  PBXGroup *mainGroup = [[_owner project] mainGroup];
  if (!mainGroup || ![filePaths count])
    return;
  NSMutableSet *knownPaths = [NSMutableSet set];
  {
    NSEnumerator *entryEnumerator =
        [[_owner projectFileEntries] objectEnumerator];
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
                : [[_owner projectDirectoryPath]
                      stringByAppendingPathComponent: filePath];
        absolute = [absolute stringByStandardizingPath];
        if ([_owner isProjectCenterProject]
            && ([[absolute pathExtension] isEqual: @"pcproj"] ||
                [[absolute lastPathComponent] isEqual: @"PC.project"])
            && [[[absolute stringByDeletingLastPathComponent] pathExtension]
                isEqual: @"subproj"])
          absolute = [absolute stringByDeletingLastPathComponent];
        if ([_owner isProjectCenterProject]
            && ([absolute isEqual: [_owner projectPath]] ||
                [absolute isEqual: [_owner projectDirectoryPath]]))
          continue;
        if (!absolute || [knownPaths containsObject: absolute])
          continue;
        NSString *root =
            [[_owner projectDirectoryPath] stringByAppendingString: @"/"];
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
      [_owner updateChangeCount: NSChangeDone];
      [[_owner navigatorController] projectDidChange];
    }
}

- (void) removeFileReferencesFromProject: (NSArray *)references
{
  if (![references count])
    return;
  BOOL changed = NO;
  {
    NSEnumerator *entryEnumerator =
        [[_owner projectFileEntries] objectEnumerator];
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
    NSEnumerator *targetEnumerator =
        [[[_owner project] targets] objectEnumerator];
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
  [_owner updateChangeCount: NSChangeDone];
  [[_owner navigatorController] projectDidChange];
}

/* Detach the subtree, preserving references still used elsewhere in the project. */
- (void) removeGroupFromProject: (PBXGroup *)group
{
  if (!group || group == [[_owner project] mainGroup]
      || group == [[_owner project] productRefGroup] ||
      [_owner isDirectoryProject])
    return;
  NSMutableArray *pending =
      [NSMutableArray arrayWithObject: [[_owner project] mainGroup]];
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
  NSEnumerator *entries = [[_owner projectFileEntries] objectEnumerator];
  NSDictionary *entry;
  while ((entry = [entries nextObject]))
    [references removeObjectIdenticalTo: [entry objectForKey: @"file"]];
  NSEnumerator *targets = [[[_owner project] targets] objectEnumerator];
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
  [_owner updateChangeCount: NSChangeDone];
  [[_owner navigatorController] projectDidChange];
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
                                 : [[_owner projectDirectoryPath]
                                       stringByAppendingPathComponent: path];
        if (absolute)
          [paths addObject: [absolute stringByStandardizingPath]];
      }
  }
  NSMutableArray *references = [NSMutableArray array];
  {
    NSEnumerator *entryEnumerator =
        [[_owner projectFileEntries] objectEnumerator];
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
  if ([_owner isDirectoryProject])
    {
      if (![groupName length]
          || ![[groupName lastPathComponent] isEqual: groupName] ||
          [groupName isEqual: @"."] || [groupName isEqual: @".."])
        return NO;
      BOOL created = [[NSFileManager defaultManager]
                createDirectoryAtPath:
                    [[_owner projectPath]
                        stringByAppendingPathComponent: groupName]
          withIntermediateDirectories: NO
                           attributes: nil
                                error: NULL];
      if (created)
        [_owner refreshDirectoryFiles];
      return created;
    }
  if ([_owner isProjectCenterProject] || ![[_owner project] mainGroup]
      || ![groupName length])
    {
      return NO;
    }

  PBXGroup *newGroup = [[PBXGroup alloc] init];
  [newGroup setName: groupName];

  PBXGroup *mainGroup = [[_owner project] mainGroup];
  NSMutableArray *children = [mainGroup children];

  if (children == nil)
    {
      children = [NSMutableArray array];
      [mainGroup setChildren: children];
    }
  [children addObject: newGroup];

  [_owner updateChangeCount: NSChangeDone];
  [[_owner navigatorController] projectDidChange];
  RELEASE (newGroup);
  return YES;
}

- (void) addFileToBuildPhases: (PBXFileReference *)fileRef
{
  NSString *extension = [[[fileRef path] pathExtension] lowercaseString];
  NSArray *targets = [[_owner project] targets];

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

@end
