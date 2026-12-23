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

#import <Foundation/NSOperation.h>

#import "PBXCommon.h"
#import "PBXSourcesBuildPhase.h"
#import "PBXFileReference.h"
#import "PBXBuildFile.h"
#import "GSXCBuildOperation.h"
#import "GSXCBuildDatabase.h"

@implementation PBXSourcesBuildPhase

- (id) init
{
  if ((self = [super init]) != nil)
    {
      _cpus = [[NSProcessInfo processInfo] processorCount];
      _queue = [[NSOperationQueue alloc] init];
      [_queue setMaxConcurrentOperationCount: _cpus];
    }
  return self;
}

- (void) dealloc
{
  RELEASE (_queue);
  [super dealloc];
}

- (BOOL) build
{
  GSXCBuildContext *ctx = [GSXCBuildContext sharedBuildContext];
  NSDictionary *config = [ctx config];
  GSXCBuildDatabase *db = [_target database];
  NSArray *files = _files;
  id file = nil;
  NSUInteger i = 1;
  NSMutableArray *ops = [NSMutableArray array];
  NSEnumerator *en = nil;
  NSString *buildType = [config objectForKey: @"buildType"];

  NSDebugLog (@"config = %@", config);
  if ([buildType isEqualToString: @"linear"] == YES
      || buildType == nil) // linear is the default
    {
      [_queue setMaxConcurrentOperationCount: 1];
    }
  else if ([buildType isEqualToString: @"parallel"] == YES)
    {
      NSString *mct = [config objectForKey: @"maxConcurrentOperationCount"];

      if (mct != nil)
        {
          NSUInteger t = [mct intValue];

          if (t > 0)
            {
              _cpus = t;
              [_queue setMaxConcurrentOperationCount: _cpus];
            }
        }

      xcprintf ("\t* Parallel build using %ld CPUs...\n", _cpus);
    }

  xcputs ("=== Executing Sources Build Phase");

  // Use the new allFiles method which includes files from groups
  NSArray *allFiles = [self allFiles];

  // Check if we should use the database instead
  BOOL usingSynchronizedGroups = NO;
  NSArray *synchronizedFiles = [_target synchronizedSources];
  if ([synchronizedFiles count] > 0)
    {
      usingSynchronizedGroups = YES;
      xcputs (
          [[NSString stringWithFormat: @"%s+++ Using synchronized group...%s",
                                      YELLOW, RESET] cString]);
    }

  // if the database is present use it's list of files...
  if (db != nil && !usingSynchronizedGroups
      && ![[[[NSProcessInfo processInfo] environment]
          objectForKey: @"YCODE_CDB_FRAGMENTS"] length])
    {
      if ([db isEmpty])
        {
          xcputs ("\t++++ No files modified, nothing to build. ++++\n");
          // The linker still needs the complete list of existing objects.
          return [self link];
        }

      files = [db files];
    }
  else
    {
      // Use all files from groups and regular files
      files = allFiles;
    }

  en = [files objectEnumerator];
  while ((file = [en nextObject]) != nil)
    {
      NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
      GSXCBuildOperation *op = [GSXCBuildOperation operationWithFile: file];

      [file setTarget: _target];
      [file setTotalFiles: [files count]];
      [file setCurrentFile: i];
      [ops addObject: op];

      i++;

      RELEASE (p);
    }

  // Handle the error...
  NS_DURING
  {
    [_queue addOperations: ops waitUntilFinished: YES];
  }
  NS_HANDLER
  {
    [_queue cancelAllOperations];
    NSLog (@"Compilation halted: %@", [localException reason]);
    return NO;
  }
  NS_ENDHANDLER;

  xcputs ("=== Sources Build Phase Completed");

  // A failed compiler may leave an object from a previous build in place.
  en = [ops objectEnumerator];
  GSXCBuildOperation *operation;
  while ((operation = [en nextObject]) != nil)
    {
      if (![operation succeeded])
        return NO;
    }

  return [self link];
}

- (BOOL) generate
{
  xcputs ("=== Generating using Sources Build Phase");

  // Use the new allFiles method to include files from groups
  NSArray *allFiles = [self allFiles];
  NSEnumerator *en = [allFiles objectEnumerator];
  id file = nil;
  BOOL result = YES;

  while ((file = [en nextObject]) != nil && result)
    {
      [file setTarget: _target];
      result = [file generate];
    }
  xcputs ("=== Sources Build Phase generation completed");

  return result;
}

// Override filesFromGroups to only return source files for PBXSourcesBuildPhase
- (NSArray *) filesFromGroups
{
  NSMutableArray *result = [NSMutableArray array];

  if (_target != nil)
    {
      // Only get source files for the sources build phase
      NSArray *synchronizedSources = [_target synchronizedSources];
      if (synchronizedSources != nil)
        {
          [result addObjectsFromArray: synchronizedSources];
        }
    }

  return result;
}

- (BOOL) link
{
  GSXCBuildDatabase *db = [_target database];
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  NSString *of = (db != nil) ? nil : [context objectForKey: @"OUTPUT_FILES"];
  NSString *outputFiles = (of == nil) ? @"" : of;
  PBXBuildFile *file = nil;
  BOOL result = YES;
  NSString *buildDir = @"./build";
  NSEnumerator *en = nil; // [_files objectEnumerator];
  NSFileManager *mgr = [NSFileManager defaultManager];

  buildDir = [buildDir stringByAppendingPathComponent: [_target name]];

  // Use the new allFiles method to include files from groups
  NSArray *allFiles = [self allFiles];
  en = [allFiles objectEnumerator];

  xcputs ("=== Executing Sources Build Phase (LINK)");
  while ((file = [en nextObject]) != nil && result)
    {
      PBXFileReference *fr = [file fileRef];
      NSString *fileName = [[fr path] lastPathComponent];
      NSString *outputPath = [buildDir
          stringByAppendingPathComponent: [fileName
                                             stringByAppendingString: @".o"]];

      outputFiles = [[outputFiles
          stringByAppendingString: [NSString
                                      stringWithFormat: @"'%@'", outputPath]]
          stringByAppendingString: @" "];

      // NSLog(@"name = %@", [fr path]);
      xcprintf ("\t+ Collecting %s%s%s%s ... ", BOLD, MAGENTA,
                [outputPath cString], RESET);

      if ([mgr fileExistsAtPath: outputPath] == YES)
        {
          xcprintf ("%s%sfound%s\n", BOLD, GREEN, RESET);
        }
      else
        {
          xcprintf ("%s%smissing%s\n", BOLD, RED, RESET);
          result = NO;
          break;
        }
    }

  [context setObject: outputFiles forKey: @"OUTPUT_FILES"];
  // NSLog(@"Output files %@", outputFiles);
  xcputs ("=== Sources Build Phase Completed (LINK)");

  return result;
}

@end
