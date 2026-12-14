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

#import <Foundation/Foundation.h>

/** Notifications arrive on the main thread. Linux directory projects share one
   event source and thread across their directories. */
@interface YCodeFileWatcher : NSObject
{
  NSString *_directory;
  NSArray *_paths;
  NSLock *_lock;
  NSMutableDictionary *_watchedDirectories;
  NSMutableDictionary *_directoryDescriptors;
  NSMutableSet *_changedDirectories;
  BOOL _pending;
  BOOL _stopped;
  int _stopPipe[2];
  int _eventFD;
  void *_changeHandle;
  void *_stopHandle;
}

/** A nil paths argument watches directory membership instead of selected files. */
- (id) initWithDirectory: (NSString *)directory paths: (NSArray *)paths;

/**
 * Returns the selected file paths watched by this watcher, or nil for
 * directory-membership monitoring.
 */
- (NSArray *) paths;

/**
 * Returns the directory monitored by the watcher.
 */
- (NSString *) directory;

/** Linux: attach/detach directories to this event source. */
- (BOOL) addDirectory: (NSString *)directory;

/**
 * Detaches a directory from this watcher's shared Linux event source.
 */
- (void) removeDirectory: (NSString *)directory;

/**
 * Stops the watcher and releases its operating-system event sources.
 */
- (void) stop;
@end
