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

#ifndef YCODE_COMPILER_SETTINGS_H
#define YCODE_COMPILER_SETTINGS_H
#import <AppKit/AppKit.h>
@class YCodeProject;

/**
 * Posted when saved compiler overrides change so language-server
 * configurations can be refreshed.
 */
extern NSString *YCodeCompilerSettingsDidChangeNotification;

/** Per-user compiler overrides. A nil project addresses global defaults. */
@interface YCodeCompilerSettings : NSObject
{
  YCodeProject *_project;
  NSPanel *_panel;
  NSButton *_inherit;
  NSTextField *_database;
  NSTextView *_flags;
  NSTextField *_status;
}

/**
 * Returns the user-defaults key for project compiler overrides; nil selects
 * global settings.
 */
+ (NSString *) defaultsKeyForProject: (YCodeProject *)project;

/**
 * Returns the saved compiler overrides for <var>project</var>, or global settings
 * for nil.
 */
+ (NSDictionary *) settingsForProject: (YCodeProject *)project;

/**
 * Persists compiler settings and posts the compiler-settings change
 * notification.
 */
+ (void) saveSettings: (NSDictionary *)settings
          forProject: (YCodeProject *)project;

/**
 * Returns one compiler argument per nonempty line, trimming surrounding
 * whitespace. Quotes and spaces within a line are preserved rather than
 * shell-parsed.
 */
+ (NSArray *) flagsFromText: (NSString *)text;

/**
 * Returns resolved compiler settings and source-database metadata without
 * modifying the database. The dictionary includes an error entry when
 * configuration cannot be resolved.
 */
+ (NSDictionary *) configurationForProject: (YCodeProject *)project
                               sourcePath: (NSString *)path;

/**
 * Returns a configuration dictionary containing private compiler-command
 * files with overrides applied, or an error entry describing why preparation
 * failed. Release temporary files with +removePreparedConfiguration:.
 */
+ (NSDictionary *) prepareConfiguration: (NSDictionary *)configuration;

/**
 * Removes temporary files owned by a prepared compiler configuration.
 */
+ (void) removePreparedConfiguration: (NSDictionary *)configuration;

/**
 * Returns a diagnostic explaining unavailable definition lookup for the
 * configuration.
 */
+ (NSString *) noDefinitionMessageForConfiguration:
    (NSDictionary *)configuration;

/**
 * Initializes the receiver for <var>project</var>.
 */
- (id) initWithProject: (YCodeProject *)project;

/**
 * Shows the panel and refreshes its displayed state.
 */
- (void) show;

/**
 * Saves the compiler-settings form and notifies consumers of the new
 * overrides.
 */
- (void) apply: (id)sender;

/**
 * Updates the compiler-settings form when inheritance is toggled.
 */
- (void) changeInheritance: (id)sender;
@end
#endif
