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

#import "YCodeEditorFileMonitor.h"
#import "YCodeFileWatcher.h"
#import "YCodePreferences.h"

@interface YCodeEditorController (Monitoring)
- (BOOL) fileWatchingStopped;
@end

@implementation YCodeEditorFileMonitor

- (id) initWithOwner: (YCodeEditorController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
      _fileWatchers = [NSMutableDictionary new];
      _changedDirectories = [NSMutableSet new];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (directoryChanged:)
                 name: @"YCodeDirectoryDidChange"
               object: nil];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (fileWatchingPreferencesChanged:)
                 name: YCodeFileWatchingPreferencesDidChangeNotification
               object: nil];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [self clearFileWatchers];
  RELEASE (_fileWatchers);
  RELEASE (_changedDirectories);
  [super dealloc];
}

- (void) fileWatchingPreferencesChanged: (NSNotification *)notification
{
  [self updateFileWatchers];
}

- (void) clearFileWatchers
{
  [NSObject
      cancelPreviousPerformRequestsWithTarget: self
                                     selector: @selector (checkChangedFiles)
                                       object: nil];
  [[_fileWatchers allValues] makeObjectsPerformSelector: @selector (stop)];
  [_fileWatchers removeAllObjects];
  [_changedDirectories removeAllObjects];
}

- (void) updateFileWatchers
{
  if ([_owner fileWatchingStopped] || ![YCodePreferences fileWatchingEnabled])
    {
      [self clearFileWatchers];
      return;
    }
  NSMutableDictionary *directories = [NSMutableDictionary dictionary];
  NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]) != nil)
    {
      NSString *path = [document filePath];
      if (![document textView] || ![path isAbsolutePath])
        continue;
      NSString *directory = [path stringByDeletingLastPathComponent];
      NSMutableArray *paths = [directories objectForKey: directory];
      if (!paths)
        {
          paths = [NSMutableArray array];
          [directories setObject: paths forKey: directory];
        }
      [paths addObject: path];
    }
  NSEnumerator *keys = [[_fileWatchers allKeys] objectEnumerator];
  NSString *directory;
  while ((directory = [keys nextObject]) != nil)
    {
      YCodeFileWatcher *watcher = [_fileWatchers objectForKey: directory];
      if (![[watcher paths] isEqual: [directories objectForKey: directory]])
        {
          [watcher stop];
          [_fileWatchers removeObjectForKey: directory];
        }
    }
  keys = [directories keyEnumerator];
  while ((directory = [keys nextObject]) != nil)
    {
      if ([_fileWatchers objectForKey: directory])
        continue;
      YCodeFileWatcher *watcher = [[YCodeFileWatcher alloc]
          initWithDirectory: directory
                      paths: [directories objectForKey: directory]];
      if (watcher)
        {
          [_fileWatchers setObject: watcher forKey: directory];
          [watcher release];
        }
      else
        NSLog (@"Unable to watch open files in %@", directory);
    }
  // Close the load/subscription race without introducing periodic polling.
  [[_owner openDocuments]
      makeObjectsPerformSelector: @selector (checkForExternalChanges)];
}

- (void) directoryChanged: (NSNotification *)notification
{
  NSArray *directories =
      [_fileWatchers allKeysForObject: [notification object]];
  if (![directories count])
    return;
  BOOL scheduled = [_changedDirectories count] > 0;
  [_changedDirectories addObjectsFromArray: directories];
  if (!scheduled)
    [self performSelector: @selector (checkChangedFiles)
               withObject: nil
               afterDelay: 0.1];
}

- (void) checkChangedFiles
{
  NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]) != nil)
    if ([_changedDirectories
            containsObject: [[document filePath]
                               stringByDeletingLastPathComponent]])
      [document checkForExternalChanges];
  [_changedDirectories removeAllObjects];
}

@end
