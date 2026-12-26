/*
   Copyright (C) 2018, 2019, 2020, 2021 Free Software Foundation, Inc.

   Written by: Gregory John Casamento <greg.casamento@gmail.com>
   Date: 2022

   This file is part of the GNUstep XCode Library

   This library is free software; you can redistribute it and/or
   modify it under the terms of the GNU Lesser General Public
   License as published by the Free Software Foundation; either
   version 2 of the License, or (at your option) any later version.

   This library is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   Lesser General Public License for more details.

   You should have received a copy of the GNU Lesser General Public
   License along with this library; if not, write to the Free
   Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
   Boston, MA 02110 USA.
*/

#import "NSObject+KeyExtraction.h"
#import "PBXCoder.h"
#import "PBXTarget.h"
#import "PBXTargetDependency.h"
#import "PBXProject.h"
#import "PBXContainer.h"
#import "PBXCommon.h"
#import "NSString+PBXAdditions.h"
#import "GSXCBuildContext.h"

#ifdef _WIN32
#import "setenv.h"
#endif

#define DEBUG 1

@implementation PBXCoder

// Delegate...
- (XCAbstractDelegate *) delegate
{
  return _delegate;
}

- (void) setDelegate: (XCAbstractDelegate *)delegate
{
  _delegate = delegate; // weak since we don't retain the delegate...
}

// Methods for unarchiving a pbxproj file...
+ (id) unarchiveWithProjectFile: (NSString *)name
{
  return AUTORELEASE ([[self alloc] initWithProjectFile: name]);
}

- (id) initForReadingContentsOfFile: (NSString *)name
{
  if ((self = [super init]) != nil)
    {
      _objectCache = [[NSMutableDictionary alloc] initWithCapacity: 10];

      ASSIGN (_fileName, name);
      ASSIGN (_projectRoot, [[_fileName stringByDeletingLastPathComponent]
                                stringByDeletingLastPathComponent]);
      ASSIGN (_dictionary,
              [NSMutableDictionary dictionaryWithContentsOfFile: _fileName]);
      ASSIGN (_objects, [_dictionary objectForKey: @"objects"]);

      _parents = [[NSMutableDictionary alloc] initWithCapacity: 10];
    }
  return self;
}

- (id) initForReadingProjectFile: (NSString *)name
{
  NSString *newName = [name stringByAppendingPathComponent: @"project.pbxproj"];
  return [self initForReadingContentsOfFile: newName];
}

- (id) initWithContentsOfFile: (NSString *)name
{
  if ((self = [self initForReadingContentsOfFile: name]) != nil)
    {
      [[GSXCBuildContext sharedBuildContext] setObject: _objects
                                                forKey: @"objects"];

      setenv ("PROJECT_DIR", "./", 1);
      setenv ("PROJECT_ROOT", "./", 1);
      setenv ("SRCROOT", "./", 1);
    }
  return self;
}

- (id) initWithProjectFile: (NSString *)name
{
  NSString *newName = [name stringByAppendingPathComponent: @"project.pbxproj"];
  return [self initWithContentsOfFile: newName];
}

- (void) dealloc
{
  RELEASE (_objectCache);
  RELEASE (_fileName);
  RELEASE (_dictionary);
  RELEASE (_objects);
  RELEASE (_parents);
  DESTROY (_rootObject);

  [super dealloc];
}

- (id) unarchive
{
  return [self unarchiveFromDictionary: _dictionary];
}

- (id) unarchiveFromDictionary: (NSDictionary *)dict
{
  id object = nil;
  NSString *isaValue = [dict objectForKey: @"isa"];
  NSString *className = (isaValue == nil) ? @"PBXContainer" : isaValue;
  Class classInstance = NSClassFromString (className);

  if (classInstance == nil)
    {
      xcputs ([[NSString stringWithFormat: @"Unknown class: %@", className]
          cString]);
      return nil;
    }

  object = AUTORELEASE ([[classInstance alloc] init]);
  object = [self applyKeysAndValuesFromDictionary: dict toObject: object];

  if ([object isKindOfClass: [PBXContainer class]])
    {
      [object setObjects: _objectCache];
      [object setFilename: _fileName];
      ASSIGN (_rootObject, object);
    }

  return object;
}

- (id) unarchiveObjectForKey: (NSString *)key
{
  id obj = [_objectCache objectForKey: key];
  if (obj != nil)
    {
      return obj;
    }

  // cache the object, if it exists in objects... if not return nil
  NSDictionary *dict = [_objects objectForKey: key];
  if (dict != nil)
    {
      /* Register targets before following dependency edges. Cyclic input
       * can then be diagnosed by the planner instead of overflowing here. */
      Class targetClass = NSClassFromString ([dict objectForKey: @"isa"]);
      if ([targetClass isSubclassOfClass: [PBXTarget class]])
        {
          obj = AUTORELEASE ([[targetClass alloc] init]);
          [_objectCache setObject: obj forKey: key];
          [self applyKeysAndValuesFromDictionary: dict toObject: obj];
        }
      else
        {
          obj = [self unarchiveFromDictionary: dict];
          if (obj)
            [_objectCache setObject: obj forKey: key];
        }
    }

  return obj;
}

- (NSMutableArray *) resolveArrayMembers: (NSArray *)array
{
  NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity: 10];
  NSEnumerator *en = [array objectEnumerator];
  id key = nil;

  while ((key = [en nextObject]) != nil)
    {
      id obj = [self unarchiveObjectForKey: key];
      if (obj != nil)
        {
          [result addObject: obj];
        }
    }

  return result;
}

- (id) applyKeysAndValuesFromDictionary: (NSDictionary *)dict toObject: (id)object
{
  NSEnumerator *en = [dict keyEnumerator];
  NSString *key = nil;

  while ((key = [en nextObject]) != nil)
    {
      // continue if it's the isa pointer...
      if ([key isEqualToString: @"isa"])
        {
          continue;
        }

      id value = [dict objectForKey: key];
      if (value != nil)
        {
          NS_DURING
          {
            // if it's an array, resolve the indexes of the array....
            if ([value isKindOfClass: [NSArray class]])
              {
                value = [self resolveArrayMembers: value];
              }

            // search the global dictionary...
            if ([key isEqualToString: @"containerPortal"] == NO &&
                [key isEqualToString: @"remoteGlobalIDString"] == NO)
              {
                id newValue = [self unarchiveObjectForKey: value];
                if (newValue != nil)
                  {
                    value = newValue;
                  }
              }
            else
              {
                value = [_objectCache objectForKey: key];
              }

            if (value != nil)
              {
                id currentValue = [object valueForKey: key];
                // PBXGroup initializes sourceTree to <group>, but an
                // explicit tree in the project takes precedence.
                if (currentValue == nil || [key isEqual: @"sourceTree"])
                  {
                    [object setValue: value forKey: key];
                  }
              }
          }
          NS_HANDLER
          {
            xcputs ([[NSString
                stringWithFormat: @"%@, key = %@, value = %@, object = %@",
                                 [localException reason], key, value, object]
                cString]);
          }
          NS_ENDHANDLER;
        }
    }

  return object;
}

- (NSString *) projectRoot
{
  return _projectRoot;
}

- (NSString *) fileName
{
  return _fileName;
}

- (NSDictionary *) dictionary
{
  return _dictionary;
}

- (NSDictionary *) objects
{
  return _objects;
}

// Archiving methods...
+ (id) archiveWithRootObject: (id)root
{
  PBXCoder *coder = [[self alloc] initWithRootObject: root];
  return [coder archive];
}

- (id) initWithRootObject: (id)root
{
  self = [super init];
  if (self != nil)
    {
      ASSIGN (_rootObject, root);
    }
  return self;
}

- (id) archive
{
  NSDictionary *result = [_rootObject allKeysAndValues];
  if (![_rootObject isKindOfClass: [PBXContainer class]])
    return result;

  /* Key extraction omits target back-pointers and generates new IDs.
   * Reconnect local edges only after every target has its final ID. */
  NSArray *targets = [[_rootObject rootObject] targets];
  NSMutableDictionary *objects = [result objectForKey: @"objects"];
  NSString *root = [result objectForKey: @"rootObject"];
  NSArray *ids = [[objects objectForKey: root] objectForKey: @"targets"];
  if ([ids count] != [targets count])
    return result;
  NSUInteger i;
  for (i = 0; i < [targets count]; i++)
    {
      NSArray *dependencies = [[targets objectAtIndex: i] dependencies];
      NSDictionary *owner = [objects objectForKey: [ids objectAtIndex: i]];
      NSArray *edges = [owner objectForKey: @"dependencies"];
      if ([edges count] != [dependencies count])
        continue;
      NSUInteger j;
      for (j = 0; j < [dependencies count]; j++)
        {
          PBXTargetDependency *dependency = [dependencies objectAtIndex: j];
          NSUInteger index =
              [targets indexOfObjectIdenticalTo: [dependency target]];
          if (index == NSNotFound)
            continue;
          NSMutableDictionary *edge =
              [objects objectForKey: [edges objectAtIndex: j]];
          NSString *identifier = [ids objectAtIndex: index];
          [edge setObject: identifier forKey: @"target"];
          NSString *proxyID = [edge objectForKey: @"targetProxy"];
          if (proxyID)
            {
              NSMutableDictionary *proxy = [objects objectForKey: proxyID];
              [proxy setObject: root forKey: @"containerPortal"];
              [proxy setObject: identifier forKey: @"remoteGlobalIDString"];
            }
        }
    }
  return result;
}

@end
