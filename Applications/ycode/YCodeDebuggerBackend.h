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

#ifndef YCODE_DEBUGGER_BACKEND_H
#define YCODE_DEBUGGER_BACKEND_H
#import <Foundation/Foundation.h>
#import "YCodeDebuggerVariables.h"
/**
 * Current debugger bundle protocol version, checked before a backend is
 * registered.
 */
#define YCodeDebuggerBackendAPIVersion 1

/**
 * Presentation state of a source breakpoint: absent, enabled, or inactive.
 */
typedef enum
{
  /** No breakpoint at this source location. */
  YCodeBreakpointNone,
  /** An enabled breakpoint. */
  YCodeBreakpointEnabled,
  /** A disabled or unresolved breakpoint. */
  YCodeBreakpointInactive
} YCodeBreakpointState;

/* Values 0..8 also identify the existing toolbar buttons. */
/**
 * Debugger commands shared by backends and controls. Values zero through
 * eight also identify the existing toolbar buttons.
 */
typedef enum
{
  /** Start execution. */
  YCodeDebuggerRun,
  /** Interrupt the running program. */
  YCodeDebuggerPause,
  /** Resume a stopped program. */
  YCodeDebuggerContinue,
  /** Restart the program. */
  YCodeDebuggerRestart,
  /** Step over the next source statement. */
  YCodeDebuggerNext,
  /** Step into the next source statement. */
  YCodeDebuggerStep,
  /** Run until the selected frame returns. */
  YCodeDebuggerFinish,
  /** Select the caller frame. */
  YCodeDebuggerFrameUp,
  /** Select the callee frame. */
  YCodeDebuggerFrameDown,
  /** Stop the debugging session. */
  YCodeDebuggerStop
} YCodeDebuggerAction;

@protocol YCodeDebuggerBackend;

/**
 * Main-thread callbacks from a debugger backend to its transport and user
 * interface.
 */
@protocol YCodeDebuggerBackendDelegate <NSObject>
/**
 * Requests transmission of a backend protocol command to the debugger
 * process.
 */
- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
            sendCommand: (NSString *)command;

/**
 * Delivers backend console text to the debugger session.
 */
- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
                 output: (NSString *)output;

/**
 * Delivers output from the debugged program to the debugger session.
 */
- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
           targetOutput: (NSString *)output;

/**
 * Reports a stopped source location using a path and one-based source line.
 */
- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
          stoppedAtFile: (NSString *)file
                   line: (NSUInteger)line;

/**
 * Notifies the session that backend state or inspection information changed.
 */
- (void) debuggerBackendDidChange: (id<YCodeDebuggerBackend>)backend;
@end

/** Optional transport callback for aborting a stopped-frame inspection. */
@interface NSObject (YCodeDebuggerBackendInterrupt)
/**
 * Requests transport-level interruption of a stopped-frame inspection.
 */
- (void) debuggerBackendInterruptInspection: (id<YCodeDebuggerBackend>)backend;
@end

/** Principal class of a debugger bundle. Instances are independent sessions.
 * Only Foundation is required; callbacks occur on the main thread. */
@protocol YCodeDebuggerBackend <NSObject>
/**
 * Returns the debugger bundle API version implemented by the class.
 */
+ (NSUInteger) debuggerAPIVersion;

/**
 * Returns the unique identifier used to select this debugger backend.
 */
+ (NSString *) debuggerIdentifier;

/**
 * Returns the debugger name shown in the user interface.
 */
+ (NSString *) debuggerDisplayName;

/**
 * Sets the delegate that receives callbacks; the delegate is not retained.
 */
- (void) setDelegate: (id<YCodeDebuggerBackendDelegate>)delegate;

/**
 * Returns the debugger program used to debug <var>executable</var>.
 */
- (NSString *) launchCommandForExecutable: (NSString *)executable;

/**
 * Returns the debugger launch arguments for <var>executable</var>.
 */
- (NSArray *) launchArgumentsForExecutable: (NSString *)executable;

/**
 * Returns whether the requested debugger action is available in the current
 * state.
 */
- (BOOL) canPerformAction: (YCodeDebuggerAction)action;

/**
 * Dispatches the requested debugger action when supported by the session.
 */
- (void) performAction: (YCodeDebuggerAction)action;

/**
 * Submits a user-entered debugger console command.
 */
- (void) consoleCommand: (NSString *)command;

/**
 * Consumes debugger output bytes, preserving incomplete records until more
 * data arrives.
 */
- (void) receiveData: (NSData *)data;

/**
 * Clears the session state and pending requests.
 */
- (void) reset;

/**
 * Returns whether the debugger is ready to accept session commands.
 */
- (BOOL) isReady;

/**
 * Returns whether the managed process or session is running.
 */
- (BOOL) isRunning;

/**
 * Sets the base directory used to resolve relative source paths.
 */
- (void) setSourceDirectory: (NSString *)directory;

/**
 * Sets the user-defaults key used to persist this session's breakpoints.
 */
- (void) setBreakpointStorageKey: (NSString *)key;

/**
 * Returns whether <var>file</var> is a supported source implementation file
 * for breakpoints.
 */
- (BOOL) canSetBreakpointAtFile: (NSString *)file;

/**
 * Returns a dictionary mapping source line numbers to breakpoint-state
 * numbers for <var>file</var>.
 */
- (NSDictionary *) breakpointLinesForFile: (NSString *)file;

/**
 * Returns the breakpoint state at the one-based source <var>line</var> in
 * <var>file</var>.
 */
- (YCodeBreakpointState) breakpointStateAtFile: (NSString *)file
                                         line: (NSUInteger)line;

/**
 * Adds or removes a breakpoint at the specified one-based source line.
 */
- (void) toggleBreakpointAtFile: (NSString *)file line: (NSUInteger)line;

/**
 * Enables or disables the breakpoint at the specified one-based source line.
 */
- (void) toggleBreakpointEnabledAtFile: (NSString *)file line: (NSUInteger)line;

/**
 * Returns the selected stopped frame's source path, or nil when no source
 * location is available.
 */
- (NSString *) executionFile;

/**
 * Returns the selected stopped frame's one-based source line, or zero when
 * unavailable.
 */
- (NSUInteger) executionLine;

/** Return nil if this backend does not expose variables. */
- (id<YCodeDebuggerVariableSource>) variables;
@end
/** Optional startup callback for protocols where the client speaks first. */
@interface NSObject (YCodeDebuggerStartup)
/** Called once the debugger transport can send and receive data. */
- (void) debuggerDidLaunch;
@end

/** Optional inspection features. Existing version-1 backends remain compatible. */
@interface NSObject (YCodeDebuggerInspection)
/**
 * Returns a human-readable summary of the debugger session.
 */
- (NSString *) sessionDescription;

/**
 * Returns frame dictionaries for the stopped thread.
 */
- (NSArray *) stackFrames;

/**
 * Returns thread dictionaries for the debugger's current process.
 */
- (NSArray *) threads;

/**
 * Returns dictionaries describing the session's breakpoints and their
 * conditions.
 */
- (NSArray *) breakpointDetails;

/**
 * Returns the expressions watched in the current debugger session.
 */
- (NSArray *) watchExpressions;

/**
 * Replaces the session's watch expressions and refreshes inspection as
 * appropriate.
 */
- (void) setWatchExpressions: (NSArray *)expressions;

/**
 * Selects the stack frame at debugger frame level <var>level</var> and
 * refreshes inspection.
 */
- (void) selectFrame: (NSUInteger)level;

/**
 * Selects the debugger thread identified by <var>identifier</var>.
 */
- (void) selectThread: (NSString *)identifier;

/**
 * Sets the condition for the breakpoint identified by <var>location</var>.
 */
- (void) setCondition: (NSString *)condition forBreakpoint: (NSString *)location;
@end
#endif
