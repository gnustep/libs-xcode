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

#ifndef _YCodeFindController_h_
#define _YCodeFindController_h_

#import "YCodeEditorController.h"

@interface YCodeFindController : NSObject
{
  YCodeEditorController *_owner; /* Non-retained back reference. */
  NSPanel *_findPanel;
  NSTextField *_findField;
  NSTextField *_replaceField;
  NSTextField *_findStatus;
  NSButton *_findCaseSensitive;
  NSButton *_findWrap;
  NSMutableArray *_findButtons;
}

- (id) initWithOwner: (YCodeEditorController *)owner;
- (void) updateFindPanel;
- (void) createFindPanel;
- (void) showFindPanelForReplacement: (BOOL)replacement;
- (void) closeFindPanel;
- (IBAction) findInFile: (id)sender;
- (IBAction) replaceInFile: (id)sender;
- (NSUInteger) findOptions;
- (BOOL) findBackwards: (BOOL)backwards;
- (IBAction) findNext: (id)sender;
- (IBAction) findPrevious: (id)sender;
- (BOOL) replaceRange: (NSRange)range
          withString: (NSString *)replacement
          actionName: (NSString *)name;
- (BOOL) replaceSelectedMatch;
- (IBAction) replaceMatch: (id)sender;
- (IBAction) replaceAndFind: (id)sender;
- (IBAction) replaceAll: (id)sender;
@end
#endif
