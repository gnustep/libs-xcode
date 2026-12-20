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

#import "YCodeEditorSession.h"
#import "YCodeProject.h"

@implementation YCodeEditorSession

- (id) initWithOwner: (YCodeEditorController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (NSString *) cursorPositionKeyForDocument: (YCodeEditorDocument *)document
{
  NSString *path = [document filePath];
  if (![path length] || ![document textView])
    return nil;
  if (![path isAbsolutePath])
    path = [[[NSFileManager defaultManager] currentDirectoryPath]
        stringByAppendingPathComponent: path];
  path = [[path stringByStandardizingPath] stringByResolvingSymlinksInPath];
  return [@"YCodeCursorPosition:" stringByAppendingString: path];
}

- (void) saveCursorPositionForDocument: (YCodeEditorDocument *)document
{
  NSString *key = [self cursorPositionKeyForDocument: document];
  if (!key)
    return;
  NSUInteger location = [document selectedRange].location;
  if (location == NSNotFound)
    return;
  [[NSUserDefaults standardUserDefaults]
      setObject: [NSNumber numberWithUnsignedInteger: location]
         forKey: key];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void) saveCursorPositions: (NSNotification *)notification
{
  NSEnumerator *documents = [[_owner openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]) != nil)
    [self saveCursorPositionForDocument: document];
}

- (NSString *) lastSourceFileDefaultsKey
{
  NSString *path = [[_owner project] projectPath];
  if (![path length])
    return nil;
  if (![path isAbsolutePath])
    {
      path = [[[NSFileManager defaultManager] currentDirectoryPath]
          stringByAppendingPathComponent: path];
    }
  path = [[path stringByStandardizingPath] stringByResolvingSymlinksInPath];
  return [@"YCodeLastSourceFile:" stringByAppendingString: path];
}

- (void) rememberCurrentSourceFile
{
  NSString *key = [self lastSourceFileDefaultsKey];
  if (!key)
    return;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSString *path = [[_owner currentDocument] filePath];
  BOOL isDirectory = NO;
  if (![_owner currentDocument])
    {
      [defaults removeObjectForKey: key];
    }
  else if ([[NSFileManager defaultManager] fileExistsAtPath: path
                                                isDirectory: &isDirectory]
           && (!isDirectory ||
               [[[[_owner currentDocument] class] editorKind]
                   isEqual: @"model"]))
    {
      if (![path isAbsolutePath])
        {
          path = [[[NSFileManager defaultManager] currentDirectoryPath]
              stringByAppendingPathComponent: path];
        }
      [defaults setObject: [path stringByStandardizingPath] forKey: key];
    }
  [defaults synchronize];
}

- (void) restoreLastSourceFile
{
  if (![_owner tabView] || [_owner currentDocument])
    return;
  NSString *key = [self lastSourceFileDefaultsKey];
  if (!key)
    return;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id path = [defaults objectForKey: key];
  if (!path)
    return;
  BOOL isDirectory = NO;
  if (![path isKindOfClass: [NSString class]]
      || ![[NSFileManager defaultManager] fileExistsAtPath: path
                                               isDirectory: &isDirectory]
      || (isDirectory
          && ![[NSArray arrayWithObjects: @"gorm", @"nib", nil]
              containsObject: [[path pathExtension] lowercaseString]])
      || ![_owner openFile: path])
    {
      // Deleted or unreadable files must not interfere with opening the project.
      [defaults removeObjectForKey: key];
      [defaults synchronize];
    }
  else
    {
      NSTextView *textView = [[_owner currentDocument] textView];
      if (textView)
        [[textView window] makeFirstResponder: textView];
    }
}

@end
