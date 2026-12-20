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

#ifndef _YCodeGitTask_h_
#define _YCodeGitTask_h_

#import "YCodeGitController.h"

@interface YCodeGitTask : NSObject
{
  YCodeGitController *_owner; /* Non-retained back reference. */
  NSTimer *_timer;
  NSTimeInterval _started;
  NSTimeInterval _cancelTime;
  NSTimeInterval _exitTime;
  int _processID;
  BOOL _timedOut;
  NSTask *_task;
  NSPipe *_pipe;
  NSMutableData *_output;
  BOOL _eof;
  BOOL _terminated;
  BOOL _cancelled;
  BOOL _truncated;
  int _exitStatus;
}

- (id) initWithOwner: (YCodeGitController *)owner;
- (void) stopProcess: (BOOL)force;
- (void) checkDeadline: (NSTimer *)timer;
- (void) runArguments: (NSArray *)arguments
         inDirectory: (NSString *)directory
              github: (BOOL)github;
- (void) readOutput: (NSNotification *)notification;
- (void) taskExited: (NSNotification *)notification;
- (void) finishIfReady;
- (void) stop;
- (IBAction) cancel: (id)sender;
- (BOOL) isBusy;
- (NSData *) output;
- (BOOL) truncated;
- (BOOL) cancelled;
- (int) exitStatus;
- (BOOL) timedOut;
@end
#endif
