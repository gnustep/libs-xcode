/*
   Project: Ycode

   Copyright (C) 2026 Free Software Foundation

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

#ifndef YCODE_WORKSPACE_H
#define YCODE_WORKSPACE_H
#import "YCodeProject.h"

NSArray *YCWaves (NSArray *nodes, NSDictionary *links);

@interface YCodeProject (Workspace)
+ (BOOL) createWorkspace: (NSString *)path
               projects: (NSArray *)projects
                  error: (NSError **)error;
- (BOOL) isWorkspace;
- (NSString *) workspaceGraphPath;
- (NSArray *) workspaceProjects;
- (NSDictionary *) workspaceLinks;
- (NSString *) workspaceMember: (NSString *)node;
- (NSString *) workspaceRulesForConfiguration: (NSString *)configuration
                                       clean: (BOOL)clean;
@end
#endif
