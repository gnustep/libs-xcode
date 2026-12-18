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

#import "YCodeDebugger.h"
#import "YCodeDebuggerRegistry.h"
NSString *const YCodeDebuggerDidChangeNotification
    = @"YCodeDebuggerDidChangeNotification";
@implementation YCodeDebugger
- (id) init
{
  return [self initWithBackendIdentifier: nil];
}

- (id) initWithBackendIdentifier: (NSString *)identifier
{
  id backend = [[YCodeDebuggerRegistry sharedRegistry]
      newBackendWithIdentifier: identifier];
  self = [self initWithBackend: backend];
  [backend release];
  return self;
}

- (id) initWithBackend: (id<YCodeDebuggerBackend>)backend
{
  if ((self = [super init]))
    {
      if (!backend)
        {
          [self release];
          return nil;
        }
      _backend = [backend retain];
      [_backend setDelegate: self];
    }
  return self;
}

- (void) dealloc
{
  [_backend setDelegate: nil];
  [_backend release];
  [super dealloc];
}

- (NSString *) backendIdentifier
{
  return [[_backend class] debuggerIdentifier];
}

- (NSString *) displayName
{
  return [[_backend class] debuggerDisplayName];
}

- (void) setDelegate: (id<YCodeDebuggerDelegate>)delegate
{
  _delegate = delegate;
}

- (id<YCodeDebuggerVariableSource>) variables
{
  return [_backend variables];
}

- (NSString *) launchCommandForExecutable: (NSString *)executable
{
  return [_backend launchCommandForExecutable: executable];
}

- (NSArray *) launchArgumentsForExecutable: (NSString *)executable
{
  return [_backend launchArgumentsForExecutable: executable];
}

- (void) debuggerDidLaunch
{
  if ([(id)_backend respondsToSelector: @selector (debuggerDidLaunch)])
    [(id)_backend debuggerDidLaunch];
}

- (BOOL) canPerformAction: (YCodeDebuggerAction)action
{
  return [_backend canPerformAction: action];
}

- (void) performAction: (YCodeDebuggerAction)action
{
  [_backend performAction: action];
}

- (void) restart
{
  [self performAction: YCodeDebuggerRestart];
}

- (void) reset
{
  [_backend reset];
}

- (void) setBreakpointStorageKey: (NSString *)key
{
  [_backend setBreakpointStorageKey: key];
}

- (void) setSourceDirectory: (NSString *)directory
{
  [_backend setSourceDirectory: directory];
}

- (NSString *) executionFile
{
  return [_backend executionFile];
}

- (NSUInteger) executionLine
{
  return [_backend executionLine];
}

- (NSDictionary *) breakpointLinesForFile: (NSString *)file
{
  return [_backend breakpointLinesForFile: file];
}

- (YCodeBreakpointState) breakpointStateAtFile: (NSString *)file
                                         line: (NSUInteger)line
{
  return [_backend breakpointStateAtFile: file line: line];
}

- (void) toggleBreakpointEnabledAtFile: (NSString *)file line: (NSUInteger)line
{
  [_backend toggleBreakpointEnabledAtFile: file line: line];
}

- (BOOL) isReady
{
  return [_backend isReady];
}

- (BOOL) isRunning
{
  return [_backend isRunning];
}

- (void) receiveData: (NSData *)data
{
  [_backend receiveData: data];
}

- (void) consoleCommand: (NSString *)command
{
  [_backend consoleCommand: command];
}

- (void) toggleBreakpointAtFile: (NSString *)file line: (NSUInteger)line
{
  [_backend toggleBreakpointAtFile: file line: line];
}

- (BOOL) canSetBreakpointAtFile: (NSString *)file
{
  return [_backend canSetBreakpointAtFile: file];
}

- (BOOL) supportsInspection
{
  return [(id)_backend respondsToSelector: @selector (stackFrames)] &&
         [(id)_backend respondsToSelector: @selector (threads)] &&
         [(id)_backend respondsToSelector: @selector (breakpointDetails)] &&
         [(id)_backend respondsToSelector: @selector (watchExpressions)] &&
         [(id)_backend respondsToSelector: @selector (setWatchExpressions:)] &&
         [(id)_backend respondsToSelector: @selector (selectFrame:)] &&
         [(id)_backend respondsToSelector: @selector (selectThread:)] &&
         [(id)_backend respondsToSelector: @selector (setCondition:
                                                    forBreakpoint:)];
}

- (NSString *) sessionDescription
{
  if ([(id)_backend respondsToSelector: @selector (sessionDescription)])
    return [(id)_backend sessionDescription];
  if (![self isReady])
    return @"Starting debugger";
  if ([self isRunning])
    return @"Running under debugger";
  return [self executionLine] ? @"Stopped" : @"Debugger ready — choose Go";
}

- (NSArray *) stackFrames
{
  return [self supportsInspection] ? [(id)_backend stackFrames]
                                   : [NSArray array];
}

- (NSArray *) threads
{
  return [self supportsInspection] ? [(id)_backend threads] : [NSArray array];
}

- (NSArray *) breakpointDetails
{
  return [self supportsInspection] ? [(id)_backend breakpointDetails]
                                   : [NSArray array];
}

- (NSArray *) watchExpressions
{
  return [self supportsInspection] ? [(id)_backend watchExpressions]
                                   : [NSArray array];
}

- (void) setWatchExpressions: (NSArray *)expressions
{
  if ([self supportsInspection])
    [(id)_backend setWatchExpressions: expressions];
}

- (void) selectFrame: (NSUInteger)level
{
  if ([self supportsInspection])
    [(id)_backend selectFrame: level];
}

- (void) selectThread: (NSString *)identifier
{
  if ([self supportsInspection])
    [(id)_backend selectThread: identifier];
}

- (void) setCondition: (NSString *)condition forBreakpoint: (NSString *)location
{
  if ([self supportsInspection])
    [(id)_backend setCondition: condition forBreakpoint: location];
}

- (void) debuggerBackendInterruptInspection: (id<YCodeDebuggerBackend>)backend
{
  if ([_delegate respondsToSelector: @selector (debuggerInterruptInspection:)])
    [(id)_delegate debuggerInterruptInspection: self];
}

- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
            sendCommand: (NSString *)command
{
  [_delegate debugger: self sendCommand: command];
}

- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
                 output: (NSString *)output
{
  [_delegate debugger: self output: output];
}

- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
           targetOutput: (NSString *)output
{
  if ([_delegate respondsToSelector: @selector (debugger:targetOutput:)])
    [(id)_delegate debugger: self targetOutput: output];
  else
    [_delegate debugger: self output: output];
}

- (void) debuggerBackend: (id<YCodeDebuggerBackend>)backend
          stoppedAtFile: (NSString *)file
                   line: (NSUInteger)line
{
  [_delegate debugger: self stoppedAtFile: file line: line];
}

- (void) debuggerBackendDidChange: (id<YCodeDebuggerBackend>)backend
{
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeDebuggerDidChangeNotification
                    object: self];
}

@end
