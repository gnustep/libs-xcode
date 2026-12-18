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

#ifndef _YCODEDEBUGGERVARIABLES_H_
#define _YCODEDEBUGGERVARIABLES_H_
#import "YCodeDebuggerBackend.h"
@class YCodeGDBDebugger;

/** Read-only, stopped-frame variables, with lazily loaded children. */
@interface YCodeGDBVariables : NSObject <YCodeDebuggerVariableSource>
{
  YCodeGDBDebugger *_debugger;
  NSMutableArray *_groups;
  NSMutableDictionary *_requests;
  NSMutableArray *_objects;
  NSMutableArray *_queuedRequests;
  NSString *_activeRequest;
  BOOL _suspended;
  BOOL _processingRecord;
  NSUInteger _token;
  NSUInteger _generation;
  BOOL _enabled;
  BOOL _stopped;
  NSString *_file;
  NSArray *_frameKey;
  NSArray *_watchExpressions;
}

/**
 * Initializes variable inspection for <var>debugger</var>, which is not
 * retained.
 */
- (id) initWithDebugger: (YCodeGDBDebugger *)debugger;

/**
 * Returns the root variable groups for the current stopped frame.
 */
- (NSArray *) groups;

/**
 * Enables or disables variable inspection and its associated requests.
 */
- (void) setEnabled: (BOOL)enabled;

/**
 * Clears the session state and pending requests.
 */
- (void) reset;

/** Cancel queued reads before a user command; ignore late results. */
- (void) cancelPendingReads;

/** Resume inspection after a stopped-frame command completes. */
- (void) resumeReads;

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
 * Processes a parsed MI record and returns whether the variable inspector
 * handled it.
 */
- (BOOL) handleRecord: (NSDictionary *)record;

/**
 * Requests children for <var>node</var>; results populate its mutable
 * children collection asynchronously.
 */
- (void) loadChildren: (NSMutableDictionary *)node;
@end
#endif
