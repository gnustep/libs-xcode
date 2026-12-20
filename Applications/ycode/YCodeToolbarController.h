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

#ifndef _YCodeToolbarController_h_
#define _YCodeToolbarController_h_

#import "YCodeWindowController.h"

@interface YCodeToolbarController : NSObject
{
  YCodeWindowController *_owner; /* Non-retained back reference. */
  IBOutlet NSToolbar *_toolbar;
}

- (id) initWithOwner: (YCodeWindowController *)owner;
- (void) setupToolbar;
- (void) populateTargetSelector: (NSPopUpButton *)selector;
- (void) populateArchitectureSelector: (NSPopUpButton *)selector;
- (void) selectArchitecture: (NSPopUpButton *)sender;
- (void) refreshTargetSelectors;
- (void) selectBuildTarget: (NSPopUpButton *)sender;
- (BOOL) validateToolbarItem: (NSToolbarItem *)item;
- (void) displayStatus: (NSString *)text;
- (NSArray *) toolbarAllowedItemIdentifiers: (NSToolbar *)toolbar;
- (NSArray *) toolbarDefaultItemIdentifiers: (NSToolbar *)toolbar;
- (NSToolbarItem *) toolbar: (NSToolbar *)toolbar
        itemForItemIdentifier: (NSString *)itemIdentifier
    willBeInsertedIntoToolbar: (BOOL)flag;
@end
#endif
