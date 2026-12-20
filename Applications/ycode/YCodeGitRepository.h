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

#ifndef _YCodeGitRepository_h_
#define _YCodeGitRepository_h_

#import <Foundation/Foundation.h>

@interface YCodeGitRepository : NSObject
{
  NSArray *_remotes;
  NSString *_branchSummary;
  NSString *_pushURL;
  NSArray *_entries;
  NSString *_directory;
  NSString *_root;
}

- (id) initWithDirectory: (NSString *)directory;
- (void) updateMetadata: (NSString *)output;
- (void) updateRemotes: (NSString *)output;
- (void) setPushURL: (NSString *)output;
- (void) setRoot: (NSString *)root;
- (void) setEntries: (NSArray *)entries;
- (NSArray *) remotes;
- (NSString *) branchSummary;
- (NSString *) pushURL;
- (NSArray *) entries;
- (NSString *) directory;
- (NSString *) root;
+ (NSString *) branchForDirectory: (NSString *)directory;
@end
#endif
