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

#ifndef _YCODEBUILDSYSTEM_H_
#define _YCODEBUILDSYSTEM_H_

#import <Foundation/Foundation.h>
#import "YCodeDebugger.h"

@class YCodeProject;

/**
 * Build-system lifecycle state. Busy states describe active work; success,
 * failure, and cancellation describe the latest completed operation.
 */
typedef enum
{
  /** No operation has started. */
  YCodeBuildStatusIdle,
  /** A build is active. */
  YCodeBuildStatusBuilding,
  /** The selected executable is running. */
  YCodeBuildStatusRunning,
  /** A clean operation is active. */
  YCodeBuildStatusCleaning,
  /** Test execution is active. */
  YCodeBuildStatusTesting,
  /** The latest operation succeeded. */
  YCodeBuildStatusSuccess,
  /** The latest operation failed. */
  YCodeBuildStatusFailed,
  /** The operation was cancelled. */
  YCodeBuildStatusCancelled
} YCodeBuildStatus;

/**
 * Marker protocol for build-system delegates. Optional event methods are
 * declared in the NSObject category of the same name.
 */
@protocol YCodeBuildSystemDelegate <NSObject>
@end

/** Informal delegate methods are dispatched only when implemented. */
@interface NSObject (YCodeBuildSystemDelegate)
/**
 * Receives a chunk of debugger console output.
 */
- (void) buildSystem: (id)buildSystem
    didReceiveDebuggerOutput: (NSString *)output;

/**
 * Receives the stopped debugger's source path and one-based line number.
 */
- (void) buildSystem: (id)buildSystem
      stoppedAtFile: (NSString *)file
               line: (NSUInteger)line;

/**
 * Notifies the delegate that a build has started.
 */
- (void) buildSystemDidStartBuild: (id)buildSystem;

/**
 * Notifies the delegate that a build finished and indicates whether it
 * succeeded.
 */
- (void) buildSystemDidFinishBuild: (id)buildSystem success: (BOOL)success;

/**
 * Notifies the delegate that the selected executable has started.
 */
- (void) buildSystemDidStartRun: (id)buildSystem;

/**
 * Notifies the delegate that execution has finished.
 */
- (void) buildSystemDidFinishRun: (id)buildSystem;

/**
 * Notifies the delegate that test execution has started.
 */
- (void) buildSystemDidStartTests: (id)buildSystem;

/**
 * Notifies the delegate that testing finished and indicates whether the tests
 * succeeded.
 */
- (void) buildSystemDidFinishTests: (id)buildSystem success: (BOOL)success;

/**
 * Notifies the delegate that cleaning has started.
 */
- (void) buildSystemDidStartClean: (id)buildSystem;

/**
 * Notifies the delegate that cleaning has finished.
 */
- (void) buildSystemDidFinishClean: (id)buildSystem;

/**
 * Notifies the delegate that the active operation was cancelled.
 */
- (void) buildSystemDidCancel: (id)buildSystem;

/**
 * Receives a chunk of standard output from the active process.
 */
- (void) buildSystem: (id)buildSystem didReceiveOutput: (NSString *)output;

/**
 * Receives a chunk of standard error from the active process; the chunk is
 * not necessarily a complete diagnostic.
 */
- (void) buildSystem: (id)buildSystem didReceiveError: (NSString *)error;

@end

@class YCodeXcodeBackend;
@class YCodeMakeBackend;
@class YCodeCMakeBackend;
@class YCodeBuildTask;

/**
 * Coordinates asynchronous builds, cleaning, tests, execution, and debugger
 * transport for a project. Delegate callbacks report progress and output.
 */
@interface YCodeBuildSystem : NSObject <YCodeDebuggerDelegate>
{
  YCodeBuildTask *_command;
  YCodeCMakeBackend *_cmake;
  YCodeMakeBackend *_make;
  YCodeXcodeBackend *_xcode;
  YCodeProject *_project;
  YCodeBuildStatus _status;

  NSString *_workspaceRules;
  BOOL _runAfterBuild;
  BOOL _testAfterBuild;
  BOOL _testFailed;
  NSMutableArray *_testBundles;
  BOOL _debugAfterBuild;
  BOOL _debugging;
  YCodeDebugger *_debugger;
  BOOL _configureBeforeBuild;
  BOOL _runStopped;
  BOOL _gsWebRun;
  BOOL _gsWebBrowserOpened;

  id<YCodeBuildSystemDelegate> _delegate;

  // Build configuration
  NSString *_buildConfiguration;
  NSString *_targetName;
  NSString *_scheme;

  // Build output
  NSMutableString *_buildOutput;
  NSMutableString *_buildErrors;

  // Build environment
  NSMutableDictionary *_buildEnvironment;
}

/* Initialization */
/**
 * Returns the normalized architecture of the current host.
 */
+ (NSString *) hostArchitecture;

/**
 * Returns the saved project architecture override, or nil for the native
 * toolchain.
 */
- (NSString *) architecture;

/**
 * Saves the project architecture override; nil restores the native toolchain
 * selection.
 */
- (void) setArchitecture: (NSString *)architecture;

/**
 * Returns architecture choices supported by the current build environment.
 */
- (NSArray *) availableArchitectures;

/**
 * Initializes the receiver for <var>project</var>.
 */
- (id) initWithProject: (YCodeProject *)project;

/* Project association */
/**
 * Returns the project associated with this controller.
 */
- (YCodeProject *) project;

/**
 * Sets the project associated with this controller.
 */
- (void) setProject: (YCodeProject *)project;

/* Delegate */
/**
 * Returns the non-retained delegate receiving build-system events.
 */
- (id<YCodeBuildSystemDelegate>) delegate;

/**
 * Sets the delegate that receives callbacks; the delegate is not retained.
 */
- (void) setDelegate: (id<YCodeBuildSystemDelegate>)delegate;

/* Build status */
/**
 * Returns the latest build or process status.
 */
- (YCodeBuildStatus) status;

/**
 * Returns whether a build is in progress.
 */
- (BOOL) isBuilding;

/**
 * Returns whether the selected executable is in the running build-system
 * state.
 */
- (BOOL) isRunning;

/**
 * Returns whether an operation is already in progress.
 */
- (BOOL) isBusy;

/* Build configuration */
/**
 * Returns the directory containing the project's compilation database, or nil
 * when none is found.
 */
- (NSString *) compilationDatabaseDirectory;

/**
 * Returns the selected build configuration name.
 */
- (NSString *) buildConfiguration;

/**
 * Sets the selected build configuration name.
 */
- (void) setBuildConfiguration: (NSString *)configuration;

/**
 * Returns the selected build target name.
 */
- (NSString *) targetName;

/**
 * Locates the executable for the selected target, or returns nil if
 * unavailable.
 */
- (NSString *) findExecutable;

/**
 * Sets the selected build target name.
 */
- (void) setTargetName: (NSString *)name;

/**
 * Returns the XCScheme objects available for the current Xcode project.
 */
- (NSArray *) availableSchemes;

/**
 * Returns the selected scheme name.
 */
- (NSString *) scheme;

/**
 * Sets the selected scheme name.
 */
- (void) setScheme: (NSString *)scheme;

/* Build operations */
/**
 * Starts an asynchronous build; returns NO if it cannot be started or another
 * operation is active.
 */
- (BOOL) build;

/**
 * Starts an asynchronous clean; returns NO if it cannot be started or another
 * operation is active.
 */
- (BOOL) clean;

/**
 * Builds and launches the runnable target if the build succeeds. GSWeb runs
 * open their reported startup URL in the operating system default browser
 * unless preferences select a registered GNUstep browser first.
 */
- (BOOL) run;

/** Build then open a GDB/MI session for the selected executable. */
- (BOOL) debug;

/**
 * Returns the debugger session associated with this build system.
 */
- (YCodeDebugger *) debugger;

/**
 * Returns whether a debugger session is active.
 */
- (BOOL) isDebugging;

/**
 * Returns whether a build is pending before a debugger session starts.
 */
- (BOOL) isPreparingDebugSession;

/**
 * Builds and runs the selected test bundles; returns whether the operation
 * was started.
 */
- (BOOL) test;

/**
 * Starts an archive operation, using the Xcode archive action or the make
 * install target. Returns NO if the operation cannot start.
 */
- (BOOL) archive;

/**
 * Cancels the active process and any pending build, run, test, or debugger
 * follow-up.
 */
- (void) stop;

/* Build output */
/**
 * Returns the accumulated standard-output transcript.
 */
- (NSString *) buildOutput;

/**
 * Returns the accumulated standard-error transcript.
 */
- (NSString *) buildErrors;

/**
 * Clears the accumulated standard-output and standard-error transcripts.
 */
- (void) clearOutput;

/* Build environment */
/**
 * Returns the environment overrides passed to build processes.
 */
- (NSDictionary *) buildEnvironment;

/**
 * Sets the environment overrides passed to build processes.
 */
- (void) setBuildEnvironment: (NSDictionary *)environment;

/**
 * Sets the build environment override named by <var>key</var> to
 * <var>value</var>.
 */
- (void) setEnvironmentVariable: (NSString *)value forKey: (NSString *)key;

/* Build system detection */
/**
 * Returns the detected build-system identifier, or <code>unknown</code> if
 * none is recognized.
 */
- (NSString *) detectedBuildSystem;

/**
 * Returns whether the project path identifies an Xcode project package.
 */
- (BOOL) hasXcodeProject;

/**
 * Returns whether the project directory contains a supported makefile.
 */
- (BOOL) hasMakefile;

/**
 * Returns whether the project directory contains CMakeLists.txt.
 */
- (BOOL) hasCMakeLists;

/**
 * Returns whether the project directory contains GNUmakefile.
 */
- (BOOL) hasGNUmakefile;

@end

#endif // _YCODEBUILDSYSTEM_H_
