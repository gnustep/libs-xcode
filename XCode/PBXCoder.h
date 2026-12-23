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

#import <Foundation/Foundation.h>

@class XCAbstractDelegate;

@interface PBXCoder : NSObject
{
  // Objects...
  NSString *_fileName;
  NSString *_projectRoot;
  NSMutableDictionary *_dictionary;
  NSMutableDictionary *_objects;
  NSMutableDictionary *_objectCache;
  NSMutableDictionary *_parents;

  XCAbstractDelegate *_delegate;

  // Archiving...
  id _rootObject;
}

/**
 * Unarchives a project from the given file.
 */
+ (id) unarchiveWithProjectFile: (NSString *)name;

/**
 * Initializes the coder with the given project file, for building it:
 * the shared build context holds its objects and PROJECT_DIR,
 * PROJECT_ROOT and SRCROOT are set in the process environment.
 */
- (id) initWithProjectFile: (NSString *)name;

/**
 * Initializes the coder with the contents of the given file, for
 * building it, as -initWithProjectFile: does.
 */
- (id) initWithContentsOfFile: (NSString *)name;

/**
 * Initializes the coder with the given project file, for reading it
 * only: neither the shared build context nor the process environment
 * changes.
 */
- (id) initForReadingProjectFile: (NSString *)name;

/**
 * Initializes the coder with the contents of the given file, for
 * reading it only, as -initForReadingProjectFile: does.
 */
- (id) initForReadingContentsOfFile: (NSString *)name;

/**
 * Unarchives the project.
 */
- (id) unarchive;

/** Returns the raw project dictionary read by this coder. */
- (NSDictionary *) dictionary;

/** Returns the raw object dictionaries indexed by project object identifier. */
- (NSDictionary *) objects;

/**
 * Unarchives an object for the given key.
 */
- (id) unarchiveObjectForKey: (NSString *)key;

/**
 * Unarchives an object from the given dictionary.
 */
- (id) unarchiveFromDictionary: (NSDictionary *)dictionary;

/**
 * Resolves array members for the given array.
 */
- (NSMutableArray *) resolveArrayMembers: (NSArray *)array;

/**
 * Applies keys and values from the dictionary to the object.
 */
- (id) applyKeysAndValuesFromDictionary: (NSDictionary *)dictionary
                              toObject: (id)object;

/**
 * Returns the project root.
 */
- (NSString *) projectRoot;

/**
 * Returns the delegate for this coder.
 */
- (XCAbstractDelegate *) delegate;

/**
 * Sets the delegate for this coder.
 */
- (void) setDelegate: (XCAbstractDelegate *)delegate;

/**
 * Archives the project with the given root object.
 */
+ (id) archiveWithRootObject: (id)obj;

/**
 * Initializes the coder with the given root object.
 */
- (id) initWithRootObject: (id)obj;

/**
 * Archives the project.
 */
- (id) archive;

@end
