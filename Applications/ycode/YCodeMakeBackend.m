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

#import "YCodeMakeBackend.h"
#import "YCodeBuildSystemPrivate.h"
#import "YCodeProject.h"

@implementation YCodeMakeBackend

- (id) initWithOwner: (YCodeBuildSystem *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (NSArray *) makeArgumentsForSetting: (NSString *)key
                       defaultTarget: (NSString *)fallback
{
  NSMutableArray *arguments = [NSMutableArray array];
  BOOL makeProject = [[_owner project] isDirectoryProject] ||
                     [[_owner project] isProjectCenterProject];
  id target
      = makeProject ? [[[_owner project] settings] objectForKey: key] : nil;
  if (makeProject && [key isEqual: @"BuildTarget"] &&
      [[_owner targetName] length]
      && ([[_owner project] isDirectoryProject] ||
          [[[_owner project] buildTargetNames]
              containsObject: [_owner targetName]]))
    target = [_owner targetName];
  if (![target isKindOfClass: [NSString class]] || ![target length])
    target = fallback;
  if (target)
    {
      [arguments addObject: @"--"];
      [arguments addObject: target];
    }
  return arguments;
}

- (BOOL) buildWithMake
{
  return [_owner runCommand: @"make"
              withArguments: [self makeArgumentsForSetting: @"BuildTarget"
                                            defaultTarget: nil]];
}

- (BOOL) buildWithGNUMake
{
  NSMutableArray *arguments = [NSMutableArray array];
  NSUInteger jobs = [[NSProcessInfo processInfo] activeProcessorCount];
  if (jobs < 1)
    jobs = 1;
  [arguments
      addObject: [NSString stringWithFormat: @"-j%lu", (unsigned long)jobs]];
  if ([[_owner buildConfiguration] isEqual: @"Debug"])
    [arguments addObject: @"debug=yes"];
  else if ([[_owner buildConfiguration] isEqual: @"Release"])
    [arguments addObject: @"debug=no"];
  [arguments addObjectsFromArray: [self makeArgumentsForSetting: @"BuildTarget"
                                                 defaultTarget: nil]];
  return [_owner runCommand: @"make" withArguments: arguments];
}

- (BOOL) cleanWithMake
{
  return [_owner runCommand: @"make"
              withArguments: [self makeArgumentsForSetting: @"CleanTarget"
                                            defaultTarget: @"clean"]];
}

- (BOOL) cleanWithGNUMake
{
  return [_owner runCommand: @"make"
              withArguments: [self makeArgumentsForSetting: @"CleanTarget"
                                            defaultTarget: @"clean"]];
}

- (BOOL) testWithMake
{
  return
      [_owner runCommand: @"make"
           withArguments: [self makeArgumentsForSetting: @"TestTarget"
                                         defaultTarget: [_owner hasGNUmakefile]
                                                           ? @"check"
                                                           : @"test"]];
}

- (BOOL) archiveWithMake
{
  return [_owner runCommand: @"make"
              withArguments: [NSArray arrayWithObject: @"install"]];
}

@end
