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

#ifndef _YCodeGitControllerPrivate_h_
#define _YCodeGitControllerPrivate_h_

#import "YCodeGitController.h"
@class YCodeEditorController;
NSTextField *YCGitLabel (NSView *parent, NSRect frame, NSString *text);
BOOL YCGitUnmerged (NSString *status);
@interface YCodeGitController (Operations)
- (void) runArguments: (NSArray *)arguments operation: (NSString *)operation;
- (BOOL) canRevertPaths: (NSArray *)paths;
- (BOOL) closed;
- (YCodeEditorController *) editorController;
- (NSString *) root;
- (NSString *) directory;
- (NSArray *) remotes;
- (NSArray *) entries;
- (NSTableView *) table;
- (NSTextField *) status;
@end
#endif
