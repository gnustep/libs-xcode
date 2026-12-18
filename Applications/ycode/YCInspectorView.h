/*
   Project: Ycode

   Copyright (C) 2018 Free Software Foundation

   Author: Gregory John Casamento,,,

   Created: 2018-12-17 20:16:45 -0500 by heron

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

#ifndef _YCINSPECTORVIEW_H_
#define _YCINSPECTORVIEW_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class YCodeEditorDocument;

/** Subclass and register with the window to add an inspector.
 * Identifiers must be unique within a window. Views receive nil on close.
 */
@interface YCInspectorView : NSView
{
}

/**
 * Returns the unique identifier used to register this inspector within a
 * window.
 */
- (NSString *) inspectorIdentifier;

/**
 * Returns the title displayed on the inspector's tab.
 */
- (NSString *) inspectorTitle;

/**
 * Subclass hook to inspect a document; nil requests that the display be
 * cleared. The base implementation does nothing.
 */
- (void) inspectDocument: (YCodeEditorDocument *)document;

@end

#endif // _YCINSPECTORVIEW_H_
