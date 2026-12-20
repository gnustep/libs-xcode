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

#import "YCodeXcodeBackend.h"
#import "YCodeBuildSystemPrivate.h"
#import "YCodeProject.h"
#import <XCode/PBXNativeTarget.h>

@implementation YCodeXcodeBackend

- (id) initWithOwner: (YCodeBuildSystem *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (NSString *) xcodeCommand
{
#ifdef GNUSTEP
  return @"buildtool";
#else
  return @"xcodebuild";
#endif
}

- (BOOL) buildWithXcode
{
  NSString *projectPath = [[_owner project] projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: [_owner buildConfiguration]];

  NSString *target = [_owner targetName];
  if ([_owner runAfterBuild] && !target && ![_owner scheme])
    target = [[_owner runnableTarget] name];
  if (target)
    {
      [arguments addObject: @"-target"];
      [arguments addObject: target];
    }
  if ([_owner scheme])
    {
      [arguments addObject: @"-scheme"];
      [arguments addObject: [_owner scheme]];
    }

  [arguments addObject: @"build"];

  return [_owner runCommand: [self xcodeCommand] withArguments: arguments];
}

- (BOOL) cleanWithXcode
{
  NSString *projectPath = [[_owner project] projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: [_owner buildConfiguration]];
  [arguments addObject: @"clean"];

  return [_owner runCommand: [self xcodeCommand] withArguments: arguments];
}

- (BOOL) testWithXcode
{
  NSString *projectPath = [[_owner project] projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: [_owner buildConfiguration]];
  if ([_owner scheme])
    [arguments
        addObjectsFromArray: [NSArray arrayWithObjects: @"-scheme",
                                                      [_owner scheme], nil]];
  if ([_owner targetName])
    [arguments
        addObjectsFromArray: [NSArray arrayWithObjects: @"-target",
                                                      [_owner targetName],
                                                      nil]];
  [arguments addObject: @"test"];

  return [_owner runCommand: [self xcodeCommand] withArguments: arguments];
}

- (BOOL) archiveWithXcode
{
  NSString *projectPath = [[_owner project] projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: @"Release"];
  [arguments addObject: @"archive"];

  return [_owner runCommand: [self xcodeCommand] withArguments: arguments];
}

@end
