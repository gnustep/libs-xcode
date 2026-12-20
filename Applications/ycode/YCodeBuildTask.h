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

#ifndef _YCodeBuildTask_h_
#define _YCodeBuildTask_h_

#import "YCodeBuildSystem.h"

@interface YCodeBuildTask : NSObject
{
  YCodeBuildSystem *_owner; /* Non-retained back reference. */
  NSTask *_currentTask;
  NSPipe *_outputPipe;
  NSPipe *_errorPipe;
  NSPipe *_inputPipe;
  BOOL _taskTerminated;
  BOOL _outputClosed;
  BOOL _errorClosed;
  int _terminationStatus;
}

- (id) initWithOwner: (YCodeBuildSystem *)owner;
- (NSTask *) task;
- (NSPipe *) input;
- (BOOL) launch: (NSString *)command
      arguments: (NSArray *)arguments
    environment: (NSDictionary *)environment
      directory: (NSString *)directory
    interactive: (BOOL)interactive;
- (void) reset;
- (void) taskDidTerminate: (NSNotification *)notification;
- (void) finishTaskIfReady;
- (void) receiveData: (NSNotification *)notification error: (BOOL)isError;
- (void) outputDataAvailable: (NSNotification *)notification;
- (void) errorDataAvailable: (NSNotification *)notification;
@end
#endif
