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

#ifndef _YCodeXcodeBackend_h_
#define _YCodeXcodeBackend_h_

#import "YCodeBuildSystem.h"

@interface YCodeXcodeBackend : NSObject
{
  YCodeBuildSystem *_owner; /* Non-retained back reference. */
}

- (id) initWithOwner: (YCodeBuildSystem *)owner;
- (NSString *) xcodeCommand;
- (BOOL) buildWithXcode;
- (BOOL) cleanWithXcode;
- (BOOL) testWithXcode;
- (BOOL) archiveWithXcode;
@end
#endif
