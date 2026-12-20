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

#ifndef _YCodeProjectFileManager_h_
#define _YCodeProjectFileManager_h_

#import "YCodeProject.h"

@interface YCodeProjectFileManager : NSObject
{
  YCodeProject *_owner; /* Non-retained back reference. */
}

- (id) initWithOwner: (YCodeProject *)owner;
- (NSArray *) diagramSourcePaths;
- (NSArray *) projectFileEntries;
- (void) addFilesToProject: (NSArray *)filePaths;
- (void) removeFileReferencesFromProject: (NSArray *)references;
- (void) removeGroupFromProject: (PBXGroup *)group;
- (void) removeFileReferenceFromProject: (PBXFileReference *)reference;
- (void) removeFilesFromProject: (NSArray *)filePaths;
- (BOOL) addGroupToProject: (NSString *)groupName;
- (void) addFileToBuildPhases: (PBXFileReference *)fileRef;
@end
#endif
