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
@class YCodeProjectSettings;
@class YCodeDependencyEditor;
@class YCodeUMLDiagram;
@class PBXProject;
@class PBXGroup;
@class PBXContainer;
@class PBXFileReference;

@class YCodeProjectCenterExporter;
@class YCodeProjectPersistence;
@class YCodeProjectFileManager;

/**
 * Document model for Xcode, ProjectCenter, and directory-based projects.
 * Coordinates project structure, editor and navigator controllers, and build
 * operations.
 */
@interface YCodeProject : NSDocument
{
  YCodeProjectFileManager *_files;
  YCodeProjectPersistence *_persistence;
  YCodeProjectCenterExporter *_exporter;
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
  YCodeProjectSettings *_buildSettingsEditor;
  YCodeDependencyEditor *_dependencyEditor;
  YCodeUMLDiagram *_umlDiagram;

  // Project settings
  NSMutableDictionary *_settings;
}

/** Supported target kinds for the new-project accessory view. */
+ (NSArray *) newProjectTypes;
+ (NSArray *) standardProjectTypes;

/**
 * Creates a project at <var>path</var> with <var>name</var> in the requested
 * format, using the default product type. Returns nil on failure.
 */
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

/**
 * Returns whether the requested project format can create a UIKit application
 * in the active environment.
 */
+ (BOOL) supportsUIKitApplicationsInFormat: (NSString *)format;

/**
 * Creates an application using AppKit (default), UIKit, GSWeb, or GSWebWO
 * (GSWeb with WebObjects compatibility). Both GSWeb modes
 * requires the GNUmakefile format and installed GSWeb development libraries
 * to build; unsupported framework/format combinations return nil before
 * creating files.
 */
+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType
                    applicationFramework: (NSString *)applicationFramework;

/* Project access */
/**
 * Returns the underlying PBX project model.
 */
- (PBXProject *) project;

/**
 * Retains the supplied PBX project model as this document's project.
 */
- (void) setProject: (PBXProject *)project;

/**
 * Returns the PBX container holding the project model.
 */
- (PBXContainer *) container;

/**
 * Sets the PBX container holding the project model.
 */
- (void) setContainer: (PBXContainer *)container;

/* Project path management */
/**
 * Returns the path to the project package or directory.
 */
- (NSString *) projectPath;

/**
 * Sets the path to the project package or directory.
 */
- (void) setProjectPath: (NSString *)path;

/**
 * Returns the directory used to resolve project-relative files.
 */
- (NSString *) projectDirectoryPath;

/** Open a directory containing GNUmakefile, makefile, or Makefile. */
+ (BOOL) isMakeProjectDirectory: (NSString *)path;

/**
 * Returns whether the path is an existing directory that is not a file
 * package.
 */
+ (BOOL) isProjectDirectory: (NSString *)path;

/** File references for display; synchronized listings are never serialized. */
- (NSArray *) navigatorChildrenForGroup: (PBXGroup *)group
                                atPath: (NSString *)path;

/**
 * Returns whether this document represents a directory-based make project.
 */
- (BOOL) isDirectoryProject;

/** Whether this document stores its membership in ProjectCenter format. */
- (BOOL) isProjectCenterProject;

/** Return the selectable build goals, respecting ProjectCenter make targets. */
- (NSArray *) buildTargetNames;

/**
 * Returns whether a settings file can be created for this directory project.
 */
- (BOOL) canCreateSettingsFile;

/**
 * Returns the executable path inferred for directory-project settings.
 */
- (NSString *) settingsExecutablePath;

/**
 * Creates settings for the directory project without overwriting existing
 * settings. Returns NO and supplies an error on failure.
 */
- (BOOL) createSettingsFile: (NSError **)error;

/** Create an empty buildtool configuration without replacing an existing file. */
- (BOOL) createBuildtoolConfiguration: (NSError **)error;

/**
 * Refreshes the navigator's directory-backed file listings.
 */
- (void) refreshDirectoryFiles;

/* Controllers */
/**
 * Returns the controller managing the project navigator.
 */
- (YCodeProjectNavigatorController *) navigatorController;

/**
 * Returns the controller managing this document's editor tabs.
 */
- (YCodeEditorController *) editorController;

/**
 * Returns the build-system controller for this project.
 */
- (YCodeBuildSystem *) buildSystem;

/* Project operations */
/**
 * Starts a build through the project's build system and returns whether it
 * started.
 */
- (BOOL) buildProject;

/**
 * Starts cleaning through the project's build system and returns whether it
 * started.
 */
- (BOOL) cleanProject;

/**
 * Starts the project's build-and-run workflow and returns whether it started.
 */
- (BOOL) runProject;

/**
 * Writes project structure to <var>path</var>, returning whether the save
 * succeeded.
 */
- (BOOL) saveProjectToPath: (NSString *)path;

/** Save the project and report ProjectCenter conflicts or write errors. */
- (BOOL) saveProjectToPath: (NSString *)path error: (NSError **)error;

/** Export the selected target as a ProjectCenter package without changing this document. */
- (BOOL) exportProjectCenterToPath: (NSString *)path error: (NSError **)error;

/* File management */
/**
 * Returns the project file-entry dictionaries used for navigation and searching.
 */
- (NSArray *) projectFileEntries;

/**
 * Adds file references and applicable build-phase membership for the supplied
 * paths.
 */
- (void) addFilesToProject: (NSArray *)filePaths;

/**
 * Removes the supplied paths' project references without deleting their disk
 * contents.
 */
- (void) removeFilesFromProject: (NSArray *)filePaths;

/** Remove a reference and its build-phase entries, preserving the file on disk. */
- (void) removeFileReferenceFromProject: (PBXFileReference *)reference;

/**
 * Removes the group and its project references while preserving files on
 * disk.
 */
- (void) removeGroupFromProject: (PBXGroup *)group;

/**
 * Adds a named group to the project, returning whether it was created.
 */
- (BOOL) addGroupToProject: (NSString *)groupName;

/** Opens the Form, Advanced, and Source editor for Xcode build settings. */
- (void) showBuildSettings;

/** Open build settings at an Xcode target. */
- (void) showSettingsForTarget: (NSString *)identifier;
/** Show this project's dependency graph. */
- (void) showDependencies;
/** Show a read-only class diagram for the project's Objective-C sources. */
- (void) showUMLDiagram;
/** Resolve source files including synchronized folders without changing membership. */
- (NSArray *) diagramSourcePaths;
/** Return the open dependency editor, if any. */
- (YCodeDependencyEditor *) dependencyEditor;
/** Resolve ProjectCenter subproject names to directories. */
- (NSArray *) subprojectPaths;
/** Save a validated ProjectCenter order and its prerequisite links. */
- (BOOL) saveSubprojects: (NSArray *)paths
           dependencies: (NSDictionary *)links
                  error: (NSError **)error;

/* Project settings */
/**
 * Returns the current settings dictionary.
 */
- (NSMutableDictionary *) settings;

/**
 * Replaces the project's mutable settings dictionary.
 */
- (void) setSettings: (NSMutableDictionary *)settings;

/* File watching */
/**
 * Starts monitoring project files for changes made outside the editor.
 */
- (void) startWatchingFiles;

/**
 * Stops file monitoring and pending refresh work.
 */
- (void) stopWatchingFiles;

/* Project conversion */
/**
 * Converts a ProjectCenter project dictionary into a PBX container using
 * <var>path</var> to resolve project files.
 */
- (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
                                     fromPath: (NSString *)path;

/**
 * Loads a ProjectCenter project into a PBX container, preserving supported
 * project metadata.
 */
- (PBXContainer *) loadProjectCenterProject: (NSDictionary *)projectDict
                                  fromPath: (NSString *)path;

@end

#endif // _YCODEPROJECT_H_
