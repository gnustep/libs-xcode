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

#import "YCodeBuildTask.h"
#import "YCodeBuildSystemPrivate.h"
#include <signal.h>

@implementation YCodeBuildTask

- (id) initWithOwner: (YCodeBuildSystem *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (void) dealloc
{
  [self reset];
  [super dealloc];
}

- (NSTask *) task
{
  return _currentTask;
}

- (NSPipe *) input
{
  return _inputPipe;
}

- (BOOL) launch: (NSString *)command
      arguments: (NSArray *)arguments
    environment: (NSDictionary *)environment
      directory: (NSString *)directory
    interactive: (BOOL)interactive
{
  _taskTerminated = _outputClosed = _errorClosed = NO;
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

  if (directory)
    {
      [_currentTask setCurrentDirectoryPath: directory];
    }

  if (interactive)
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
      return YES;
    }
  @catch (NSException *exception)
    {
      [_owner
          reportError: [NSString stringWithFormat: @"Failed to launch %@: %@\n",
                                                 command, [exception reason]]];
      _taskTerminated = _outputClosed = _errorClosed = YES;
      _terminationStatus = 1;
      [self finishTaskIfReady];
      return NO;
    }
}

- (void) reset
{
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
  _taskTerminated = YES;
  [self finishTaskIfReady];
}

- (void) finishTaskIfReady
{
  if (_taskTerminated && _outputClosed && _errorClosed)
    [_owner commandFinished: _terminationStatus
                interrupted: _terminationStatus == SIGINT &&
                            [_currentTask terminationReason] ==
                                NSTaskTerminationReasonUncaughtSignal];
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
  [_owner receivedData: data error: isError];
  [handle readInBackgroundAndNotify];
}

- (void) outputDataAvailable: (NSNotification *)notification
{
  [self receiveData: notification error: NO];
}

- (void) errorDataAvailable: (NSNotification *)notification
{
  [self receiveData: notification error: YES];
}

@end
