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

#ifndef YCODE_DEBUGGER_REGISTRY_H
#define YCODE_DEBUGGER_REGISTRY_H
#import "YCodeDebuggerBackend.h"
/**
 * Discovers versioned debugger bundles and creates independent backend
 * sessions.
 */
@interface YCodeDebuggerRegistry : NSObject
{
  NSMutableDictionary *_classes;
  NSMutableArray *_bundles;
}

/**
 * Returns the process-wide registry, loading bundles from the standard search
 * paths.
 */
+ (YCodeDebuggerRegistry *) sharedRegistry;

/**
 * Initializes an independent registry using the supplied bundle search
 * directories.
 */
- (id) initWithSearchPaths: (NSArray *)paths;

/**
 * Loads and validates a bundle at <var>path</var>, returning YES if its
 * provider is registered.
 */
- (BOOL) loadBundleAtPath: (NSString *)path;

/**
 * Returns the identifiers of registered debugger backends.
 */
- (NSArray *) backendIdentifiers;

/** Returns a retained session, or nil. Nil identifier uses user default
 * YCodeDebuggerBackend, then gdb. Unknown explicit identifiers never fall back. */
- (id<YCodeDebuggerBackend>) newBackendWithIdentifier: (NSString *)identifier;
@end
#endif
