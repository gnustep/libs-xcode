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

#ifndef _YCODEPROJECTNAVIGATORCONTROLLER_H_
#define _YCODEPROJECTNAVIGATORCONTROLLER_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class YCodeProject;
@class YCodeProjectNavigatorItem;

/**
 * Builds and maintains the project outline, resolves file paths, and handles
 * navigator editing actions.
 */
@interface YCodeProjectNavigatorController
    : NSObject <NSOutlineViewDataSource, NSOutlineViewDelegate>
{
  YCodeProject *_project;
  NSOutlineView *_outlineView;

  NSMutableArray *_rootItems;
  NSMutableDictionary *_itemCache;
  NSDictionary *_previousItems;
  NSMutableSet *_thumbnailItems;

  // Context menu
  NSMenu *_contextMenu;
}

/* Project association */
/**
 * Returns the project associated with this controller.
 */
- (YCodeProject *) project;

/**
 * Sets the project associated with this controller.
 */
- (void) setProject: (YCodeProject *)project;

/* Outline view association */
/**
 * Returns the outline view displaying the project tree.
 */
- (NSOutlineView *) outlineView;

/**
 * Sets the outline view displaying the project tree.
 */
- (void) setOutlineView: (NSOutlineView *)outlineView;

/* Project tree management */
/**
 * Invalidates cached navigator items and reloads the project tree.
 */
- (void) projectDidChange;

/**
 * Refreshes application-product icons after build output changes.
 */
- (void) refreshApplicationIcons;

/**
 * Rebuilds the navigator hierarchy from the current project.
 */
- (void) reloadProjectTree;

/**
 * Returns the top-level navigator items.
 */
- (NSArray *) rootItems;

/**
 * Returns the project-resolved filesystem path for <var>item</var>, or nil if
 * it does not represent a file.
 */
- (NSString *) resolvedFilePathForNavigatorItem:
    (YCodeProjectNavigatorItem *)item;

/* Item management */
/**
 * Returns the navigator item associated with a project-model object.
 */
- (YCodeProjectNavigatorItem *) itemForObject: (id)object;

/**
 * Expands the specified item in the outline view.
 */
- (void) expandItem: (YCodeProjectNavigatorItem *)item;

/**
 * Selects and reveals the specified navigator item.
 */
- (void) selectItem: (YCodeProjectNavigatorItem *)item;

/* File operations */
/**
 * Prompts for files to add to the project.
 */
- (IBAction) addFile: (id)sender;

/**
 * Prompts for a new group name and adds it to the project.
 */
- (IBAction) addGroup: (id)sender;

/**
 * Handles removal of selected navigator items, including the user's
 * reference-removal or Trash choice.
 */
- (IBAction) deleteItem: (id)sender;

/**
 * Begins renaming the selected navigator item.
 */
- (IBAction) renameItem: (id)sender;

/* Context menu */
/**
 * Returns the navigator context menu.
 */
- (NSMenu *) contextMenu;

/**
 * Creates the navigator's contextual actions menu.
 */
- (void) setupContextMenu;

@end

#endif // _YCODEPROJECTNAVIGATORCONTROLLER_H_
