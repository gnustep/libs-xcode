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

#ifndef YCODE_GDB_DEBUGGER_H
#define YCODE_GDB_DEBUGGER_H
#import "YCodeDebuggerBackend.h"
@class YCodeGDBVariables;

/** GDB/MI session, following ProjectCenter's debugger command and event model. */
@interface YCodeGDBDebugger : NSObject <YCodeDebuggerBackend>
{
  id<YCodeDebuggerBackendDelegate> _delegate;
  NSMutableData *_pending;
  NSMutableDictionary *_breakpoints;
  NSMutableSet *_disabledBreakpoints;
  NSMutableDictionary *_resolvedLocations;
  NSString *_sourceDirectory;
  NSString *_executionFile;
  NSUInteger _executionLine;
  BOOL _inferiorExited;
  BOOL _inferiorStopped;
  BOOL _ready;
  BOOL _running;
  BOOL _restartPending;
  BOOL _pausePending;
  BOOL _inspectionInterruptPending;
  NSString *_storageKey;
  YCodeGDBVariables *_variables;
  NSMutableDictionary *_inspectionRequests;
  NSMutableDictionary *_conditions;
  NSMutableSet *_pendingBreakpoints;
  NSArray *_stackFrames;
  NSArray *_threads;
  NSUInteger _inspectionToken;
  NSUInteger _inspectionGeneration;
}

/**
 * Sets the delegate that receives callbacks; the delegate is not retained.
 */
- (void) setDelegate: (id<YCodeDebuggerBackendDelegate>)delegate;

/**
 * Returns the debugger's variable source, or nil when inspection is
 * unavailable.
 */
- (id<YCodeDebuggerVariableSource>) variables;

/**
 * Notifies the delegate that debugger state or inspection data changed.
 */
- (void) notifyChange;

/**
 * Clears the session state and pending requests.
 */
- (void) reset;

/**
 * Sets the user-defaults key used to persist this session's breakpoints.
 */
- (void) setBreakpointStorageKey: (NSString *)key;

/**
 * Sets the base directory used to resolve relative source paths.
 */
- (void) setSourceDirectory: (NSString *)directory;

/** Source location of the selected stopped frame; cleared on resume or exit. */
- (NSString *) executionFile;

/**
 * Returns the selected stopped frame's one-based source line, or zero when
 * unavailable.
 */
- (NSUInteger) executionLine;

/** Map of source line numbers to YCodeBreakpointState values for this file. */
- (NSDictionary *) breakpointLinesForFile: (NSString *)file;

/**
 * Returns the breakpoint state at the one-based source <var>line</var> in
 * <var>file</var>.
 */
- (YCodeBreakpointState) breakpointStateAtFile: (NSString *)file
                                         line: (NSUInteger)line;

/**
 * Enables or disables the breakpoint at the specified one-based source line.
 */
- (void) toggleBreakpointEnabledAtFile: (NSString *)file line: (NSUInteger)line;

/**
 * Restarts execution through the debugger backend.
 */
- (void) restart;

/**
 * Returns whether the debugger is ready to accept session commands.
 */
- (BOOL) isReady;

/**
 * Returns whether the managed process or session is running.
 */
- (BOOL) isRunning;

/**
 * Consumes debugger output bytes, preserving incomplete records until more
 * data arrives.
 */
- (void) receiveData: (NSData *)data;

/**
 * Sends a debugger protocol command through the delegate.
 */
- (void) command: (NSString *)command;

/**
 * Requests interruption of an outstanding variable read before a user
 * command.
 */
- (void) interruptVariableRead;

/**
 * Submits a user-entered debugger console command.
 */
- (void) consoleCommand: (NSString *)command;

/**
 * Adds or removes a breakpoint at the specified one-based source line.
 */
- (void) toggleBreakpointAtFile: (NSString *)file line: (NSUInteger)line;

/** Whether the path names a source implementation file, excluding headers. */
+ (BOOL) canSetBreakpointAtFile: (NSString *)file;

/**
 * Returns a quoted and escaped GDB/MI string argument.
 */
+ (NSString *) quote: (NSString *)string;

/**
 * Parses a GDB/MI record into a dictionary, or returns nil for an
 * unrecognized record.
 */
+ (NSDictionary *) parseRecord: (NSString *)record;
@end

#endif
