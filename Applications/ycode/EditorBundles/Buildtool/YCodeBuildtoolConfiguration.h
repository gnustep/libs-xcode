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

#ifndef _YCODEBUILDTOOLCONFIGURATION_H_
#define _YCODEBUILDTOOLCONFIGURATION_H_
#import <Foundation/Foundation.h>

/** Setting metadata and validation shared by the form and source editor. */
@interface YCodeBuildtoolConfiguration : NSObject
/**
 * Returns setting metadata dictionaries from the bundle's Settings.plist
 * resource.
 */
+ (NSArray *) settings;

/**
 * Returns the setting metadata for <var>key</var>, or nil if the key is
 * unknown.
 */
+ (NSDictionary *) settingForKey: (NSString *)key;

/**
 * Returns a validation message for <var>value</var> according to
 * <var>setting</var>, or nil when accepted.
 */
+ (NSString *) validationErrorForValue: (id)value
                              setting: (NSDictionary *)setting;

/**
 * Returns a validation message for the configuration dictionary, or nil when
 * accepted.
 */
+ (NSString *) validationErrorForDictionary: (NSDictionary *)dictionary;

/**
 * Decodes and validates property-list data. Returns a mutable dictionary, or
 * nil and an error message. The optional format pointer receives the detected
 * format.
 */
+ (NSMutableDictionary *) dictionaryFromData: (NSData *)data
                                     format: (NSPropertyListFormat *)format
                                      error: (NSString **)error;
@end
#endif
