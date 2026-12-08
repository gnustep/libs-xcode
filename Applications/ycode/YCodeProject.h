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

#ifndef _YCODEPROJECT_H_
#define _YCODEPROJECT_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class YCodeProjectNavigatorController;
@class YCodeEditorController;
@class YCodeBuildSystem;
@class PBXProject;
@class PBXGroup;
@class PBXContainer;
@class PBXFileReference;

@interface YCodeProject : NSDocument
{
  BOOL _directoryProject;
  NSMutableDictionary *_directoryWatchers;
  NSMutableDictionary *_directoryGroups;
  NSMutableSet *_changedDirectories;
  BOOL _watchingDirectories;
  BOOL _fileWatchingRequested;
  BOOL _directoryRefreshPending;
  PBXProject *_project;
  PBXContainer *_container;
  NSString *_projectPath;

  // Controllers
  YCodeProjectNavigatorController *_navigatorController;
  YCodeEditorController *_editorController;
  YCodeBuildSystem *_buildSystem;

  // Project settings
  NSMutableDictionary *_settings;
}

/** Supported target kinds for the new-project accessory view. */
+ (NSArray *) newProjectTypes;
+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type;
/** Create the selected target kind in Xcode or ProjectCenter format. */
+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType;

/** Whether UIKit development files exist in the active build environment. */
+ (BOOL) supportsUIKitApplications;
+ (BOOL) supportsUIKitApplicationsInFormat: (NSString *)format;
/** Create an application using AppKit (default) or UIKit in the active build environment. */
+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType
                    applicationFramework: (NSString *)applicationFramework;

/**
 * Project access
 */
- (PBXProject *) project;
- (void) setProject: (PBXProject *)project;
- (PBXContainer *) container;
- (void) setContainer: (PBXContainer *)container;

/**
 * Project path management
 */
- (NSString *) projectPath;
- (void) setProjectPath: (NSString *)path;
- (NSString *) projectDirectoryPath;
/** Open a directory containing GNUmakefile, makefile, or Makefile. */
+ (BOOL) isMakeProjectDirectory: (NSString *)path;
+ (BOOL) isProjectDirectory: (NSString *)path;
/* File references for display; synchronized listings are never serialized. */
- (NSArray *) navigatorChildrenForGroup: (PBXGroup *)group
                                atPath: (NSString *)path;
- (BOOL) isDirectoryProject;
- (BOOL) canCreateSettingsFile;
- (NSString *) settingsExecutablePath;
- (BOOL) createSettingsFile: (NSError **)error;
/** Create an empty buildtool configuration without replacing an existing file. */
- (BOOL) createBuildtoolConfiguration: (NSError **)error;
- (void) refreshDirectoryFiles;

/**
 * Controllers
 */
- (YCodeProjectNavigatorController *) navigatorController;
- (YCodeEditorController *) editorController;
- (YCodeBuildSystem *) buildSystem;

/**
 * Project operations
 */
- (BOOL) buildProject;
- (BOOL) cleanProject;
- (BOOL) runProject;
- (BOOL) saveProjectToPath: (NSString *)path;
/** Export the selected target as a ProjectCenter package without changing this document. */
- (BOOL) exportProjectCenterToPath: (NSString *)path error: (NSError **)error;

/**
 * File management
 */
- (NSArray *) projectFileEntries;
- (void) addFilesToProject: (NSArray *)filePaths;
- (void) removeFilesFromProject: (NSArray *)filePaths;
/** Remove a reference and its build-phase entries, preserving the file on disk. */
- (void) removeFileReferenceFromProject: (PBXFileReference *)reference;
- (void) removeGroupFromProject: (PBXGroup *)group;
- (BOOL) addGroupToProject: (NSString *)groupName;

/**
 * Project settings
 */
- (NSMutableDictionary *) settings;
- (void) setSettings: (NSMutableDictionary *)settings;

/**
 * File watching
 */
- (void) startWatchingFiles;
- (void) stopWatchingFiles;

/**
 * Project conversion
 */
- (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
                                     fromPath: (NSString *)path;
- (PBXContainer *) loadProjectCenterProject: (NSDictionary *)projectDict
                                  fromPath: (NSString *)path;

@end

#endif // _YCODEPROJECT_H_
