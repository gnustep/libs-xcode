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

#import "YCodeBuildSystem.h"
#import "YCodeProject.h"
#import "YCodeWorkspace.h"
#import "YCodeDependencyEditor.h"
#import "YCodePreferences.h"
#import <XCode/XCode.h>
#include <signal.h>

@interface YCodeBuildSystem (Private)
- (BOOL) runCommand: (NSString *)command withArguments: (NSArray *)arguments;
- (BOOL) launchProduct;
- (void) openGSWebBrowserFromOutput: (NSString *)output;
- (BOOL) openGSWebURL: (NSURL *)url;
- (BOOL) openWorkspaceURL: (NSURL *)url;
- (BOOL) openSystemURL: (NSURL *)url;
- (BOOL) launchNextTestBundle;
- (NSString *) testHostProductForTarget: (PBXTarget *)target;
- (NSString *) findExecutable;
- (PBXNativeTarget *) runnableTarget;
- (void) releaseTask;
- (BOOL) buildWorkspace: (BOOL)clean;
- (void) finishTaskIfReady;
- (void) reportError: (NSString *)message;
@end

@implementation YCodeBuildSystem

- (id) initWithProject: (YCodeProject *)project
{
  self = [super init];
  if (self)
    {
      _project = project; // Owned by the project.
      _status = YCodeBuildStatusIdle;
      _buildOutput = [[NSMutableString alloc] init];
      _buildErrors = [[NSMutableString alloc] init];
      _buildEnvironment = [[NSMutableDictionary alloc] init];

      // Default build configuration
      _buildConfiguration = [@"Debug" retain];

      [self setupDefaultEnvironment];
    }
  return self;
}

- (void) dealloc
{
  _delegate = nil;
  [self stop];
  [self releaseTask];
  RELEASE (_buildConfiguration);
  RELEASE (_targetName);
  RELEASE (_scheme);
  RELEASE (_testBundles);
  RELEASE (_buildOutput);
  RELEASE (_buildErrors);
  RELEASE (_buildEnvironment);
  [_debugger setDelegate: nil];
  RELEASE (_debugger);
  [super dealloc];
}

- (void) setupDefaultEnvironment
{
  // Set up default build environment
  NSProcessInfo *processInfo = [NSProcessInfo processInfo];
  NSMutableDictionary *environment = [[processInfo environment] mutableCopy];

  // Add common build tools to PATH if needed
  NSString *path = [environment objectForKey: @"PATH"] ?: @"";
  NSMutableArray *additionalPaths = [NSMutableArray
      arrayWithArray: NSSearchPathForDirectoriesInDomains (
                         GSToolsDirectory, NSAllDomainsMask, YES)];
  [additionalPaths
      addObjectsFromArray: [NSArray arrayWithObjects: @"/usr/local/bin",
                                                    @"/opt/local/bin",
                                                    @"/usr/bin", @"/bin",
                                                    nil]];

  {
    NSEnumerator *additionalPathEnumerator =
        [additionalPaths objectEnumerator];
    NSString *additionalPath;
    while ((additionalPath = [additionalPathEnumerator nextObject]) != nil)
      {
        if (![[path componentsSeparatedByString: @":"]
                containsObject: additionalPath])
          {
            path = [path stringByAppendingFormat: @":%@", additionalPath];
          }
      }
  }

  [environment setObject: path forKey: @"PATH"];
  [_buildEnvironment setDictionary: environment];
  RELEASE (environment);
}

#pragma mark - Project Association

- (YCodeProject *) project
{
  return _project;
}

- (void) setProject: (YCodeProject *)project
{
  if (_project != project)
    {
      [self stop];
      [_debugger setDelegate: nil];
      RELEASE (_debugger);
      _debugger = nil;
    }
  _project = project;
}

#pragma mark - Delegate

- (id<YCodeBuildSystemDelegate>) delegate
{
  return _delegate;
}

- (void) setDelegate: (id<YCodeBuildSystemDelegate>)delegate
{
  _delegate = delegate; // weak reference
}

#pragma mark - Build Status

- (YCodeBuildStatus) status
{
  return _status;
}

- (BOOL) isBuilding
{
  return _status == YCodeBuildStatusBuilding;
}

- (BOOL) isRunning
{
  return _status == YCodeBuildStatusRunning;
}

- (BOOL) isBusy
{
  return _currentTask != nil || _status == YCodeBuildStatusBuilding
         || _status == YCodeBuildStatusRunning
         || _status == YCodeBuildStatusCleaning
         || _status == YCodeBuildStatusTesting;
}

/* Keep generated commands separate for each project and build selection. */
- (NSString *) compilationDatabaseDirectory
{
  NSArray *parts =
      [NSArray arrayWithObjects: [_project projectDirectoryPath] ?: @"",
                                _targetName ?: @"", _scheme ?: @"",
                                _buildConfiguration ?: @"",
                                [self architecture] ?: @"", nil];
  NSString *directory = [NSSearchPathForDirectoriesInDomains (
      NSCachesDirectory, NSUserDomainMask, YES) lastObject];
  directory =
      [directory stringByAppendingPathComponent: @"Ycode/CompilationDatabases"];
  NSEnumerator *en = [parts objectEnumerator];
  NSString *part;
  while ((part = [en nextObject]))
    {
      part = [part stringByReplacingOccurrencesOfString: @"%"
                                             withString: @"%25"];
      part = [part stringByReplacingOccurrencesOfString: @"/"
                                             withString: @"%2F"];
      part = [part stringByReplacingOccurrencesOfString: @"."
                                             withString: @"%2E"];
      directory = [directory
          stringByAppendingPathComponent: [@"v" stringByAppendingString: part]];
    }
  return directory;
}

- (void) mergeCompilationDatabase
{
  NSString *directory = [[[_currentTask environment]
      objectForKey: @"YCODE_CDB_FRAGMENTS"] stringByDeletingLastPathComponent];
  if (!directory)
    return;
  NSString *path =
      [directory stringByAppendingPathComponent: @"compile_commands.json"];
  NSString *fragments =
      [directory stringByAppendingPathComponent: @"fragments"];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSArray *names = [manager contentsOfDirectoryAtPath: fragments error: NULL];
  if (![names count])
    return;
  NSMutableDictionary *entries = [NSMutableDictionary dictionary];
  NSData *data = [NSData dataWithContentsOfFile: path];
  id previous = data ? [NSJSONSerialization JSONObjectWithData: data
                                                       options: 0
                                                         error: NULL]
                     : nil;
  NSEnumerator *en = [previous isKindOfClass: [NSArray class]]
                         ? [previous objectEnumerator]
                         : nil;
  id entry;
  while ((entry = [en nextObject]))
    if ([entry isKindOfClass: [NSDictionary class]] &&
        [entry objectForKey: @"file"])
      [entries setObject: entry forKey: [entry objectForKey: @"file"]];
  en = [names objectEnumerator];
  NSString *name;
  while ((name = [en nextObject]))
    {
      NSString *fragment = [fragments stringByAppendingPathComponent: name];
      data = [NSData dataWithContentsOfFile: fragment];
      entry = data ? [NSJSONSerialization JSONObjectWithData: data
                                                     options: 0
                                                       error: NULL]
                   : nil;
      if ([entry isKindOfClass: [NSDictionary class]] &&
          [entry objectForKey: @"file"])
        [entries setObject: entry forKey: [entry objectForKey: @"file"]];
      [manager removeItemAtPath: fragment error: NULL];
    }
  NSMutableArray *commands = [NSMutableArray array];
  en = [[[entries allKeys] sortedArrayUsingSelector: @selector (compare:)]
      objectEnumerator];
  while ((name = [en nextObject]))
    [commands addObject: [entries objectForKey: name]];
  data = [NSJSONSerialization dataWithJSONObject: commands
                                         options: NSJSONWritingPrettyPrinted
                                           error: NULL];
  [data writeToFile: path atomically: YES];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeCompilationDatabaseChanged"
                    object: self];
}

#pragma mark - Build Configuration

- (NSString *) buildConfiguration
{
  return _buildConfiguration;
}

- (void) setBuildConfiguration: (NSString *)configuration
{
  ASSIGN (_buildConfiguration, configuration);
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeCompilationDatabaseChanged"
                    object: self];
}

- (NSString *) targetName
{
  return _targetName;
}

- (void) setTargetName: (NSString *)name
{
  ASSIGN (_targetName, name);
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeCompilationDatabaseChanged"
                    object: self];
}

- (NSString *) scheme
{
  return _scheme;
}

- (void) setScheme: (NSString *)scheme
{
  ASSIGN (_scheme, scheme);
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeCompilationDatabaseChanged"
                    object: self];
}

+ (NSString *) hostArchitecture
{
#if defined(__aarch64__) || defined(__arm64__)
  return @"arm64";
#elif defined(__x86_64__) || defined(_M_X64)
  return @"x86_64";
#elif defined(__i386__) || defined(_M_IX86)
  return @"i386";
#elif defined(__arm__)
  return @"armv7";
#elif defined(__riscv) && __riscv_xlen == 64
  return @"riscv64";
#else
  return @"native";
#endif
}

- (NSString *) architecturePreferenceKey
{
  return [@"YCodeArchitecture:"
      stringByAppendingString: [[_project projectPath]
                                  stringByStandardizingPath]
                                  ?: @""];
}

- (NSString *) architecture
{
  return [[NSUserDefaults standardUserDefaults]
      stringForKey: [self architecturePreferenceKey]];
}

- (void) setArchitecture: (NSString *)architecture
{
  if ([self isBusy] || ![_project projectPath])
    return;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  if ([architecture length])
    [defaults setObject: architecture forKey: [self architecturePreferenceKey]];
  else
    [defaults removeObjectForKey: [self architecturePreferenceKey]];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeCompilationDatabaseChanged"
                    object: self];
}

- (NSDictionary *) architectureEnvironments
{
  NSDictionary *settings =
      [NSDictionary dictionaryWithContentsOfFile:
                        [[_project projectDirectoryPath]
                            stringByAppendingPathComponent: @".ycode.plist"]];
  id environments = [settings objectForKey: @"ArchitectureEnvironments"];
  return [environments isKindOfClass: [NSDictionary class]] ? environments
                                                           : nil;
}

- (NSArray *) availableArchitectures
{
  NSMutableArray *names =
      [NSMutableArray arrayWithObjects: @"x86_64", @"arm64", @"i386", @"armv7",
                                       @"riscv64", nil];
  NSEnumerator *keys =
      [[[self architectureEnvironments] allKeys] objectEnumerator];
  id key;
  while ((key = [keys nextObject]) != nil)
    if ([key isKindOfClass: [NSString class]] && [key length]
        && ![names containsObject: key])
      [names addObject: key];
  NSString *selection = [self architecture];
  if ([selection length] && ![names containsObject: selection])
    [names addObject: selection];
  return names;
}

- (NSDictionary *) environmentForArchitecture
{
  NSMutableDictionary *environment =
      [NSMutableDictionary dictionaryWithDictionary: _buildEnvironment];
  NSString *architecture = [self architecture];
  if (![architecture length])
    return environment;
  id overrides = [[self architectureEnvironments] objectForKey: architecture];
  BOOL configured =
      [overrides isKindOfClass: [NSDictionary class]] && [overrides count] > 0;
  BOOL needsToolchain
      = ![architecture isEqual: [[self class] hostArchitecture]];
#ifndef GNUSTEP
  if ([[self detectedBuildSystem] isEqual: @"xcode"])
    needsToolchain = NO;
#endif
  if (needsToolchain && !configured)
    {
      [self
          reportError:
              [NSString
                  stringWithFormat:
                      @"No %@ toolchain is configured. Add ArchitectureEnvironments.%@ to .ycode.plist in the project folder, or select Native.\n",
                      architecture, architecture]];
      return nil;
    }
  if (configured)
    {
      NSEnumerator *keys = [overrides keyEnumerator];
      id key;
      while ((key = [keys nextObject]) != nil)
        {
          id value = [overrides objectForKey: key];
          if (![key isKindOfClass: [NSString class]]
              || ![value isKindOfClass: [NSString class]])
            {
              [self
                  reportError:
                      @"Architecture environment keys and values must be strings.\n"];
              return nil;
            }
          [environment setObject: value forKey: key];
        }
    }
  [environment setObject: architecture forKey: @"ARCH"];
  [environment setObject: architecture forKey: @"ARCHS"];
  [environment setObject: architecture forKey: @"CURRENT_ARCH"];
  [environment setObject: architecture forKey: @"YCODE_ARCH"];
  return environment;
}

#pragma mark - Build Operations

- (BOOL) build
{
  if ([self isBusy])
    {
      return NO;
    }

  if (![[_project projectDirectoryPath] length])
    {
      _status = YCodeBuildStatusFailed;
      [self reportError: @"No project directory is available.\n"];
      return NO;
    }
  NSString *buildSystem = [self detectedBuildSystem];
  BOOL success = NO;

  if ([_project isProjectCenterProject])
    {
      NSDictionary *links =
          [[[_project settings] objectForKey: @"ProjectCenterMetadata"]
              objectForKey: @"YCodeDependencies"];
      NSArray *order = [_project subprojectPaths];
      NSEnumerator *nodes = [links keyEnumerator];
      NSString *node;
      while ((node = [nodes nextObject]))
        {
          NSEnumerator *inputs = [[links objectForKey: node] objectEnumerator];
          NSString *input;
          while ((input = [inputs nextObject]))
            if (![order containsObject: node] ||
                [order indexOfObject: input] >= [order indexOfObject: node])
              {
                _status = YCodeBuildStatusFailed;
                [self
                    reportError:
                        @"Invalid or circular subproject order. Review the dependency graph before building.\n"];
                return NO;
              }
        }
    }
  _status = YCodeBuildStatusBuilding;
  [self clearOutput];
  [[_project dependencyEditor] buildStarted];

  if ([_delegate respondsToSelector: @selector (buildSystemDidStartBuild:)])
    {
      [(id)_delegate buildSystemDidStartBuild: self];
    }

  if ([_project isWorkspace])
    success = [self buildWorkspace: NO];
  else if ([buildSystem isEqualToString: @"xcode"])
    {
      success = [self buildWithXcode];
    }
  else if ([buildSystem isEqualToString: @"make"])
    {
      success = [self buildWithMake];
    }
  else if ([buildSystem isEqualToString: @"gnumake"])
    {
      success = [self buildWithGNUMake];
    }
  else if ([buildSystem isEqualToString: @"cmake"])
    {
      success = [self buildWithCMake];
    }
  else
    {
      // Default to make if available
      success = [self buildWithMake];
    }

  return success;
}

- (BOOL) clean
{
  if ([self isBusy])
    {
      return NO;
    }

  if (![[_project projectDirectoryPath] length])
    {
      _status = YCodeBuildStatusFailed;
      [self reportError: @"No project directory is available.\n"];
      return NO;
    }
  NSString *buildSystem = [self detectedBuildSystem];
  BOOL success = NO;

  _status = YCodeBuildStatusCleaning;
  [self clearOutput];

  if ([_delegate respondsToSelector: @selector (buildSystemDidStartClean:)])
    {
      [(id)_delegate buildSystemDidStartClean: self];
    }

  if ([_project isWorkspace])
    success = [self buildWorkspace: YES];
  else if ([buildSystem isEqualToString: @"xcode"])
    {
      success = [self cleanWithXcode];
    }
  else if ([buildSystem isEqualToString: @"make"])
    {
      success = [self cleanWithMake];
    }
  else if ([buildSystem isEqualToString: @"gnumake"])
    {
      success = [self cleanWithGNUMake];
    }
  else if ([buildSystem isEqualToString: @"cmake"])
    {
      success = [self cleanWithCMake];
    }
  else
    {
      success = [self cleanWithMake];
    }

  return success;
}

- (YCodeDebugger *) debugger
{
  if (!_debugger)
    {
      NSString *directory = [_project projectDirectoryPath];
      NSDictionary *settings =
          [directory length]
              ? [NSDictionary
                    dictionaryWithContentsOfFile:
                        [directory
                            stringByAppendingPathComponent: @".ycode.plist"]]
              : nil;
      id identifier = [settings objectForKey: @"DebuggerBackend"];
      if ([identifier isKindOfClass: [NSString class]])
        identifier =
            [identifier stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if (![identifier isKindOfClass: [NSString class]] || ![identifier length])
        identifier = @"gdb";
      _debugger = [[YCodeDebugger alloc] initWithBackendIdentifier: identifier];
      [_debugger setDelegate: self];
      [_debugger setSourceDirectory: [_project projectDirectoryPath]];
      if ([_project projectPath])
        [_debugger
            setBreakpointStorageKey:
                [@"YCodeBreakpoints:"
                    stringByAppendingString: [[_project projectPath]
                                                stringByStandardizingPath]]];
    }
  return _debugger;
}

- (BOOL) isPreparingDebugSession
{
  return _debugAfterBuild;
}

- (BOOL) isDebugging
{
  return _debugging;
}

- (BOOL) debug
{
  if ([self isBusy])
    return NO;
  if (![self debugger])
    {
      [self
          reportError:
              @"The selected debugger backend is unavailable. Check DebuggerBackend in .ycode.plist and the installed debugger bundles.\n"];
      return NO;
    }
  _debugAfterBuild = YES;
  if (![self run])
    {
      _debugAfterBuild = NO;
      return NO;
    }
  return YES;
}

- (void) debuggerInterruptInspection: (YCodeDebugger *)debugger
{
  if (_debugging && [_currentTask isRunning])
    [_currentTask interrupt];
}

- (void) debugger: (YCodeDebugger *)debugger sendCommand: (NSString *)command
{
  if (!_debugging || !_inputPipe || ![_currentTask isRunning])
    return;
  @try
    {
      [[_inputPipe fileHandleForWriting]
          writeData: [command dataUsingEncoding: NSUTF8StringEncoding]];
    }
  @catch (NSException *exception)
    {
      [self reportError: [NSString
                            stringWithFormat: @"Debugger input failed: %@\n",
                                             [exception reason]]];
    }
}

- (void) debugger: (YCodeDebugger *)debugger output: (NSString *)output
{
  [_buildOutput appendString: output];
  if ([_delegate respondsToSelector: @selector (buildSystem:
                                        didReceiveDebuggerOutput:)])
    [(id)_delegate buildSystem: self didReceiveDebuggerOutput: output];
  else if ([_delegate respondsToSelector: @selector (buildSystem:
                                               didReceiveOutput:)])
    [(id)_delegate buildSystem: self didReceiveOutput: output];
}

- (void) debugger: (YCodeDebugger *)debugger targetOutput: (NSString *)output
{
  [_buildOutput appendString: output];
  if ([_delegate respondsToSelector: @selector (buildSystem:didReceiveOutput:)])
    [(id)_delegate buildSystem: self didReceiveOutput: output];
}

- (void) debugger: (YCodeDebugger *)debugger
    stoppedAtFile: (NSString *)file
             line: (NSUInteger)line
{
  if (![file isAbsolutePath])
    file =
        [[_project projectDirectoryPath] stringByAppendingPathComponent: file];
  if ([_delegate respondsToSelector: @selector (buildSystem:
                                             stoppedAtFile:line:)])
    [(id)_delegate buildSystem: self stoppedAtFile: file line: line];
}

- (BOOL) run
{
  if ([self isBusy])
    return NO;
  if (![self runnableTarget]
      && !(([_project isDirectoryProject] || [_project isProjectCenterProject])
           && [[[_project settings] objectForKey: @"Executable"]
               isKindOfClass: [NSString class]]
           && [[[_project settings] objectForKey: @"Executable"] length]))
    {
      [self clearOutput];
      _status = YCodeBuildStatusFailed;
      [self
          reportError:
              [_project isDirectoryProject]
                  ? @"Use Run or Debug to select an executable, or set Executable in .ycode.plist and reopen the folder.\n"
                  : @"The project has no runnable application or command-line target.\n"];
      return NO;
    }
  _runAfterBuild = YES;
  if (![self build])
    {
      _runAfterBuild = NO;
      return NO;
    }
  return YES;
}

- (BOOL) launchProduct
{
  BOOL debug = _debugAfterBuild;
  _debugAfterBuild = NO;
#ifndef GNUSTEP
  XCConfigurationList *configurations =
      [[self runnableTarget] buildConfigurationList];
  XCBuildConfiguration *configuration =
      [configurations configurationWithName: _buildConfiguration];
  if (!configuration)
    configuration = [configurations defaultConfiguration];
  NSString *sdk = [[configuration buildSettings] objectForKey: @"SDKROOT"];
  if ([sdk hasPrefix: @"iphone"])
    {
      _status = YCodeBuildStatusFailed;
      [self
          reportError:
              @"Build succeeded. Run or debug this iOS target in Xcode using a simulator or device; Ycode's launcher supports desktop executables only.\n"];
      if ([_delegate respondsToSelector: @selector (buildSystemDidFinishRun:)])
        [(id)_delegate buildSystemDidFinishRun: self];
      return NO;
    }
#endif
  NSString *executablePath = [self findExecutable];
  if (!executablePath)
    {
      _status = YCodeBuildStatusFailed;
      [self
          reportError:
              @"Build succeeded, but the target executable could not be found.\n"];
      if ([_delegate respondsToSelector: @selector (buildSystemDidFinishRun:)])
        [(id)_delegate buildSystemDidFinishRun: self];
      return NO;
    }
  _gsWebRun = NO;
  _gsWebBrowserOpened = NO;
  NSEnumerator *components =
      [[executablePath pathComponents] objectEnumerator];
  NSString *component;
  while ((component = [components nextObject]))
    if ([[component pathExtension] isEqual: @"gswa"] ||
        [[component pathExtension] isEqual: @"woa"])
      _gsWebRun = YES;
  _status = YCodeBuildStatusRunning;
  _debugging = debug;
  if ([_delegate respondsToSelector: @selector (buildSystemDidStartRun:)])
    [(id)_delegate buildSystemDidStartRun: self];
  if (debug)
    {
      _debugging = YES;
      [[self debugger] reset];
      YCodeDebugger *session = [self debugger];
      NSString *path = [session launchCommandForExecutable: executablePath];
      NSArray *arguments =
          [session launchArgumentsForExecutable: executablePath];
      BOOL valid = [path isKindOfClass: [NSString class]] && [path length] &&
                   [arguments isKindOfClass: [NSArray class]];
      if (valid)
        {
          NSEnumerator *e = [arguments objectEnumerator];
          id argument;
          while ((argument = [e nextObject]))
            if (![argument isKindOfClass: [NSString class]])
              {
                valid = NO;
                break;
              }
        }
      if (!valid)
        {
          _debugging = NO;
          _status = YCodeBuildStatusFailed;
          [self
              reportError:
                  @"The debugger backend returned an invalid launch configuration.\n"];
          if ([_delegate
                  respondsToSelector: @selector (buildSystemDidFinishRun:)])
            [(id)_delegate buildSystemDidFinishRun: self];
          return NO;
        }
      return [self runCommand: path withArguments: arguments];
    }
  return [self runCommand: executablePath withArguments: [NSArray array]];
}

- (BOOL) test
{
  if ([self isBusy] || ![[_project projectDirectoryPath] length])
    return NO;
  [self clearOutput];
  _testFailed = NO;
  _status = YCodeBuildStatusTesting;
  if ([_delegate respondsToSelector: @selector (buildSystemDidStartTests:)])
    [(id)_delegate buildSystemDidStartTests: self];
  if ([[self detectedBuildSystem] isEqualToString: @"xcode"])
    {
#ifdef GNUSTEP
      RELEASE (_testBundles);
      _testBundles = [NSMutableArray new];
      NSEnumerator *enumerator =
          [[[_project project] targets] objectEnumerator];
      PBXTarget *target;
      while ((target = [enumerator nextObject]) != nil)
        {
          if (_targetName && ![[target name] isEqual: _targetName])
            continue;
          if (![target isKindOfClass: [PBXNativeTarget class]]
              || ![[target productType]
                  isEqual: @"com.apple.product-type.bundle.unit-test"])
            continue;
          NSString *product =
              [[(PBXNativeTarget *)target productReference] path];
          if (![product length])
            continue;
          NSString *path = [[[_project projectDirectoryPath]
              stringByAppendingPathComponent:
                  [NSString
                      stringWithFormat: @"build/%@/Products", [target name]]]
              stringByAppendingPathComponent: product];
          NSMutableDictionary *test =
              [NSMutableDictionary dictionaryWithObject: path forKey: @"bundle"];
          NSString *host = [self testHostProductForTarget: target];
          if (host)
            [test setObject: host forKey: @"host"];
          [_testBundles addObject: test];
        }
      if (![_testBundles count])
        {
          _status = YCodeBuildStatusFailed;
          [self reportError: @"No XCTest targets are available.\n"];
          if ([_delegate respondsToSelector: @selector
                         (buildSystemDidFinishTests:success:)])
            [(id)_delegate buildSystemDidFinishTests: self success: NO];
          return NO;
        }
      _testAfterBuild = YES;
      return [self buildWithXcode];
#else
      return [self testWithXcode];
#endif
    }
  return [self testWithMake];
}

- (NSString *) testHostProductForTarget: (PBXTarget *)target
{
  XCBuildConfiguration *configuration = [[target buildConfigurationList]
      configurationWithName: _buildConfiguration];
  if (!configuration)
    configuration = [[target buildConfigurationList] defaultConfiguration];
  NSString *host = [[configuration buildSettings] objectForKey: @"TEST_HOST"];
  if (!host)
    {
      configuration = [[[_project project] buildConfigurationList]
          configurationWithName: _buildConfiguration];
      host = [[configuration buildSettings] objectForKey: @"TEST_HOST"];
    }
  if (![host isKindOfClass: [NSString class]] || ![host length])
    return nil;
  NSEnumerator *targets = [[[_project project] targets] objectEnumerator];
  PBXTarget *candidate;
  while ((candidate = [targets nextObject]) != nil)
    {
      if (![candidate isKindOfClass: [PBXNativeTarget class]]
          || ![[candidate productType]
              isEqual: @"com.apple.product-type.application"])
        continue;
      NSString *product =
          [[(PBXNativeTarget *)candidate productReference] path];
      if (![product length])
        continue;
      BOOL matches = [[host pathComponents] containsObject: product];
      NSEnumerator *dependencies = [[target dependencies] objectEnumerator];
      PBXTargetDependency *dependency;
      while ((dependency = [dependencies nextObject]) != nil)
        if ([dependency target] == candidate)
          matches = YES;
      if (matches)
        return [[[_project projectDirectoryPath]
            stringByAppendingPathComponent:
                [NSString
                    stringWithFormat: @"build/%@/Products", [candidate name]]]
            stringByAppendingPathComponent: product];
    }
  // Preserve an unresolved host as a failure, rather than running hosted tests standalone.
  return host;
}

- (BOOL) launchNextTestBundle
{
  if (![_testBundles count])
    return NO;
  NSDictionary *test = [[[_testBundles objectAtIndex: 0] retain] autorelease];
  [_testBundles removeObjectAtIndex: 0];
  NSString *path = [test objectForKey: @"bundle"];
  NSString *host = [test objectForKey: @"host"];
  if (!host)
    return [self runCommand: @"xctest"
              withArguments: [NSArray arrayWithObject: path]];

  NSString *helper = [[NSBundle mainBundle] pathForResource: @"YCodeTestHost"
                                                     ofType: @"bundle"];
  NSString *executable = [[NSBundle bundleWithPath: host] executablePath];
  if (![executable length])
    executable = [host
        stringByAppendingPathComponent: [[host lastPathComponent]
                                           stringByDeletingPathExtension]];
  if (!helper
      || ![[NSFileManager defaultManager] isExecutableFileAtPath: executable])
    {
      [self
          reportError:
              [NSString
                  stringWithFormat:
                      @"Cannot start hosted XCTest: host application or YCodeTestHost helper is missing (%@).\n",
                      host]];
      _testFailed = YES;
      [_testBundles removeAllObjects];
      _status = YCodeBuildStatusFailed;
      if ([_delegate respondsToSelector: @selector
                     (buildSystemDidFinishTests:success:)])
        [(id)_delegate buildSystemDidFinishTests: self success: NO];
      return NO;
    }
  return [self
         runCommand: executable
      withArguments: [NSArray arrayWithObjects: @"-GSAppKitUserBundles",
                                              [[NSArray arrayWithObject: helper]
                                                  description],
                                              @"-YCodeTestBundle", path, nil]];
}

- (BOOL) archive
{
  if ([self isBusy])
    {
      return NO;
    }

  NSString *buildSystem = [self detectedBuildSystem];

  if ([buildSystem isEqualToString: @"xcode"])
    {
      return [self archiveWithXcode];
    }
  else
    {
      return [self archiveWithMake];
    }
}

- (void) stop
{
  if (_runStopped)
    return;
  _runStopped = _currentTask && _status == YCodeBuildStatusRunning;
  _testAfterBuild = NO;
  [_testBundles removeAllObjects];
  _debugAfterBuild = NO;
  if (_debugging)
    {
      [_debugger performAction: YCodeDebuggerStop];
      [_debugger reset];
    }
  _runAfterBuild = NO;
  _configureBeforeBuild = NO;
  if (_currentTask && _status != YCodeBuildStatusCancelled)
    {
      if (!_runStopped)
        {
          _status = YCodeBuildStatusCancelled;
          [[NSNotificationCenter defaultCenter]
              postNotificationName: @"YCodeBuildStatusChanged"
                            object: self];
        }
      if ([_currentTask isRunning])
        [_currentTask terminate];
    }
}

- (NSString *) xcodeCommand
{
#ifdef GNUSTEP
  return @"buildtool";
#else
  return @"xcodebuild";
#endif
}

#pragma mark - Build System Specific Methods

- (BOOL) buildWorkspace: (BOOL)clean
{
  NSString *rules =
      [_project workspaceRulesForConfiguration: _buildConfiguration ?: @"Debug"
                                         clean: clean];
  NSString *file = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[NSProcessInfo processInfo]
                                         globallyUniqueString]];
  if (!rules
      || ![rules writeToFile: file
                  atomically: YES
                    encoding: NSUTF8StringEncoding
                       error: NULL])
    {
      _status = YCodeBuildStatusFailed;
      [self
          reportError:
              @"Cannot plan workspace. Check member paths, makefiles and dependencies for missing projects or cycles.\n"];
      if (!clean)
        [[_project dependencyEditor] buildFinished: @"Failed"];
      if (clean &&
          [_delegate
              respondsToSelector: @selector (buildSystemDidFinishClean:)])
        [(id)_delegate buildSystemDidFinishClean: self];
      else if (!clean &&
               [_delegate respondsToSelector: @selector
                          (buildSystemDidFinishBuild:success:)])
        [(id)_delegate buildSystemDidFinishBuild: self success: NO];
      return NO;
    }
  ASSIGN (_workspaceRules, file);
  NSString *jobs = [NSString
      stringWithFormat: @"-j%lu",
                       (unsigned long)MAX (1, [[NSProcessInfo processInfo]
                                                  activeProcessorCount])];
  BOOL launched =
      [self runCommand: @"make"
          withArguments: [NSArray arrayWithObjects: @"-f", file, jobs,
                                                  @"workspace", nil]];
  if (!launched)
    [self releaseTask];
  return launched;
}

- (BOOL) buildWithXcode
{
  NSString *projectPath = [_project projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: _buildConfiguration];

  NSString *target = _targetName;
  if (_runAfterBuild && !target && !_scheme)
    target = [[self runnableTarget] name];
  if (target)
    {
      [arguments addObject: @"-target"];
      [arguments addObject: target];
    }
  if (_scheme)
    {
      [arguments addObject: @"-scheme"];
      [arguments addObject: _scheme];
    }

  [arguments addObject: @"build"];

  return [self runCommand: [self xcodeCommand] withArguments: arguments];
}

- (NSArray *) makeArgumentsForSetting: (NSString *)key
                       defaultTarget: (NSString *)fallback
{
  NSMutableArray *arguments = [NSMutableArray array];
  BOOL makeProject =
      [_project isDirectoryProject] || [_project isProjectCenterProject];
  id target = makeProject ? [[_project settings] objectForKey: key] : nil;
  if (makeProject && [key isEqual: @"BuildTarget"] && [_targetName length]
      && ([_project isDirectoryProject] ||
          [[_project buildTargetNames] containsObject: _targetName]))
    target = _targetName;
  if (![target isKindOfClass: [NSString class]] || ![target length])
    target = fallback;
  if (target)
    {
      [arguments addObject: @"--"];
      [arguments addObject: target];
    }
  return arguments;
}

- (BOOL) buildWithMake
{
  return [self runCommand: @"make"
            withArguments: [self makeArgumentsForSetting: @"BuildTarget"
                                          defaultTarget: nil]];
}

- (BOOL) buildWithGNUMake
{
  NSMutableArray *arguments = [NSMutableArray array];
  NSUInteger jobs = [[NSProcessInfo processInfo] activeProcessorCount];
  if (jobs < 1)
    jobs = 1;
  [arguments
      addObject: [NSString stringWithFormat: @"-j%lu", (unsigned long)jobs]];
  if ([_buildConfiguration isEqual: @"Debug"])
    [arguments addObject: @"debug=yes"];
  else if ([_buildConfiguration isEqual: @"Release"])
    [arguments addObject: @"debug=no"];
  [arguments addObjectsFromArray: [self makeArgumentsForSetting: @"BuildTarget"
                                                 defaultTarget: nil]];
  return [self runCommand: @"make" withArguments: arguments];
}

- (NSArray *) cmakeBuildArguments
{
  NSMutableArray *arguments =
      [NSMutableArray arrayWithObjects: @"--build", @"build", @"--config",
                                       _buildConfiguration ?: @"Debug", nil];
  if ([_targetName length])
    [arguments
        addObjectsFromArray: [NSArray arrayWithObjects: @"--target", _targetName,
                                                      nil]];
  return arguments;
}

- (BOOL) buildWithCMake
{
  _configureBeforeBuild = YES;
  return [self
         runCommand: @"cmake"
      withArguments:
          [NSArray
              arrayWithObjects: @"-S", @".", @"-B", @"build",
                               @"-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
                               [@"-DCMAKE_BUILD_TYPE="
                                   stringByAppendingString: _buildConfiguration
                                                               ?: @"Debug"],
                               nil]];
}

- (BOOL) cleanWithXcode
{
  NSString *projectPath = [_project projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: _buildConfiguration];
  [arguments addObject: @"clean"];

  return [self runCommand: [self xcodeCommand] withArguments: arguments];
}

- (BOOL) cleanWithMake
{
  return [self runCommand: @"make"
            withArguments: [self makeArgumentsForSetting: @"CleanTarget"
                                          defaultTarget: @"clean"]];
}

- (BOOL) cleanWithGNUMake
{
  return [self runCommand: @"make"
            withArguments: [self makeArgumentsForSetting: @"CleanTarget"
                                          defaultTarget: @"clean"]];
}

- (BOOL) cleanWithCMake
{
  return
      [self runCommand: @"cmake"
          withArguments: [NSArray arrayWithObjects: @"--build", @"build",
                                                  @"--target", @"clean", nil]];
}

- (BOOL) testWithXcode
{
  NSString *projectPath = [_project projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: _buildConfiguration];
  if (_scheme)
    [arguments addObjectsFromArray: [NSArray arrayWithObjects: @"-scheme",
                                                             _scheme, nil]];
  if (_targetName)
    [arguments
        addObjectsFromArray: [NSArray arrayWithObjects: @"-target", _targetName,
                                                      nil]];
  [arguments addObject: @"test"];

  return [self runCommand: [self xcodeCommand] withArguments: arguments];
}

- (BOOL) testWithMake
{
  return [self runCommand: @"make"
            withArguments: [self makeArgumentsForSetting: @"TestTarget"
                                          defaultTarget: [self hasGNUmakefile]
                                                            ? @"check"
                                                            : @"test"]];
}

- (BOOL) archiveWithXcode
{
  NSString *projectPath = [_project projectPath];
  if (!projectPath)
    {
      return NO;
    }

  NSMutableArray *arguments = [NSMutableArray array];
  [arguments addObject: @"-project"];
  [arguments addObject: projectPath];
  [arguments addObject: @"-configuration"];
  [arguments addObject: @"Release"];
  [arguments addObject: @"archive"];

  return [self runCommand: [self xcodeCommand] withArguments: arguments];
}

- (BOOL) archiveWithMake
{
  return [self runCommand: @"make"
            withArguments: [NSArray arrayWithObject: @"install"]];
}

#pragma mark - Command Execution

- (BOOL) runCommand: (NSString *)command withArguments: (NSArray *)arguments
{
  if (!command)
    {
      return NO;
    }

  if (_currentTask)
    return NO;
  NSDictionary *environment = [self environmentForArchitecture];
  if (!environment)
    {
      BOOL testing = _status == YCodeBuildStatusTesting || _testAfterBuild;
      BOOL cleaning = _status == YCodeBuildStatusCleaning;
      _status = YCodeBuildStatusFailed;
      _runAfterBuild = _debugAfterBuild = _testAfterBuild = NO;
      if (testing &&
          [_delegate respondsToSelector: @selector
                     (buildSystemDidFinishTests:success:)])
        [(id)_delegate buildSystemDidFinishTests: self success: NO];
      else if (cleaning &&
               [_delegate
                   respondsToSelector: @selector (buildSystemDidFinishClean:)])
        [(id)_delegate buildSystemDidFinishClean: self];
      else if ([_delegate respondsToSelector: @selector
                          (buildSystemDidFinishBuild:success:)])
        [(id)_delegate buildSystemDidFinishBuild: self success: NO];
      return NO;
    }
  if (_status == YCodeBuildStatusBuilding || _testAfterBuild)
    {
      NSString *fragments = [[self compilationDatabaseDirectory]
          stringByAppendingPathComponent: @"fragments"];
      if ([[NSFileManager defaultManager] createDirectoryAtPath: fragments
                                    withIntermediateDirectories: YES
                                                     attributes: nil
                                                          error: NULL])
        {
          NSMutableDictionary *captureEnvironment =
              [NSMutableDictionary dictionaryWithDictionary: environment];
          [captureEnvironment setObject: fragments
                                 forKey: @"YCODE_CDB_FRAGMENTS"];
          NSString *helper =
              [[NSBundle mainBundle] pathForResource: @"ycode-compiler-capture"
                                              ofType: nil];
          if (![command isEqual: @"cmake"] &&
              [[NSFileManager defaultManager] isExecutableFileAtPath: helper])
            {
              NSString *wrappers = [[self compilationDatabaseDirectory]
                  stringByAppendingPathComponent: @"compilers"];
              NSFileManager *manager = [NSFileManager defaultManager];
              [manager createDirectoryAtPath: wrappers
                  withIntermediateDirectories: YES
                                   attributes: nil
                                        error: NULL];
              NSString *originalPath =
                  [environment objectForKey: @"PATH"] ?: @"/usr/bin:/bin";
              NSArray *directories =
                  [originalPath componentsSeparatedByString: @":"];
              NSMutableArray *names = [NSMutableArray
                  arrayWithObjects: @"cc", @"c++", @"gcc", @"g++", @"clang",
                                   @"clang++", nil];
              int version;
              for (version = 10; version <= 30; version++)
                {
                  [names addObject: [NSString
                                       stringWithFormat: @"clang-%d", version]];
                  [names addObject: [NSString stringWithFormat: @"clang++-%d",
                                                              version]];
                  [names addObject: [NSString
                                       stringWithFormat: @"gcc-%d", version]];
                  [names addObject: [NSString
                                       stringWithFormat: @"g++-%d", version]];
                }
              NSMutableDictionary *compilers =
                  [NSMutableDictionary dictionary];
              NSEnumerator *namesEnumerator = [names objectEnumerator];
              NSString *name;
              while ((name = [namesEnumerator nextObject]))
                {
                  NSEnumerator *pathsEnumerator =
                      [directories objectEnumerator];
                  NSString *search;
                  while ((search = [pathsEnumerator nextObject]))
                    {
                      NSString *candidate =
                          [search stringByAppendingPathComponent: name];
                      if (![candidate isAbsolutePath]
                          || ![manager isExecutableFileAtPath: candidate])
                        continue;
                      NSString *link =
                          [wrappers stringByAppendingPathComponent: name];
                      [manager removeItemAtPath: link error: NULL];
                      if ([manager createSymbolicLinkAtPath: link
                                        withDestinationPath: helper
                                                      error: NULL])
                        [compilers setObject: candidate forKey: name];
                      break;
                    }
                }
              NSData *mapping =
                  [NSJSONSerialization dataWithJSONObject: compilers
                                                  options: 0
                                                    error: NULL];
              NSString *json = AUTORELEASE ([[NSString alloc]
                  initWithData: mapping
                      encoding: NSUTF8StringEncoding]);
              if (json)
                {
                  [captureEnvironment setObject: json
                                         forKey: @"YCODE_REAL_COMPILERS"];
                  [captureEnvironment setObject: originalPath
                                         forKey: @"YCODE_CAPTURE_PATH"];
                  [captureEnvironment
                      setObject: [NSString stringWithFormat: @"%@:%@", wrappers,
                                                           originalPath]
                         forKey: @"PATH"];
                }
            }
          environment = captureEnvironment;
        }
    }
  if ([[self architecture] length])
    {
      NSMutableArray *selectedArguments =
          [NSMutableArray arrayWithArray: arguments];
      if ([command isEqual: @"make"])
        [selectedArguments
            insertObject: [@"ARCH=" stringByAppendingString: [self architecture]]
                 atIndex: 0];
#ifndef GNUSTEP
      if ([command isEqual: @"xcodebuild"])
        [selectedArguments
            addObjectsFromArray: [NSArray arrayWithObjects: @"-arch",
                                                          [self architecture],
                                                          nil]];
#endif
      arguments = selectedArguments;
    }
  _taskTerminated = _outputClosed = _errorClosed = NO;
  _runStopped = NO;

  _currentTask = [[NSTask alloc] init];
#ifdef _WIN32
  [_currentTask setLaunchPath: command];
  [_currentTask setArguments: arguments];
#else
  // env resolves tool names using the same PATH as the child environment.
  if ([command isAbsolutePath])
    {
      [_currentTask setLaunchPath: command];
      [_currentTask setArguments: arguments];
    }
  else
    {
#ifdef __HAIKU__
      [_currentTask setLaunchPath: @"/bin/env"];
#else
      [_currentTask setLaunchPath: @"/usr/bin/env"];
#endif
      NSMutableArray *resolvedArguments =
          [NSMutableArray arrayWithObject: command];
      [resolvedArguments addObjectsFromArray: arguments];
      [_currentTask setArguments: resolvedArguments];
    }
#endif
  [_currentTask setEnvironment: environment];

  if (_project)
    {
      [_currentTask setCurrentDirectoryPath: [_project projectDirectoryPath]];
    }

  if (_debugging)
    {
      _inputPipe = [NSPipe new];
      [_currentTask setStandardInput: _inputPipe];
    }

  // Set up pipes for output
  _outputPipe = [[NSPipe alloc] init];
  _errorPipe = [[NSPipe alloc] init];
  [_currentTask setStandardOutput: _outputPipe];
  [_currentTask setStandardError: _errorPipe];

  // Set up output monitoring
  [[NSNotificationCenter defaultCenter]
      addObserver: self
         selector: @selector (taskDidTerminate:)
             name: NSTaskDidTerminateNotification
           object: _currentTask];

  NSFileHandle *outputHandle = [_outputPipe fileHandleForReading];
  NSFileHandle *errorHandle = [_errorPipe fileHandleForReading];

  [[NSNotificationCenter defaultCenter]
      addObserver: self
         selector: @selector (outputDataAvailable:)
             name: NSFileHandleReadCompletionNotification
           object: outputHandle];

  [[NSNotificationCenter defaultCenter]
      addObserver: self
         selector: @selector (errorDataAvailable:)
             name: NSFileHandleReadCompletionNotification
           object: errorHandle];

  @try
    {
      [_currentTask launch];
      [outputHandle readInBackgroundAndNotify];
      [errorHandle readInBackgroundAndNotify];
      if (_debugging)
        [_debugger debuggerDidLaunch];
      return YES;
    }
  @catch (NSException *exception)
    {
      [self
          reportError: [NSString stringWithFormat: @"Failed to launch %@: %@\n",
                                                 command, [exception reason]]];
      _taskTerminated = _outputClosed = _errorClosed = YES;
      _terminationStatus = 1;
      [self finishTaskIfReady];
      return NO;
    }
}

- (PBXNativeTarget *) runnableTarget
{
  NSString *selection = _targetName ?: _scheme;
  // A selected make goal controls the build, not the runnable product.
  if ([_project isProjectCenterProject] && [_targetName length] &&
      [[_project buildTargetNames] containsObject: _targetName])
    selection = nil;
  {
    NSEnumerator *targetEnumerator =
        [[[_project project] targets] objectEnumerator];
    PBXTarget *target;
    while ((target = [targetEnumerator nextObject]) != nil)
      {
        if (selection && ![[target name] isEqualToString: selection])
          continue;
        if ([target isKindOfClass: [PBXNativeTarget class]]
            && ([[target productType]
                    isEqualToString: @"com.apple.product-type.application"]
                || [[target productType]
                    isEqualToString: @"com.apple.product-type.tool"]))
          return (PBXNativeTarget *)target;
      }
  }
  return nil;
}

- (NSString *) findExecutable
{
  id path = [[_project settings] objectForKey: @"Executable"];
  if ([_project isDirectoryProject]
      || ([_project isProjectCenterProject] &&
          [path isKindOfClass: [NSString class]] && [path length]))
    {
      if (![path isKindOfClass: [NSString class]] || ![path length])
        return nil;
      if (![path isAbsolutePath])
        path = [[_project projectDirectoryPath]
            stringByAppendingPathComponent: path];
      BOOL directory = NO;
      NSFileManager *manager = [NSFileManager defaultManager];
      if (![manager fileExistsAtPath: path isDirectory: &directory])
        return nil;
      if (directory)
        path = [[NSBundle bundleWithPath: path] executablePath];
      return [path length] &&
                     [manager fileExistsAtPath: path isDirectory: &directory]
                     && !directory && [manager isExecutableFileAtPath: path]
                 ? path
                 : nil;
    }
  PBXNativeTarget *target = [self runnableTarget];
  NSString *product = [[target productReference] path];
  NSString *directory = [_project projectDirectoryPath];
  if (!target || !product || !directory)
    return nil;
  NSArray *roots = [NSArray
      arrayWithObjects: [directory
                           stringByAppendingPathComponent:
                               [NSString stringWithFormat: @"build/%@/Products",
                                                          [target name]]],
                       [directory stringByAppendingPathComponent:
                                      [@"build" stringByAppendingPathComponent:
                                                    _buildConfiguration]],
                       [directory stringByAppendingPathComponent: @"build"],
                       [directory stringByAppendingPathComponent: @"obj"],
                       directory, nil];
  NSFileManager *manager = [NSFileManager defaultManager];
  {
    NSEnumerator *rootEnumerator = [roots objectEnumerator];
    NSString *root;
    while ((root = [rootEnumerator nextObject]) != nil)
      {
        NSString *path = [root stringByAppendingPathComponent: product];
        if ([[product pathExtension] isEqualToString: @"app"])
          {
            NSString *executable =
                [[NSBundle bundleWithPath: path] executablePath];
            if (executable && [manager isExecutableFileAtPath: executable])
              return executable;
            NSString *name =
                [[product lastPathComponent] stringByDeletingPathExtension];
            NSArray *relativePaths = [NSArray
                arrayWithObjects: [@"Contents/MacOS"
                                     stringByAppendingPathComponent: name],
                                 name, nil];
            {
              NSEnumerator *relativeEnumerator =
                  [relativePaths objectEnumerator];
              NSString *relative;
              while ((relative = [relativeEnumerator nextObject]) != nil)
                {
                  executable = [path stringByAppendingPathComponent: relative];
                  if ([manager isExecutableFileAtPath: executable])
                    return executable;
                }
            }
          }
        else
          {
            BOOL directoryFlag = NO;
            if ([manager fileExistsAtPath: path isDirectory: &directoryFlag]
                && !directoryFlag && [manager isExecutableFileAtPath: path])
              return path;
          }
      }
  }
  return nil;
}

#pragma mark - Task Notifications

- (void) releaseTask
{
  if (_workspaceRules)
    {
      [[NSFileManager defaultManager] removeItemAtPath: _workspaceRules
                                                 error: NULL];
      DESTROY (_workspaceRules);
    }
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  if (_currentTask)
    [center removeObserver: self name: nil object: _currentTask];
  if (_outputPipe)
    [center removeObserver: self
                      name: nil
                    object: [_outputPipe fileHandleForReading]];
  if (_errorPipe)
    [center removeObserver: self
                      name: nil
                    object: [_errorPipe fileHandleForReading]];
  RELEASE (_inputPipe);
  _inputPipe = nil;
  _debugging = NO;
  [_debugger reset];
  RELEASE (_currentTask);
  _currentTask = nil;
  RELEASE (_outputPipe);
  _outputPipe = nil;
  RELEASE (_errorPipe);
  _errorPipe = nil;
}

- (void) taskDidTerminate: (NSNotification *)notification
{
  if ([notification object] != _currentTask)
    return;
  _terminationStatus = [_currentTask terminationStatus];
  if (_status == YCodeBuildStatusRunning &&
      [_currentTask terminationReason] == NSTaskTerminationReasonUncaughtSignal
      && _terminationStatus == SIGINT)
    _runStopped = YES;
  _taskTerminated = YES;
  [self finishTaskIfReady];
}

- (void) finishTaskIfReady
{
  if (!_taskTerminated || !_outputClosed || !_errorClosed)
    return;
  BOOL success = (_terminationStatus == 0 || _runStopped);
  YCodeBuildStatus operation = _status;
  [self mergeCompilationDatabase];
  if (operation == YCodeBuildStatusBuilding)
    [[NSNotificationCenter defaultCenter]
        postNotificationName: @"YCodeCompilationDatabaseChanged"
                      object: self];
  BOOL launch
      = _runAfterBuild && success && operation == YCodeBuildStatusBuilding;
  [self releaseTask];
  _runStopped = NO;
  if (_configureBeforeBuild && success
      && operation == YCodeBuildStatusBuilding)
    {
      _configureBeforeBuild = NO;
      [self runCommand: @"cmake" withArguments: [self cmakeBuildArguments]];
      return;
    }
  _configureBeforeBuild = NO;
  _runAfterBuild = NO;
  if (!launch)
    _debugAfterBuild = NO;
  if (operation == YCodeBuildStatusCancelled)
    {
      [[_project dependencyEditor] buildFinished: @"Cancelled"];
      if ([_delegate respondsToSelector: @selector (buildSystemDidCancel:)])
        [(id)_delegate buildSystemDidCancel: self];
      return;
    }
  _status = success ? YCodeBuildStatusSuccess : YCodeBuildStatusFailed;
  if (operation == YCodeBuildStatusTesting)
    {
      BOOL built = _testAfterBuild;
      _testAfterBuild = NO;
      if (!success)
        _testFailed = YES;
      if ((!built || success) && [_testBundles count])
        {
          _status = YCodeBuildStatusTesting;
          [self launchNextTestBundle];
          return;
        }
      [_testBundles removeAllObjects];
      _status = _testFailed ? YCodeBuildStatusFailed : YCodeBuildStatusSuccess;
      if ([_delegate respondsToSelector: @selector
                     (buildSystemDidFinishTests:success:)])
        [(id)_delegate buildSystemDidFinishTests: self success: !_testFailed];
    }
  else if (operation == YCodeBuildStatusBuilding)
    {
      [[_project dependencyEditor]
          buildFinished: success ? @"Built" : @"Failed"];
      if ([_delegate respondsToSelector: @selector
                     (buildSystemDidFinishBuild:success:)])
        [(id)_delegate buildSystemDidFinishBuild: self success: success];
      if (launch)
        [self launchProduct];
    }
  else if (operation == YCodeBuildStatusRunning)
    {
      if (success)
        _status = YCodeBuildStatusIdle;
      if ([_delegate respondsToSelector: @selector (buildSystemDidFinishRun:)])
        [(id)_delegate buildSystemDidFinishRun: self];
    }
  else if (operation == YCodeBuildStatusCleaning)
    {
      if ([_delegate
              respondsToSelector: @selector (buildSystemDidFinishClean:)])
        [(id)_delegate buildSystemDidFinishClean: self];
    }
}

- (void) reportError: (NSString *)message
{
  [_buildErrors appendString: message];
  if ([_delegate respondsToSelector: @selector (buildSystem:didReceiveError:)])
    [(id)_delegate buildSystem: self didReceiveError: message];
}

- (void) receiveData: (NSNotification *)notification error: (BOOL)isError
{
  NSFileHandle *handle = [notification object];
  NSFileHandle *expected = isError ? [_errorPipe fileHandleForReading]
                                   : [_outputPipe fileHandleForReading];
  if (handle != expected)
    return;
  NSData *data =
      [[notification userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if ([data length] == 0)
    {
      if (isError)
        _errorClosed = YES;
      else
        _outputClosed = YES;
      [self finishTaskIfReady];
      return;
    }
  if (_debugging && !isError)
    {
      [_debugger receiveData: data];
      [handle readInBackgroundAndNotify];
      return;
    }
  NSString *output
      = AUTORELEASE ([[NSString alloc] initWithData: data
                                           encoding: NSUTF8StringEncoding]);
  if (!output)
    output = AUTORELEASE ([[NSString alloc]
        initWithData: data
            encoding: NSISOLatin1StringEncoding]);
  if (isError)
    {
      [self reportError: output];
    }
  else
    {
      [_buildOutput appendString: output];
      if ([_delegate respondsToSelector: @selector (buildSystem:
                                              didReceiveOutput:)])
        [(id)_delegate buildSystem: self didReceiveOutput: output];
    }
  if (_status == YCodeBuildStatusBuilding && !isError)
    [[_project dependencyEditor] buildOutput: output];
  [self openGSWebBrowserFromOutput: isError ? _buildErrors : _buildOutput];
  [handle readInBackgroundAndNotify];
}

- (void) openGSWebBrowserFromOutput: (NSString *)output
{
  if (!_gsWebRun || _gsWebBrowserOpened || _debugging
      || _status != YCodeBuildStatusRunning || _runStopped)
    return;
  output = [output stringByReplacingOccurrencesOfString: @"\r\n"
                                             withString: @"\n"];
  NSString *marker = @"Application running. To use direct connect enter\n";
  NSRange start = [output rangeOfString: marker];
  if (start.location == NSNotFound)
    return;
  NSUInteger offset = NSMaxRange (start);
  NSRange end =
      [output rangeOfString: @"\n"
                    options: 0
                      range: NSMakeRange (offset, [output length] - offset)];
  if (end.location == NSNotFound)
    return; // A pipe read can split the startup message or URL anywhere.
  NSString *address = [[output
      substringWithRange: NSMakeRange (offset, end.location - offset)]
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  NSURL *url = [NSURL URLWithString: address];
  if (![[url host] length]
      || (![[url scheme] isEqual: @"http"] && ![[url scheme] isEqual: @"https"]))
    return;
  _gsWebBrowserOpened = YES;
  if (![self openGSWebURL: url])
    [self
        reportError:
            @"Unable to open a browser. Open the server URL shown above manually.\n"];
}

- (BOOL) openGSWebURL: (NSURL *)url
{
  if ([YCodePreferences useSystemBrowser])
    return [self openSystemURL: url];
  return [self openWorkspaceURL: url] || [self openSystemURL: url];
}

- (BOOL) openWorkspaceURL: (NSURL *)url
{
  NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
#ifdef GNUSTEP
  // Avoid NSWorkspace's missing-handler alert before its OS fallback.
  if ([[workspace getBestAppInRole: nil forScheme: [url scheme]] length] &&
      [workspace openURL: url])
    return YES;
#else
  if ([workspace openURL: url])
    return YES;
#endif
  return NO;
}

- (BOOL) openSystemURL: (NSURL *)url
{
  NSString *tool;
#if defined(_WIN32)
  tool = @"explorer.exe";
#elif defined(__APPLE__)
  tool = @"/usr/bin/open";
#else
  tool = @"xdg-open";
#endif
#ifdef GNUSTEP
  tool = [NSTask launchPathForTool: tool];
#endif
  if (![tool length])
    return NO;
  @try
    {
      // Pass the URL as one argument; never invoke a shell or wait for the browser.
      return [NSTask
                 launchedTaskWithLaunchPath: tool
                                  arguments: [NSArray arrayWithObject:
                                                         [url absoluteString]]]
             != nil;
    }
  @catch (NSException *exception)
    {
      return NO;
    }
}

- (void) outputDataAvailable: (NSNotification *)notification
{
  [self receiveData: notification error: NO];
}

- (void) errorDataAvailable: (NSNotification *)notification
{
  [self receiveData: notification error: YES];
}

#pragma mark - Build Output

- (NSString *) buildOutput
{
  return _buildOutput;
}

- (NSString *) buildErrors
{
  return _buildErrors;
}

- (void) clearOutput
{
  [_buildOutput setString: @""];
  [_buildErrors setString: @""];
}

#pragma mark - Build Environment

- (NSDictionary *) buildEnvironment
{
  return _buildEnvironment;
}

- (void) setBuildEnvironment: (NSDictionary *)environment
{
  [_buildEnvironment setDictionary: environment];
}

- (void) setEnvironmentVariable: (NSString *)value forKey: (NSString *)key
{
  if (key && value)
    {
      [_buildEnvironment setObject: value forKey: key];
    }
}

#pragma mark - Build System Detection

- (NSString *) detectedBuildSystem
{
  if ([_project isDirectoryProject])
    return [self hasGNUmakefile] ? @"gnumake" : @"make";
  if ([self hasXcodeProject])
    {
      return @"xcode";
    }
  else if ([self hasGNUmakefile])
    {
      return @"gnumake";
    }
  else if ([self hasCMakeLists])
    {
      return @"cmake";
    }
  else if ([self hasMakefile])
    {
      return @"make";
    }

  return @"unknown";
}

- (BOOL) hasXcodeProject
{
  NSString *projectPath = [_project projectPath];
  return projectPath &&
         [[projectPath pathExtension] isEqualToString: @"xcodeproj"];
}

- (BOOL) hasMakefile
{
  NSString *projectDir = [_project projectDirectoryPath];
  if (!projectDir)
    return NO;

  NSString *makefilePath =
      [projectDir stringByAppendingPathComponent: @"Makefile"];
  return [[NSFileManager defaultManager] fileExistsAtPath: makefilePath] ||
         [[NSFileManager defaultManager]
             fileExistsAtPath: [projectDir
                                  stringByAppendingPathComponent: @"makefile"]];
}

- (BOOL) hasCMakeLists
{
  NSString *projectDir = [_project projectDirectoryPath];
  if (!projectDir)
    return NO;

  NSString *cmakeListsPath =
      [projectDir stringByAppendingPathComponent: @"CMakeLists.txt"];
  return [[NSFileManager defaultManager] fileExistsAtPath: cmakeListsPath];
}

- (BOOL) hasGNUmakefile
{
  NSString *projectDir = [_project projectDirectoryPath];
  if (!projectDir)
    return NO;

  NSString *gnumakefilePath =
      [projectDir stringByAppendingPathComponent: @"GNUmakefile"];
  return [[NSFileManager defaultManager] fileExistsAtPath: gnumakefilePath];
}

@end
