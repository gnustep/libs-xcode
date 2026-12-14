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

#ifndef YCODE_PROJECT_REPLACE_H
#define YCODE_PROJECT_REPLACE_H
#import <AppKit/AppKit.h>
@class YCodeWindowController;
@class YCodeEditorController;

/** Preview literal project replacements and apply them as unsaved, undoable edits. */
@interface YCodeProjectReplace
    : NSObject <NSTableViewDataSource, NSTableViewDelegate,
                NSTextFieldDelegate>
{
  YCodeWindowController *_owner;
  YCodeEditorController *_renameEditor;
  BOOL _semantic;
  NSPanel *_panel;
  NSTextField *_find;
  NSTextField *_replacement;
  NSButton *_caseSensitive;
  NSButton *_apply;
  NSTextField *_status;
  NSTableView *_table;
  NSTextView *_details;
  NSMutableArray *_changes;
}

/**
 * Initializes the panel for its non-retained owning project window
 * controller.
 */
- (id) initWithWindowController: (YCodeWindowController *)owner;

/**
 * Shows the panel and refreshes its displayed state.
 */
- (void) show;

/**
 * Displays a semantic-rename error in the preview panel.
 */
- (void) showRenameError: (NSString *)error;

/**
 * Returns whether the current preview is still awaiting a rename with
 * <var>name</var>.
 */
- (BOOL) acceptsRenameNamed: (NSString *)name;

/**
 * Opens semantic-rename controls for the specified editor controller.
 */
- (void) showRenameForEditor: (YCodeEditorController *)editor;

/**
 * Validates a language-server workspace edit against captured text and
 * versions, then displays its preview.
 */
- (void) showWorkspaceEdit: (id)edit
                snapshots: (NSDictionary *)snapshots
                 versions: (NSDictionary *)versions;

/**
 * Converts a supported workspace edit into validated change dictionaries.
 * Returns nil and an error message for unsupported, overlapping, or stale
 * edits.
 */
+ (NSArray *) changesForWorkspaceEdit: (id)edit
                           snapshots: (NSDictionary *)snapshots
                            versions: (NSDictionary *)versions
                               error: (NSString **)error;

/**
 * Closes the panel and stops its pending work.
 */
- (void) close;

/**
 * Collects matching project text and displays proposed replacements without
 * changing files.
 */
- (IBAction) preview: (id)sender;

/**
 * Applies selected preview changes as undoable editor edits after verifying
 * snapshots; files remain unsaved.
 */
- (IBAction) apply: (id)sender;
@end
#endif
