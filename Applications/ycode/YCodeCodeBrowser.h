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

#ifndef YCODE_CODE_BROWSER_H
#define YCODE_CODE_BROWSER_H
#import <AppKit/AppKit.h>
/** Searchable, modeless locations and completion results. Items carry a title and optional detail. */
@interface YCodeCodeBrowser
    : NSObject <NSTableViewDataSource, NSTableViewDelegate,
                NSTextFieldDelegate>
{
  NSPanel *_panel;
  NSTextField *_filter;
  NSTableView *_table;
  NSTextView *_details;
  NSArray *_items;
  NSMutableArray *_visibleItems;
  id _target;
}

/**
 * Initializes a browser that sends item activation to the non-retained
 * <var>target</var>.
 */
- (id) initWithTarget: (id)target;

/**
 * Opens the browser with the supplied item dictionaries and window title.
 */
- (void) showItems: (NSArray *)items title: (NSString *)title;

/**
 * Replaces the browser's items and reapplies the current filter.
 */
- (void) updateItems: (NSArray *)items;

/**
 * Returns whether the browser is visible with <var>title</var>.
 */
- (BOOL) isShowingTitle: (NSString *)title;

/**
 * Closes the panel and stops its pending work.
 */
- (void) close;
@end
/**
 * Informal protocol for activation of code-browser results.
 */
@interface NSObject (YCodeCodeBrowserTarget)
/**
 * Activates a selected result dictionary, navigating to its location or
 * applying its completion.
 */
- (void) activateCodeItem: (NSDictionary *)item;
@end
#endif
