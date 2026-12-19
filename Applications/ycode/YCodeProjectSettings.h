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

#ifndef _YCODEPROJECTSETTINGS_H_
#define _YCODEPROJECTSETTINGS_H_
#import <AppKit/AppKit.h>
@class YCodeProject;

/** Serialize a project dictionary with the same quoting as Project Settings. */
NSString *YCodeProjectSource (NSDictionary *project);

/** Transactional build-settings editor for an open Xcode project. */
@interface YCodeProjectSettings
    : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
  YCodeProject *_project;
  id _modelSnapshot;
  NSPanel *_panel;
  NSPopUpButton *_scope;
  NSPopUpButton *_configuration;
  NSPopUpButton *_mode;
  NSPopUpButton *_arc;
  NSPopUpButton *_valueType;
  NSTableView *_table;
  NSView *_form;
  NSTextView *_source;
  NSTextView *_value;
  NSTextField *_key;
  NSTextField *_status;
  NSMutableDictionary *_draft;
  NSDictionary *_original;
  NSData *_diskData;
  NSMutableDictionary *_models;
  NSArray *_keys;
  NSString *_path;
  NSString *_editingConfiguration;
  NSInteger _scopeIndex;
  NSInteger _configurationIndex;
  NSInteger _modeIndex;
  BOOL _pendingOverride;
  BOOL _dirty;
  BOOL _sourceDirty;
}

/** Initializes an editor without retaining its owning project. */
- (id) initWithProject: (YCodeProject *)project;
/** Loads saved settings and shows the editor; preserves an existing draft. */
- (void) show;
/** Open the selected target without discarding a pending settings draft. */
- (void) showTarget: (NSString *)identifier;
/** Reads a fresh snapshot; callers must first resolve unsaved draft changes. */
- (BOOL) reload;
/** Validates and atomically saves the draft, updating the open build model. */
- (BOOL) save;
/** Offers Save, Discard, or Cancel when a draft is modified. */
- (BOOL) canClose;
/** Hides the editor after the owning project has approved closing. */
- (void) close;
/** Sets a string/list override, or removes it when value is nil. */
- (BOOL) setSetting: (NSString *)key value: (id)value;
/** Parses Source and accepts build-setting changes without altering references. */
- (BOOL) acceptSource: (NSString *)source;
/** Returns the complete project property list as editable OpenStep source. */
- (NSString *) sourceText;
@end
#endif
