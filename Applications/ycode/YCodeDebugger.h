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

#ifndef _YCODEDEBUGGER_H_
#define _YCODEDEBUGGER_H_
#import "YCodeDebuggerBackend.h"

@class YCodeDebugger;

/**
 * Posted when debugger state, breakpoints, or inspection data change; the
 * notification object identifies the session.
 */
extern NSString *const YCodeDebuggerDidChangeNotification;

/**
 * Transport and presentation callbacks for a backend-neutral debugger
 * session.
 */
@protocol YCodeDebuggerDelegate <NSObject>
/**
 * Requests that the delegate write a debugger command to the process
 * transport.
 */
- (void) debugger: (YCodeDebugger *)debugger sendCommand: (NSString *)command;

/**
 * Delivers debugger console text to the presentation layer.
 */
- (void) debugger: (YCodeDebugger *)debugger output: (NSString *)output;

/**
 * Reports the selected stopped frame's source path and one-based source line.
 */
- (void) debugger: (YCodeDebugger *)debugger
    stoppedAtFile: (NSString *)file
             line: (NSUInteger)line;
@end
/**
 * Optional debugger callbacks for inspection interruption and inferior
 * output.
 */
@interface NSObject (YCodeDebuggerDelegateOptional)
/**
 * Requests interruption of a pending variable inspection before a user
 * command.
 */
- (void) debuggerInterruptInspection: (YCodeDebugger *)debugger;

/**
 * Delivers output from the debugged program separately from debugger console
 * output.
 */
- (void) debugger: (YCodeDebugger *)debugger targetOutput: (NSString *)output;
@end

/** Backend-neutral debugger session. Transport and UI stay in the application. */
@interface YCodeDebugger : NSObject <YCodeDebuggerBackendDelegate>
{
  id<YCodeDebuggerDelegate> _delegate;
  id<YCodeDebuggerBackend> _backend;
}

/**
 * Initializes a debugger session using the registered backend identifier; nil
 * selects the configured default.
 */
- (id) initWithBackendIdentifier: (NSString *)identifier;

/**
 * Initializes a debugger session that retains and delegates to
 * <var>backend</var>.
 */
- (id) initWithBackend: (id<YCodeDebuggerBackend>)backend;

/**
 * Returns the stable identifier of the active debugger backend.
 */
- (NSString *) backendIdentifier;

/**
 * Returns the human-readable display name.
 */
- (NSString *) displayName;

/**
 * Sets the delegate that receives callbacks; the delegate is not retained.
 */
- (void) setDelegate: (id<YCodeDebuggerDelegate>)delegate;

/**
 * Returns the debugger's variable source, or nil when inspection is
 * unavailable.
 */
- (id<YCodeDebuggerVariableSource>) variables;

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
 * Restarts execution through the debugger backend.
 */
- (void) restart;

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
 * Enables or disables the breakpoint at the specified one-based source line.
 */
- (void) toggleBreakpointEnabledAtFile: (NSString *)file line: (NSUInteger)line;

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
 * Submits a user-entered debugger console command.
 */
- (void) consoleCommand: (NSString *)command;

/**
 * Adds or removes a breakpoint at the specified one-based source line.
 */
- (void) toggleBreakpointAtFile: (NSString *)file line: (NSUInteger)line;

/**
 * Returns whether <var>file</var> is a supported source implementation file
 * for breakpoints.
 */
- (BOOL) canSetBreakpointAtFile: (NSString *)file;

/**
 * Returns whether the backend offers the optional inspection interface.
 */
- (BOOL) supportsInspection;

/**
 * Returns a human-readable summary of the debugger session.
 */
- (NSString *) sessionDescription;
@end
#endif
