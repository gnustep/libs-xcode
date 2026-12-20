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

#ifndef _YCodeWindowControllerPrivate_h_
#define _YCodeWindowControllerPrivate_h_

#import "YCodeWindowController.h"

NSScrollView *YCodeScrollViewWithDocumentView (NSView *documentView);

@interface YCTranscriptTextView : NSTextView
@end

@interface YCodeWindowController (Panels)
- (NSTabView *) bottomTabView;
- (NSTabView *) navigatorTabView;
- (NSView *) inspectorView;
- (NSView *) bottomView;
- (BOOL) prepareBuild;
- (BOOL) prepareRun;
- (void) fileModificationChanged: (NSNotification *)notification;
- (void) updateDebuggerViews;
- (NSArray *) projectSearchPaths;
- (void) refreshTargetSelectors;
- (void) updateBuildStatus: (id)sender;
- (NSString *) buildStatusText;
- (void) appendConsoleOutput: (NSString *)output;
- (NSAttributedString *) decodeOutput: (NSString *)output
                              stream: (NSString *)stream;
@end
#endif
