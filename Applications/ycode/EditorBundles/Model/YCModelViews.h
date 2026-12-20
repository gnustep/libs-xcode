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

#ifndef _YCModelViews_h_
#define _YCModelViews_h_
#import <AppKit/AppKit.h>

NSColor *YCModelBackground (BOOL objectsPane);
void YCMakeModelViewReadOnly (NSView *view, NSView *canvas);

@interface YCModelWindowFrame : NSView
{
  NSUInteger _previewStyle;
}

- (id) initWithContentView: (NSView *)view
                    title: (NSString *)title
                styleMask: (NSUInteger)style;
- (BOOL) isTitlePoint: (NSPoint)point;
@end

/* Intercept input before it reaches any archived control. The surrounding
 * scroll view remains interactive, but the model cannot receive actions. */
@interface YCModelCanvas : NSView
{
  BOOL _objectsPane;
  BOOL _layingOut;
  CGFloat _previewTop;
  NSMutableArray *_previewViews;
  NSMutableArray *_previewSizes;
  NSMutableDictionary *_previewOrigins;
  NSView *_draggedPreview;
  NSPoint _dragOffset;
}

- (void) setObjectsPane: (BOOL)flag;
- (void) addPreviewView: (NSView *)view;
- (void) setPreviewTop: (CGFloat)top;
- (void) layoutPreviews;
@end
#ifdef GNUSTEP
/* NSMenuView normally borrows its menu from NSMenu's own window. Our embedded
 * representation must retain it independently across document reloads. */
@interface YCModelMenuView : NSMenuView
{
  NSMenu *_previewMenu;
}

- (id) initWithPreviewMenu: (NSMenu *)menu;
@end
#endif
@interface YCModelEditorView : NSView
{
  id _overlayOwner;
}

- (void) setOverlayOwner: (id)owner;
@end
@interface YCModelConnectionWindow : NSWindow
@end
@interface YCModelConnectionLineView : NSView
@end

/* Composite the tag over the editor's pixels so transparent icon corners
 * also work on X11 desktops without a compositing window manager. */
@interface YCModelConnectionTagView : NSImageView
{
  NSImage *_backdrop;
}

- (void) setBackdrop: (NSImage *)image;
@end
#endif
