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

#import <Ycode/YCodeDebuggerBackend.h>

/** Inert adapter skeleton. Deliberately cannot launch or control a process. */
@interface YCSDKDebugger : NSObject <YCodeDebuggerBackend>
{
  id<YCodeDebuggerBackendDelegate> _delegate;
}

@end
@implementation YCSDKDebugger
+ (NSUInteger) debuggerAPIVersion
{
  return YCodeDebuggerBackendAPIVersion;
}

+ (NSString *) debuggerIdentifier
{
  return @"org.gnustep.ycode.sdk.debugger";
}

+ (NSString *) debuggerDisplayName
{
  return @"SDK Skeleton (no debugger)";
}

- (void) setDelegate: (id<YCodeDebuggerBackendDelegate>)delegate
{
  _delegate = delegate;
}

- (NSString *) launchCommandForExecutable: (NSString *)executable
{
  return nil;
}

- (NSArray *) launchArgumentsForExecutable: (NSString *)executable
{
  return [NSArray array];
}

- (BOOL) canPerformAction: (YCodeDebuggerAction)action
{
  return NO;
}

- (void) performAction: (YCodeDebuggerAction)action
{
}

- (void) consoleCommand: (NSString *)command
{
}

- (void) receiveData: (NSData *)data
{
}

- (void) reset
{
}

- (BOOL) isReady
{
  return NO;
}

- (BOOL) isRunning
{
  return NO;
}

- (void) setSourceDirectory: (NSString *)directory
{
}

- (void) setBreakpointStorageKey: (NSString *)key
{
}

- (BOOL) canSetBreakpointAtFile: (NSString *)file
{
  return NO;
}

- (NSDictionary *) breakpointLinesForFile: (NSString *)file
{
  return [NSDictionary dictionary];
}

- (YCodeBreakpointState) breakpointStateAtFile: (NSString *)file
                                         line: (NSUInteger)line
{
  return YCodeBreakpointNone;
}

- (void) toggleBreakpointAtFile: (NSString *)file line: (NSUInteger)line
{
}

- (void) toggleBreakpointEnabledAtFile: (NSString *)file line: (NSUInteger)line
{
}

- (NSString *) executionFile
{
  return nil;
}

- (NSUInteger) executionLine
{
  return 0;
}

- (id<YCodeDebuggerVariableSource>) variables
{
  return nil;
}

@end
