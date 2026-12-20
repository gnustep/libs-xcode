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

#import "YCodeProject.h"
#import "YCodeProjectCenterImporter.h"
#import "YCodeProjectFactory.h"
#import "YCodeWorkspace.h"
#import "YCodeProjectSettings.h"
#import "YCodeDependencyEditor.h"
#import "YCodeUMLDiagram.h"
#import "YCodeGNUstep.h"
#import "YCodePreferences.h"
#import "YCodeFileWatcher.h"
#import "YCodeWindowController.h"
#import "YCodeProjectNavigatorController.h"
#import "YCodeEditorController.h"
#import "YCodeBuildSystem.h"
#import <XCode/PBXProject.h>
#import <XCode/PBXContainer.h>
#import <XCode/PBXFileReference.h>
#import <XCode/PBXTarget.h>
#import <XCode/PBXGroup.h>
#import <XCode/PBXFileSystemSynchronizedRootGroup.h>
#import <XCode/PBXBuildFile.h>
#import <XCode/PBXSourcesBuildPhase.h>
#import <XCode/PBXResourcesBuildPhase.h>
#import <XCode/PBXHeadersBuildPhase.h>
#import <XCode/PBXFrameworksBuildPhase.h>
#import <XCode/PBXNativeTarget.h>
#import <XCode/PBXAggregateTarget.h>
#import <XCode/PBXCoder.h>
#import <XCode/XCBuildConfiguration.h>
#import <XCode/XCConfigurationList.h>
#import "YCodeProjectCenterExporter.h"
#import "YCodeProjectPersistence.h"
#import "YCodeProjectFileManager.h"

static NSString *
YCodeProjectFilePathForPath (NSString *path)
{
  if (path == nil || [path length] == 0)
    {
      return nil;
    }

  if ([[path pathExtension] isEqualToString: @"pbxproj"])
    {
      return path;
    }

  if ([[path pathExtension] isEqualToString: @"pcproj"])
    {
      return [[[path stringByDeletingPathExtension]
          stringByAppendingPathExtension: @"xcodeproj"]
          stringByAppendingPathComponent: @"project.pbxproj"];
    }

  if ([[path pathExtension] isEqualToString: @"xcodeproj"])
    {
      return [path stringByAppendingPathComponent: @"project.pbxproj"];
    }

  return [[path stringByAppendingPathExtension: @"xcodeproj"]
      stringByAppendingPathComponent: @"project.pbxproj"];
}

/* Use disk paths, without interpreting make syntax or following directory symlinks.
   Unchanged directories reuse their listings and file objects. */
static PBXGroup *
YCodeDirectoryGroup (NSString *path, NSMutableDictionary *watchers,
                     YCodeFileWatcher *sharedWatcher, NSDictionary *oldGroups,
                     NSMutableDictionary *groups, NSSet *changed)
{
  if (watchers)
    {
#if defined(__linux__)
      if ([sharedWatcher addDirectory: path])
        [watchers setObject: sharedWatcher forKey: path];
#else
      YCodeFileWatcher *watcher = [watchers objectForKey: path];
      if (!watcher)
        watcher
            = AUTORELEASE ([[YCodeFileWatcher alloc] initWithDirectory: path
                                                                 paths: nil]);
      if (watcher)
        {
          [watchers setObject: watcher forKey: path];
        }
#endif
    }
  PBXGroup *group = [oldGroups objectForKey: path];
  BOOL scan = !group || !changed || [changed containsObject: path];
  if (!group)
    {
      group = AUTORELEASE ([PBXGroup new]);
      [group setName: [path lastPathComponent]];
      [group setPath: [path lastPathComponent]];
      [group setSourceTree: @"<group>"];
    }
  [groups setObject: group forKey: path];
  NSMutableArray *children = [NSMutableArray array];
  if (!scan)
    {
      NSEnumerator *enumerator = [[group children] objectEnumerator];
      id child;
      while ((child = [enumerator nextObject]) != nil)
        if ([child isKindOfClass: [PBXGroup class]])
          YCodeDirectoryGroup (
              [path stringByAppendingPathComponent: [child path]], watchers,
              sharedWatcher, oldGroups, groups, changed);
      return group;
    }
  NSMutableDictionary *oldChildren = [NSMutableDictionary dictionary];
  NSEnumerator *enumerator = [[group children] objectEnumerator];
  id child;
  while ((child = [enumerator nextObject]) != nil)
    if ([child path])
      [oldChildren setObject: child forKey: [child path]];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSEnumerator *names = [[[manager contentsOfDirectoryAtPath: path error: NULL]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      if ([name hasPrefix: @"."] || [name isEqual: @"obj"] ||
          [name isEqual: @"build"])
        continue;
      NSString *file = [path stringByAppendingPathComponent: name];
      NSDictionary *attributes = [manager attributesOfItemAtPath: file
                                                           error: NULL];
      if ([[attributes objectForKey: NSFileType] isEqual: NSFileTypeDirectory]
          && ![[NSWorkspace sharedWorkspace] isFilePackageAtPath: file])
        [children addObject: YCodeDirectoryGroup (file, watchers, sharedWatcher,
                                                 oldGroups, groups, changed)];
      else
        {
          PBXFileReference *reference = [oldChildren objectForKey: name];
          if (![reference isKindOfClass: [PBXFileReference class]])
            {
              reference = AUTORELEASE ([PBXFileReference new]);
              [reference setName: name];
              [reference setPath: name];
              [reference setSourceTree: @"<group>"];
            }
          [children addObject: reference];
        }
    }
  [group setChildren: children];
  return group;
}

@implementation YCodeProject

/* Synchronized folders have no stored file references. Keep their disk listing
   separate from the build model so saving does not turn it into explicit files. */
- (NSArray *) navigatorChildrenForGroup: (PBXGroup *)group
                                atPath: (NSString *)path
{
  if (![group isKindOfClass: [PBXFileSystemSynchronizedRootGroup class]])
    return [group children];
  if (![path length])
    return [NSArray array];
  PBXGroup *listing = YCodeDirectoryGroup (
      path, nil, nil, nil, [NSMutableDictionary dictionary], nil);
  return [listing children];
}

+ (BOOL) isMakeProjectDirectory: (NSString *)path
{
  BOOL directory = NO;
  NSFileManager *manager = [NSFileManager defaultManager];
  if (![manager fileExistsAtPath: path isDirectory: &directory] || !directory)
    return NO;
  NSEnumerator *names =
      [[NSArray arrayWithObjects: @"GNUmakefile", @"makefile", @"Makefile", nil]
          objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      if ([manager fileExistsAtPath: [path stringByAppendingPathComponent: name]
                        isDirectory: &directory]
          && !directory)
        return YES;
    }
  return NO;
}

+ (BOOL) isProjectDirectory: (NSString *)path
{
  BOOL directory = NO;
  return [[NSFileManager defaultManager] fileExistsAtPath: path
                                              isDirectory: &directory]
         && directory
         && ![[NSWorkspace sharedWorkspace] isFilePackageAtPath: path];
}

- (BOOL) isProjectCenterProject
{
  return [[_projectPath pathExtension] isEqual: @"pcproj"] ||
         [[_projectPath lastPathComponent] isEqual: @"PC.project"];
}

- (NSArray *) buildTargetNames
{
  if (![self isProjectCenterProject]
      || ![_settings objectForKey: @"ProjectCenterMetadata"])
    {
      NSMutableArray *names = [NSMutableArray array];
      NSEnumerator *targets = [[_project targets] objectEnumerator];
      PBXTarget *target;
      while ((target = [targets nextObject]) != nil)
        if ([[target name] length])
          [names addObject: [target name]];
      return names;
    }
  id names = [_settings objectForKey: @"MakeTargets"];
  if (!names)
    names = [[_settings objectForKey: @"ProjectCenterMetadata"]
        objectForKey: @"BUILDER_TARGETS"];
  NSMutableArray *targets = [NSMutableArray array];
  if ([names isKindOfClass: [NSArray class]])
    {
      NSEnumerator *enumerator = [names objectEnumerator];
      id name;
      while ((name = [enumerator nextObject]) != nil)
        if ([name isKindOfClass: [NSString class]] && [name length]
            && ![targets containsObject: name])
          [targets addObject: name];
    }
  return targets;
}

- (BOOL) isDirectoryProject
{
  return _directoryProject;
}

- (void) refreshChangedDirectoryFiles
{
  if (!_directoryProject)
    return;
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (refreshChangedDirectoryFiles)
                                             object: nil];
  _directoryRefreshPending = NO;
  NSMutableDictionary *groups = [NSMutableDictionary dictionary];
  YCodeFileWatcher *sharedWatcher = nil;
#if defined(__linux__)
  if (_watchingDirectories)
    {
      sharedWatcher = [_directoryWatchers objectForKey: _projectPath];
      if (!sharedWatcher)
        {
          sharedWatcher = AUTORELEASE ([[YCodeFileWatcher alloc]
              initWithDirectory: _projectPath
                          paths: nil]);
          if (sharedWatcher)
            [_directoryWatchers setObject: sharedWatcher forKey: _projectPath];
        }
    }
#endif
  PBXGroup *group = YCodeDirectoryGroup (
      _projectPath, _watchingDirectories ? _directoryWatchers : nil,
      sharedWatcher, _directoryGroups, groups,
      [_changedDirectories count] ? _changedDirectories : nil);
  if ([self isWorkspace])
    {
      NSMutableArray *references = [NSMutableArray array];
      NSEnumerator *members = [[self workspaceProjects] objectEnumerator];
      NSString *member;
      while ((member = [members nextObject]))
        {
          PBXFileReference *reference = AUTORELEASE ([PBXFileReference new]);
          [reference setName: member];
          [reference setPath: [self workspaceMember: member]];
          [reference setSourceTree: @"<absolute>"];
          [references addObject: reference];
        }
      [group setName: @"Projects"];
      [group setChildren: references];
    }
  [_changedDirectories removeAllObjects];
  NSEnumerator *keys = [[_directoryWatchers allKeys] objectEnumerator];
  NSString *path;
  while ((path = [keys nextObject]) != nil)
    if (![groups objectForKey: path])
      {
        YCodeFileWatcher *watcher = [_directoryWatchers objectForKey: path];
#if defined(__linux__)
        [watcher removeDirectory: path];
#else
        [watcher stop];
#endif
        [_directoryWatchers removeObjectForKey: path];
      }
  ASSIGN (_directoryGroups, groups);
  [group setPath: @""];
  [_project setMainGroup: group];
  [_navigatorController projectDidChange];
}

- (void) refreshDirectoryFiles
{
  [_changedDirectories removeAllObjects];
  [self refreshChangedDirectoryFiles];
}

+ (NSArray *) readableTypes
{
  return [NSArray arrayWithObjects: @"YCodeXcodeProjectType",
                                   @"YCodeProjectCenterProjectType",
                                   @"YCodeMakeProjectType", @"xcodeproj",
                                   @"pcproj", nil];
}

+ (NSArray *) writableTypes
{
  return [self readableTypes];
}

+ (BOOL) isNativeType: (NSString *)type
{
  return ([type isEqualToString: @"YCodeMakeProjectType"] ||
          [type isEqualToString: @"YCodeXcodeProjectType"] ||
          [type isEqualToString: @"xcodeproj"]);
}

#pragma mark - Class Methods

+ (BOOL) framework: (NSString *)name
    availableInDirectories: (NSArray *)directories
{
  return [YCodeProjectFactory framework: name
                 availableInDirectories: directories];
}

+ (BOOL) uiKitAvailableWithHeaders: (NSArray *)headers
                        libraries: (NSArray *)libraries
{
  return [YCodeProjectFactory uiKitAvailableWithHeaders: headers
                                              libraries: libraries];
}

+ (NSString *) uiKitSimulatorSDKPath
{
  return [YCodeProjectFactory uiKitSimulatorSDKPath];
}

+ (BOOL) supportsUIKitApplications
{
  return [YCodeProjectFactory supportsUIKitApplications];
}

+ (BOOL) supportsUIKitApplicationsInFormat: (NSString *)format
{
  return [YCodeProjectFactory supportsUIKitApplicationsInFormat: format];
}

+ (NSArray *) newProjectTypes
{
  return [YCodeProjectFactory newProjectTypes];
}

+ (NSArray *) standardProjectTypes
{
  return [YCodeProjectFactory standardProjectTypes];
}

+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
{
  return [YCodeProjectFactory createNewProjectAtPath: path name: name type: type];
}

+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType
{
  return [YCodeProjectFactory createNewProjectAtPath: path
                                                name: name
                                                type: type
                                         productType: productType];
}

+ (YCodeProject *) createNewProjectAtPath: (NSString *)path
                                    name: (NSString *)name
                                    type: (NSString *)type
                             productType: (NSString *)productType
                    applicationFramework: (NSString *)applicationFramework
{
  return [YCodeProjectFactory createNewProjectAtPath: path
                                                name: name
                                                type: type
                                         productType: productType
                                applicationFramework: applicationFramework];
}

- (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
                                     fromPath: (NSString *)path
{
  PBXContainer *container = [self loadProjectCenterProject: projectDict
                                                  fromPath: path];

  if (container != nil)
    {
      [self setContainer: container];
      [self setProject: [container rootObject]];
      [self setProjectPath: path];
    }

  return container;
}

- (PBXContainer *) loadProjectCenterProject: (NSDictionary *)projectDict
                                  fromPath: (NSString *)path
{
  return [YCodeProjectCenterImporter loadProjectCenterProject: projectDict
                                                     fromPath: path];
}

- (NSDictionary *) normalizedProjectCenterProject: (NSDictionary *)projectDict
                                        fromPath: (NSString *)path
{
  return [YCodeProjectCenterImporter normalizedProjectCenterProject: projectDict
                                                           fromPath: path];
}

- (id) init
{
  self = [super init];
  if (self)
    {
      _files = [[YCodeProjectFileManager alloc] initWithOwner: self];
      _persistence = [[YCodeProjectPersistence alloc] initWithOwner: self];
      _exporter = [[YCodeProjectCenterExporter alloc] initWithOwner: self];
      // UI fields must not register changes against the project document.
      // Each source/supporting file owns its own undo history.
      [self setHasUndoManager: NO];
      _settings = [[NSMutableDictionary alloc] init];
      _directoryWatchers = [[NSMutableDictionary alloc] init];
      _directoryGroups = [NSMutableDictionary new];
      _changedDirectories = [NSMutableSet new];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (directoryChanged:)
                 name: @"YCodeDirectoryDidChange"
               object: nil];

      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (fileWatchingPreferencesChanged:)
                 name: YCodeFileWatchingPreferencesDidChangeNotification
               object: nil];

      // Initialize controllers
      _navigatorController = [[YCodeProjectNavigatorController alloc] init];
      [_navigatorController setProject: self];

      _editorController = [[YCodeEditorController alloc] init];
      [_editorController setProject: self];

      _buildSystem = [[YCodeBuildSystem alloc] initWithProject: self];
    }
  return self;
}

- (void) dealloc
{
  [self stopWatchingFiles];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  RELEASE (_directoryWatchers);
  RELEASE (_directoryGroups);
  RELEASE (_changedDirectories);
  RELEASE (_project);
  RELEASE (_container);
  RELEASE (_projectPath);
  RELEASE (_navigatorController);
  RELEASE (_editorController);
  RELEASE (_umlDiagram);
  RELEASE (_dependencyEditor);
  RELEASE (_buildSettingsEditor);
  RELEASE (_buildSystem);
  RELEASE (_settings);
  RELEASE (_exporter);
  RELEASE (_persistence);
  RELEASE (_files);
  [super dealloc];
}

#pragma mark - NSDocument overrides

- (BOOL) canCloseDocument
{
  if (_dependencyEditor && ![_dependencyEditor canClose])
    return NO;
  if (_buildSettingsEditor && ![_buildSettingsEditor canClose])
    return NO;
  if (![_editorController canCloseFiles])
    return NO;
  return [super canCloseDocument];
}

- (void) close
{
  [_umlDiagram close];
  [_dependencyEditor close];
  [_buildSettingsEditor close];
  [self stopWatchingFiles];
  [_editorController closeFindPanel];
  [_buildSystem stop];
  [_buildSystem setDelegate: nil];
  [super close];
}

- (NSString *) windowNibName
{
  return nil;
}

- (void) makeWindowControllers
{
  YCodeWindowController *controller = nil;

  controller = [[YCodeWindowController alloc] init];
  [controller setProject: self];
  [self addWindowController: controller];
  RELEASE (controller);
}

- (BOOL) readFromURL: (NSURL *)url
             ofType: (NSString *)typeName
              error: (NSError **)outError
{
  NSString *path = [url path];
  BOOL success = NO;

  if (path == nil || [path length] == 0)
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject:
                  @"The project URL does not contain a valid file path"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileReadInvalidFileNameError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if ([[path pathExtension] isEqual: @"xcworkspace"]
      && ![[NSFileManager defaultManager]
          fileExistsAtPath: [path stringByAppendingPathComponent:
                                     @"contents.xcworkspacedata"]])
    return YCodeProjectSaveError (
        outError, @"The workspace has no contents.xcworkspacedata file.");
  if (([[path pathExtension] isEqual: @"xcworkspace"] ||
       [[self class] isProjectDirectory: path])
      && ![[NSArray arrayWithObjects: @"xcodeproj", @"pcproj", nil]
          containsObject: [path pathExtension]])
    {
      _directoryProject = YES;
      [self setProjectPath: [path stringByStandardizingPath]];
      NSDictionary *settings = [NSDictionary
          dictionaryWithContentsOfFile:
              [path stringByAppendingPathComponent: @".ycode.plist"]];
      [_settings removeAllObjects];
      if (settings)
        [_settings addEntriesFromDictionary: settings];
      PBXProject *project = AUTORELEASE ([PBXProject new]);
      [project setProjectDirPath: @""];
      [project setProjectRoot: @""];
      NSMutableArray *targets = [NSMutableArray array];
      id names = [_settings objectForKey: @"MakeTargets"];
      if ([names isKindOfClass: [NSArray class]])
        {
          NSEnumerator *enumerator = [names objectEnumerator];
          id name;
          while ((name = [enumerator nextObject]) != nil)
            {
              if (![name isKindOfClass: [NSString class]] || ![name length])
                continue;
              PBXTarget *target = AUTORELEASE ([PBXTarget new]);
              [target setName: name];
              [targets addObject: target];
            }
        }
      [project setTargets: targets];
      [self setProject: project];
      [self startWatchingFiles];
      success = YES;
    }
  else if ([[path pathExtension] isEqualToString: @"xcodeproj"])
    {
      success = [self loadXcodeProjectAtPath: path];
    }
  else if ([[path pathExtension] isEqualToString: @"pcproj"] ||
           [[path lastPathComponent] isEqual: @"PC.project"])
    {
      success = [self loadProjectCenterProjectAtPath: path];
    }
  else
    {
      if (outError)
        {
          NSDictionary *userInfo =
              [NSDictionary dictionaryWithObject: @"Unsupported project format"
                                          forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileReadUnsupportedSchemeError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if (success)
    {
      [self setFileURL: url];
      return YES;
    }

  if (outError)
    {
      NSDictionary *userInfo = [NSDictionary
          dictionaryWithObject: @"The selected project could not be opened"
                        forKey: NSLocalizedDescriptionKey];
      *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                      code: NSFileReadUnknownError
                                  userInfo: userInfo];
    }
  return NO;
}

- (BOOL) writeSafelyToURL: (NSURL *)url
                  ofType: (NSString *)type
        forSaveOperation: (NSSaveOperationType)operation
                   error: (NSError **)error
{
  if (_directoryProject || [[[url path] pathExtension] isEqual: @"pcproj"]
      || ([[url path] isEqual: _projectPath] && [self isProjectCenterProject]))
    return [self writeToURL: url ofType: type error: error];
  return [super writeSafelyToURL: url
                          ofType: type
                forSaveOperation: operation
                           error: error];
}

- (BOOL) writeToURL: (NSURL *)url
            ofType: (NSString *)typeName
             error: (NSError **)outError
{
  NSString *path = [url path];

  if (path == nil || [path length] == 0)
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject:
                  @"The project URL does not contain a valid file path"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileWriteInvalidFileNameError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if (_directoryProject || [self isProjectCenterProject] ||
      [[path pathExtension] isEqual: @"pcproj"])
    return [self saveProjectToPath: path error: outError];

  if (_container == nil)
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject: @"No project container to save"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileWriteUnknownError
                                      userInfo: userInfo];
        }
      return NO;
    }

  if (![self saveProjectToPath: path])
    {
      if (outError)
        {
          NSDictionary *userInfo = [NSDictionary
              dictionaryWithObject: @"The project could not be saved"
                            forKey: NSLocalizedDescriptionKey];
          *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                          code: NSFileWriteUnknownError
                                      userInfo: userInfo];
        }
      return NO;
    }

  return YES;
}

#pragma mark - Project Loading

- (BOOL) loadXcodeProjectAtPath: (NSString *)path
{
  PBXCoder *coder = nil;
  BOOL success = NO;

  if (path == nil || [path length] == 0)
    {
      return NO;
    }

  @try
    {
      NSString *projectFile = YCodeProjectFilePathForPath (path);
      if (projectFile == nil)
        {
          return NO;
        }

      coder = [[PBXCoder alloc] initWithContentsOfFile: projectFile];
      if (coder)
        {
          PBXContainer *container = [coder unarchive];
          PBXProject *project = [container rootObject];
          if ([project isKindOfClass: [PBXProject class]] &&
              [[project mainGroup] isKindOfClass: [PBXGroup class]])
            {
              [container setFilename: projectFile];
              [container setParameter: YCodeProjectPackagePathForPath (path)];
              [project setContainer: container];
              [self setContainer: container];
              _directoryProject = NO;
              [self setProjectPath: YCodeProjectPackagePathForPath (path)];
              [self setProject: project];
              [_settings removeObjectForKey: @"ProjectCenterMetadata"];

              // Start watching files
              [self startWatchingFiles];

              success = YES;
            }
        }
    }
  @catch (NSException *exception)
    {
      NSLog (@"Error loading Xcode project: %@", [exception reason]);
    }
  @finally
    {
      RELEASE (coder);
    }
  return success;
}

- (BOOL) loadProjectCenterProjectAtPath: (NSString *)path
{
  if (path == nil || [path length] == 0)
    {
      return NO;
    }

  @try
    {
      BOOL directory = NO;
      [[NSFileManager defaultManager] fileExistsAtPath: path
                                           isDirectory: &directory];
      NSString *projectFile
          = directory ? [path stringByAppendingPathComponent: @"PC.project"]
                      : path;
      NSDictionary *projectDict =
          [NSDictionary dictionaryWithContentsOfFile: projectFile];
      if (projectDict)
        {
          PBXContainer *container = [self loadProjectCenterProject: projectDict
                                                          fromPath: path];
          if (container)
            {
              _directoryProject = NO;
              [_settings removeAllObjects];
              NSDictionary *settings = [NSDictionary
                  dictionaryWithContentsOfFile:
                      [[path stringByDeletingLastPathComponent]
                          stringByAppendingPathComponent: @".ycode.plist"]];
              if (settings)
                [_settings addEntriesFromDictionary: settings];
              [self setContainer: container];
              [self setProjectPath: path];
              [_settings setObject: projectDict
                            forKey: @"ProjectCenterMetadata"];
              [self setProject: [container rootObject]];
              [self startWatchingFiles];
              return YES;
            }
        }
    }
  @catch (NSException *exception)
    {
      NSLog (@"Error importing ProjectCenter project: %@", [exception reason]);
    }
  return NO;
}

- (PBXContainer *) convertProjectCenterProject: (NSDictionary *)projectDict
{
  return [YCodeProjectCenterImporter convertProjectCenterProject: projectDict];
}

#pragma mark - Project Saving

- (BOOL) exportProjectCenterToPath: (NSString *)path error: (NSError **)error
{
  return [_exporter exportProjectCenterToPath: path error: error];
}

- (NSString *) settingsExecutablePath
{
  return [_persistence settingsExecutablePath];
}

- (BOOL) createBuildtoolConfiguration: (NSError **)error
{
  return [_persistence createBuildtoolConfiguration: error];
}

- (BOOL) canCreateSettingsFile
{
  return [_persistence canCreateSettingsFile];
}

- (BOOL) saveSettingsFile: (NSError **)error
{
  return [_persistence saveSettingsFile: error];
}

- (BOOL) createSettingsFile: (NSError **)error
{
  return [_persistence createSettingsFile: error];
}

- (NSArray *) subprojectPaths
{
  return [_persistence subprojectPaths];
}

- (BOOL) saveSubprojects: (NSArray *)paths
           dependencies: (NSDictionary *)links
                  error: (NSError **)error
{
  return [_persistence saveSubprojects: paths dependencies: links error: error];
}

- (BOOL) saveProjectToPath: (NSString *)path
{
  return [_persistence saveProjectToPath: path];
}

- (BOOL) saveProjectToPath: (NSString *)path error: (NSError **)error
{
  return [_persistence saveProjectToPath: path error: error];
}

#pragma mark - Accessors

- (PBXProject *) project
{
  return _project;
}

- (void) setProject: (PBXProject *)project
{
  ASSIGN (_project, project);

  // Notify controllers
  [_navigatorController projectDidChange];
}

- (PBXContainer *) container
{
  return _container;
}

- (void) setContainer: (PBXContainer *)container
{
  ASSIGN (_container, container);
}

- (NSString *) projectPath
{
  return _projectPath;
}

- (void) setProjectPath: (NSString *)path
{
  ASSIGN (_projectPath, path);
}

- (NSString *) projectDirectoryPath
{
  if (_directoryProject)
    return _projectPath;
  if (_projectPath)
    {
      return [_projectPath stringByDeletingLastPathComponent];
    }
  return nil;
}

- (YCodeProjectNavigatorController *) navigatorController
{
  return _navigatorController;
}

- (YCodeEditorController *) editorController
{
  return _editorController;
}

- (YCodeBuildSystem *) buildSystem
{
  return _buildSystem;
}

#pragma mark - Project Operations

- (BOOL) buildProject
{
  if (_buildSystem)
    {
      return [_buildSystem build];
    }
  return NO;
}

- (BOOL) cleanProject
{
  if (_buildSystem)
    {
      return [_buildSystem clean];
    }
  return NO;
}

- (BOOL) runProject
{
  if (_buildSystem)
    {
      return [_buildSystem run];
    }
  return NO;
}

#pragma mark - File Management

- (NSArray *) diagramSourcePaths
{
  return [_files diagramSourcePaths];
}

- (NSArray *) projectFileEntries
{
  return [_files projectFileEntries];
}

- (void) addFilesToProject: (NSArray *)filePaths
{
  [_files addFilesToProject: filePaths];
}

- (void) removeFileReferencesFromProject: (NSArray *)references
{
  [_files removeFileReferencesFromProject: references];
}

- (void) removeGroupFromProject: (PBXGroup *)group
{
  [_files removeGroupFromProject: group];
}

- (void) removeFileReferenceFromProject: (PBXFileReference *)reference
{
  [_files removeFileReferenceFromProject: reference];
}

- (void) removeFilesFromProject: (NSArray *)filePaths
{
  [_files removeFilesFromProject: filePaths];
}

- (BOOL) addGroupToProject: (NSString *)groupName
{
  return [_files addGroupToProject: groupName];
}

- (void) addFileToBuildPhases: (PBXFileReference *)fileRef
{
  [_files addFileToBuildPhases: fileRef];
}

- (YCodeDependencyEditor *) dependencyEditor
{
  return _dependencyEditor;
}

- (void) showUMLDiagram
{
  if (!_umlDiagram)
    _umlDiagram = [[YCodeUMLDiagram alloc] initWithProject: self];
  [_umlDiagram show];
}

- (void) showDependencies
{
  if (!_dependencyEditor)
    _dependencyEditor = [[YCodeDependencyEditor alloc] initWithProject: self];
  [_dependencyEditor show];
}

- (void) showSettingsForTarget: (NSString *)identifier
{
  if (!_buildSettingsEditor)
    _buildSettingsEditor = [[YCodeProjectSettings alloc] initWithProject: self];
  [_buildSettingsEditor showTarget: identifier];
}

- (void) showBuildSettings
{
  if ([self isProjectCenterProject])
    {
      [self showGNUstepInspector];
      return;
    }
  if (![[_projectPath pathExtension] isEqual: @"xcodeproj"])
    return;
  if (!_buildSettingsEditor)
    _buildSettingsEditor = [[YCodeProjectSettings alloc] initWithProject: self];
  [_buildSettingsEditor show];
}

#pragma mark - Settings

- (NSMutableDictionary *) settings
{
  return _settings;
}

- (void) setSettings: (NSMutableDictionary *)settings
{
  ASSIGN (_settings, settings);
}

#pragma mark - File Watching

- (void) directoryChanged: (NSNotification *)notification
{
  YCodeFileWatcher *watcher = [notification object];
  if (!_watchingDirectories ||
      [_directoryWatchers objectForKey: [watcher directory]] != watcher)
    return;
  NSArray *directories = [[notification userInfo] objectForKey: @"directories"];
  if ([directories count])
    [_changedDirectories addObjectsFromArray: directories];
  else
    [_changedDirectories addObject: [watcher directory]];
  if (_directoryRefreshPending)
    return;
  _directoryRefreshPending = YES;
  [self performSelector: @selector (refreshChangedDirectoryFiles)
             withObject: nil
             afterDelay: 0.1];
}

- (void) fileWatchingPreferencesChanged: (NSNotification *)notification
{
  if (!_fileWatchingRequested)
    return;
  if ([YCodePreferences fileWatchingEnabled])
    [self startWatchingFiles];
  else
    {
      [self stopWatchingFiles];
      _fileWatchingRequested = YES;
    }
}

- (void) startWatchingFiles
{
  _fileWatchingRequested = YES;
  _watchingDirectories
      = _directoryProject && [YCodePreferences fileWatchingEnabled];
  if (_directoryProject)
    [self refreshDirectoryFiles];
  [_editorController startWatchingFiles];
}

- (void) stopWatchingFiles
{
  _fileWatchingRequested = NO;
  _watchingDirectories = NO;
  _directoryRefreshPending = NO;
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector
                                           (refreshChangedDirectoryFiles)
                                             object: nil];
  [[_directoryWatchers allValues] makeObjectsPerformSelector: @selector (stop)];
  [_directoryWatchers removeAllObjects];
  [_changedDirectories removeAllObjects];
  [_editorController stopWatchingFiles];
}

@end
