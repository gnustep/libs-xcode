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

#ifndef _YCodeBuildSystemPrivate_h_
#define _YCodeBuildSystemPrivate_h_

#import "YCodeBuildSystem.h"
@class PBXNativeTarget;
@interface YCodeBuildSystem (Commands)
- (BOOL) runCommand: (NSString *)command withArguments: (NSArray *)arguments;
- (PBXNativeTarget *) runnableTarget;
- (BOOL) runAfterBuild;
- (void) reportError: (NSString *)message;
- (void) commandFinished: (int)status interrupted: (BOOL)interrupted;
- (void) receivedData: (NSData *)data error: (BOOL)isError;
@end
#endif
