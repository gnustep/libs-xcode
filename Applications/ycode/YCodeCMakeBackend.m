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

#import "YCodeCMakeBackend.h"
#import "YCodeBuildSystemPrivate.h"

@implementation YCodeCMakeBackend

- (id) initWithOwner: (YCodeBuildSystem *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (NSArray *) cmakeBuildArguments
{
  NSMutableArray *arguments = [NSMutableArray
      arrayWithObjects: @"--build", @"build", @"--config",
                       [_owner buildConfiguration] ?: @"Debug", nil];
  if ([[_owner targetName] length])
    [arguments
        addObjectsFromArray: [NSArray arrayWithObjects: @"--target",
                                                      [_owner targetName],
                                                      nil]];
  return arguments;
}

- (BOOL) buildWithCMake
{
  return [_owner
         runCommand: @"cmake"
      withArguments: [NSArray
                        arrayWithObjects: @"-S", @".", @"-B", @"build",
                                         @"-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
                                         [@"-DCMAKE_BUILD_TYPE="
                                             stringByAppendingString:
                                                 [_owner buildConfiguration]
                                                     ?: @"Debug"],
                                         nil]];
}

- (BOOL) cleanWithCMake
{
  return [_owner
         runCommand: @"cmake"
      withArguments: [NSArray arrayWithObjects: @"--build", @"build",
                                              @"--target", @"clean", nil]];
}

@end
