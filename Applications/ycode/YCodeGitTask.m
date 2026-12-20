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

#import "YCodeGitTask.h"
#ifndef _WIN32
#include <signal.h>
#include <unistd.h>
#endif

@interface YCodeGitController (Command)
- (void) commandStarted;
- (void) receivedData: (NSData *)data;
- (void) commandFinished;
@end

@implementation YCodeGitTask

- (id) initWithOwner: (YCodeGitController *)owner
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
  [self stop];
  RELEASE (_output);
  [super dealloc];
}

- (void) stopProcess: (BOOL)force
{
  if (!_processID)
    return;
#ifndef _WIN32
  /* The bundled runner becomes a group leader before it execs Git. A direct
     signal covers cancellation in the short interval before setpgid. */
  kill (-_processID, force ? SIGKILL : SIGTERM);
  if (!_terminated)
    kill (_processID, force ? SIGKILL : SIGTERM);
#else
  /* Terminating the runner closes its job handle and kills all descendants. */
  if ([_task isRunning])
    [_task terminate];
#endif
}

- (void) checkDeadline: (NSTimer *)timer
{
  if (!_task)
    return;
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
  double timeout = [[NSUserDefaults standardUserDefaults]
      doubleForKey: @"YCodeGitCommandTimeout"];
  if (timeout < 1)
    timeout = 300;
  if (!_cancelled
      && (now - _started > timeout
          || (_terminated && !_eof && now - _exitTime > 2)))
    {
      _timedOut = YES;
      [self cancel: nil];
    }
  if (_cancelled && now - _cancelTime >= 1)
    [self stopProcess: YES];
  if (_cancelled && now - _cancelTime >= 2)
    {
      /* A detached descendant must not keep the UI busy through an inherited pipe. */
      [[NSNotificationCenter defaultCenter]
          removeObserver: self
                    name: NSFileHandleReadCompletionNotification
                  object: [_pipe fileHandleForReading]];
      [[_pipe fileHandleForReading] closeFile];
      _eof = YES;
      if (![_task isRunning])
        {
          _terminated = YES;
          _exitStatus = 1;
        }
      [self finishIfReady];
    }
}

- (void) runArguments: (NSArray *)arguments
         inDirectory: (NSString *)directory
              github: (BOOL)github
{
  ASSIGN (_output, [NSMutableData data]);
  _eof = _terminated = _cancelled = _truncated = NO;
  _exitStatus = 0;
  _timedOut = NO;
  _processID = 0;
  _cancelTime = _exitTime = 0;
  _started = [NSDate timeIntervalSinceReferenceDate];
  _task = [NSTask new];
  _pipe = [NSPipe new];
  NSMutableArray *args
      = github ? [NSMutableArray arrayWithObject: @"--github"]
               : [NSMutableArray
                     arrayWithObjects: @"--no-pager", @"--literal-pathspecs",
                                      @"-c", @"color.ui=false", nil];
  [args addObjectsFromArray: arguments];
  NSString *helper =
      [[NSBundle mainBundle] pathForResource: @"ycode-git-process" ofType: nil];
#ifdef _WIN32
  if (!helper)
    helper = [[NSBundle mainBundle] pathForResource: @"ycode-git-process"
                                             ofType: @"exe"];
#endif
  [_task setLaunchPath: helper ? helper : @"/missing/ycode-git-process"];
  [_task setArguments: args];
  [_task setCurrentDirectoryPath: directory];
  NSMutableDictionary *environment = [NSMutableDictionary
      dictionaryWithDictionary: [[NSProcessInfo processInfo] environment]];
  [environment
      removeObjectsForKeys:
          [NSArray arrayWithObjects: @"GIT_DIR", @"GIT_WORK_TREE",
                                    @"GIT_INDEX_FILE", @"GIT_COMMON_DIR",
                                    @"GIT_OBJECT_DIRECTORY",
                                    @"GIT_ALTERNATE_OBJECT_DIRECTORIES",
                                    @"GIT_PREFIX", nil]];
  [environment setObject: @"0" forKey: @"GIT_TERMINAL_PROMPT"];
  [environment setObject: @"0" forKey: @"GIT_OPTIONAL_LOCKS"];
  if (github)
    {
      [environment setObject: @"github.com" forKey: @"GH_HOST"];
      [environment setObject: @"1" forKey: @"GH_PROMPT_DISABLED"];
      [environment setObject: @"cat" forKey: @"GH_PAGER"];
      [environment removeObjectForKey: @"GH_REPO"];
    }
  [_task setEnvironment: environment];
  [_task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  [_task setStandardOutput: _pipe];
  [_task setStandardError: _pipe];
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  [center addObserver: self
             selector: @selector (taskExited:)
                 name: NSTaskDidTerminateNotification
               object: _task];
  [center addObserver: self
             selector: @selector (readOutput:)
                 name: NSFileHandleReadCompletionNotification
               object: [_pipe fileHandleForReading]];
  [_owner commandStarted];
  @try
    {
      [_task launch];
      _processID = [_task processIdentifier];
      _timer =
          [[NSTimer scheduledTimerWithTimeInterval: 0.2
                                            target: self
                                          selector: @selector (checkDeadline:)
                                          userInfo: nil
                                           repeats: YES] retain];
      [[_pipe fileHandleForReading] readInBackgroundAndNotify];
    }
  @catch (NSException *exception)
    {
      NSString *error = [NSString
          stringWithFormat: @"Could not launch Git: %@", [exception reason]];
      [_output appendData: [error dataUsingEncoding: NSUTF8StringEncoding]];
      _eof = _terminated = YES;
      _exitStatus = 1;
      [self finishIfReady];
    }
}

- (void) readOutput: (NSNotification *)notification
{
  if ([notification object] != [_pipe fileHandleForReading])
    return;
  NSData *data =
      [[notification userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if ([data length])
    {
      NSUInteger limit = 8 * 1024 * 1024;
      NSUInteger room = limit - [_output length];
      [_output appendData: [data subdataWithRange: NSMakeRange (
                                                     0, MIN (room,
                                                             [data length]))]];
      if ([data length] > room)
        _truncated = YES;
      [_owner
          receivedData: [data subdataWithRange: NSMakeRange (
                                                  0,
                                                  MIN (room, [data length]))]];
      [[_pipe fileHandleForReading] readInBackgroundAndNotify];
    }
  else
    {
      _eof = YES;
      [self finishIfReady];
    }
}

- (void) taskExited: (NSNotification *)notification
{
  if ([notification object] != _task)
    return;
  _exitStatus = [_task terminationStatus];
  _terminated = YES;
  _exitTime = [NSDate timeIntervalSinceReferenceDate];
  [self finishIfReady];
}

- (void) finishIfReady
{
  if (!_eof || !_terminated)
    return;
  if (_cancelled)
    [self stopProcess: YES];
  [_timer invalidate];
  DESTROY (_timer);
  _processID = 0;
  [[NSNotificationCenter defaultCenter]
      removeObserver: self
                name: NSTaskDidTerminateNotification
              object: _task];
  [[NSNotificationCenter defaultCenter]
      removeObserver: self
                name: NSFileHandleReadCompletionNotification
              object: [_pipe fileHandleForReading]];
  [_task release];
  _task = nil;
  [_pipe release];
  _pipe = nil;
  [_owner commandFinished];
}

- (void) stop
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [self stopProcess: YES];
  _processID = 0;
  [_timer invalidate];
  DESTROY (_timer);
  [[_pipe fileHandleForReading] closeFile];
  [_task release];
  _task = nil;
  [_pipe release];
  _pipe = nil;
}

- (IBAction) cancel: (id)sender
{
  if (_task && !_cancelled)
    {
      _cancelled = YES;
      _cancelTime = [NSDate timeIntervalSinceReferenceDate];
      [self stopProcess: NO];
    }
}

- (BOOL) isBusy
{
  return _task != nil;
}

- (NSData *) output
{
  return _output;
}

- (BOOL) truncated
{
  return _truncated;
}

- (BOOL) cancelled
{
  return _cancelled;
}

- (int) exitStatus
{
  return _exitStatus;
}

- (BOOL) timedOut
{
  return _timedOut;
}

@end
