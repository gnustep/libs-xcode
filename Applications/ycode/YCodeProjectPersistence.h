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

#ifndef _YCodeProjectPersistence_h_
#define _YCodeProjectPersistence_h_

#import "YCodeProject.h"
BOOL YCodeProjectSaveError (NSError **error, NSString *message);
NSString *YCodeProjectPackagePathForPath (NSString *path);
void YCodeAppendProjectFile (NSMutableDictionary *dictionary, NSString *key,
                             NSString *file);

@interface YCodeProjectPersistence : NSObject
{
  YCodeProject *_owner; /* Non-retained back reference. */
}

- (id) initWithOwner: (YCodeProject *)owner;
- (NSString *) relativeSettingsExecutable: (NSString *)path;
- (NSString *) settingsExecutablePath;
- (BOOL) createBuildtoolConfiguration: (NSError **)error;
- (BOOL) canCreateSettingsFile;
- (BOOL) saveSettingsFile: (NSError **)error;
- (BOOL) createSettingsFile: (NSError **)error;
- (NSDictionary *) projectCenterMembership: (NSDictionary *)original
                               normalized: (NSDictionary *)normalized;
- (BOOL) saveProjectCenterOrder: (NSArray *)order
                         links: (NSDictionary *)links
                         error: (NSError **)error;
- (NSArray *) subprojectPaths;
- (BOOL) saveSubprojects: (NSArray *)paths
           dependencies: (NSDictionary *)links
                  error: (NSError **)error;
- (BOOL) saveProjectToPath: (NSString *)path;
- (BOOL) saveProjectToPath: (NSString *)path error: (NSError **)error;
@end
#endif
