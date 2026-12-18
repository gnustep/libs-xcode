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

#ifndef _YCODEPROJECTNAVIGATORITEM_H_
#define _YCODEPROJECTNAVIGATORITEM_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class PBXFileReference;
@class PBXGroup;

/**
 * Kind of project-model object represented by a navigator node.
 */
typedef enum
{
  /** Project root node. */
  YCodeNavigatorItemTypeProject,
  /** Project group or directory node. */
  YCodeNavigatorItemTypeGroup,
  /** File-reference node. */
  YCodeNavigatorItemTypeFile,
  /** Build-target node. */
  YCodeNavigatorItemTypeTarget,
  /** Build-phase node. */
  YCodeNavigatorItemTypeBuildPhase
} YCodeNavigatorItemType;

/**
 * Navigator node wrapping a project object with display metadata, parent and
 * child relationships, and expansion state.
 */
@interface YCodeProjectNavigatorItem : NSObject
{
  id _representedObject;
  YCodeNavigatorItemType _itemType;

  NSMutableArray *_children;
  NSMutableSet *_childIdentities;
  YCodeProjectNavigatorItem *_parent;

  NSString *_displayName;
  NSImage *_icon;

  BOOL _isExpanded;
  BOOL _isLeaf;
}

/* Initialization */
/**
 * Initializes a navigator node for the supplied model object and item type.
 */
- (id) initWithRepresentedObject: (id)object type: (YCodeNavigatorItemType)type;

/* Represented object */
/**
 * Returns the underlying project-model object.
 */
- (id) representedObject;

/**
 * Sets the underlying project-model object.
 */
- (void) setRepresentedObject: (id)object;

/* Item type */
/**
 * Returns the kind of project object represented by this navigator node.
 */
- (YCodeNavigatorItemType) itemType;

/**
 * Sets the kind of project object represented by this navigator node.
 */
- (void) setItemType: (YCodeNavigatorItemType)type;

/* Display properties */
/**
 * Returns the human-readable display name.
 */
- (NSString *) displayName;

/**
 * Sets the label displayed for this navigator node.
 */
- (void) setDisplayName: (NSString *)name;

/**
 * Returns the image displayed beside the navigator item.
 */
- (NSImage *) icon;

/**
 * Sets the image displayed beside the navigator item.
 */
- (void) setIcon: (NSImage *)icon;

/* Tree structure */
/**
 * Returns the child nodes in display order.
 */
- (NSArray *) children;

/**
 * Adds a child node if it is not already represented and assigns its parent.
 */
- (void) addChild: (YCodeProjectNavigatorItem *)child;

/**
 * Removes a child node from this item.
 */
- (void) removeChild: (YCodeProjectNavigatorItem *)child;

/**
 * Returns the parent navigator node, or nil for a root.
 */
- (YCodeProjectNavigatorItem *) parent;

/**
 * Sets the parent navigator node.
 */
- (void) setParent: (YCodeProjectNavigatorItem *)parent;

/* State */
/**
 * Returns whether the navigator node is expanded.
 */
- (BOOL) isExpanded;

/**
 * Sets whether the navigator node is expanded.
 */
- (void) setExpanded: (BOOL)expanded;

/**
 * Returns whether the navigator node has no expandable children.
 */
- (BOOL) isLeaf;

/**
 * Sets whether the navigator node has no expandable children.
 */
- (void) setLeaf: (BOOL)leaf;

/* Convenience methods */
/**
 * Returns whether this item represents a project group.
 */
- (BOOL) isGroup;

/**
 * Returns whether this item represents a file reference.
 */
- (BOOL) isFile;

/**
 * Returns whether this item represents the project root.
 */
- (BOOL) isProject;

/**
 * Returns whether this item represents a build target.
 */
- (BOOL) isTarget;

/* File path for file items */
/**
 * Returns the filesystem path associated with the document or navigator item.
 */
- (NSString *) filePath;

@end

#endif // _YCODEPROJECTNAVIGATORITEM_H_