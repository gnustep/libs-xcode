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

#import "YCModelViews.h"

/* Share the locally drawn paper with the scroll view's exposed background. */
NSColor *
YCModelBackground (BOOL objectsPane)
{
  NSColor *graphPaper = nil;

  if (objectsPane)
    return [NSColor blackColor];
  if (graphPaper == nil)
    {
      NSImage *tile = [[NSImage alloc] initWithSize: NSMakeSize (100, 100)];
      NSInteger position;

      [tile lockFocus];
      [[NSColor colorWithCalibratedRed: 0.10 green: 0.12 blue: 0.15 alpha: 1] set];
      NSRectFill (NSMakeRect (0, 0, 100, 100));
      [[NSColor colorWithCalibratedRed: 0.16 green: 0.19 blue: 0.23 alpha: 1] set];
      for (position = 20; position < 100; position += 20)
        {
          NSRectFill (NSMakeRect (position, 0, 1, 100));
          NSRectFill (NSMakeRect (0, position, 100, 1));
        }
      [[NSColor colorWithCalibratedRed: 0.23 green: 0.27 blue: 0.32 alpha: 1] set];
      NSRectFill (NSMakeRect (0, 0, 1, 100));
      NSRectFill (NSMakeRect (0, 0, 100, 1));
      [tile unlockFocus];
      graphPaper = [[NSColor colorWithPatternImage: tile] retain];
      [tile release];
    }
  return graphPaper;
}

static const CGFloat YCModelTitleHeight = 22;

@implementation YCModelCanvas
- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [_previewViews release];
  [_previewSizes release];
  [_previewOrigins release];
  [super dealloc];
}

- (void) addPreviewView: (NSView *)view
{
  if (_previewViews == nil)
    {
      _previewViews = [[NSMutableArray alloc] init];
      _previewSizes = [[NSMutableArray alloc] init];
      _previewOrigins = [[NSMutableDictionary alloc] init];
    }
  [_previewViews addObject: view];
  [_previewSizes addObject: [NSValue valueWithSize: [view bounds].size]];
  [view setAutoresizesSubviews: NO];
  [self addSubview: view];
}

- (void) setPreviewTop: (CGFloat)top
{
  _previewTop = top;
}

- (void) viewDidMoveToSuperview
{
  [super viewDidMoveToSuperview];
  [[NSNotificationCenter defaultCenter]
      removeObserver: self
                name: NSViewFrameDidChangeNotification
              object: nil];
  if (!_objectsPane && [[self superview] isKindOfClass: [NSClipView class]])
    {
      [[self superview] setPostsFrameChangedNotifications: YES];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (previewViewportChanged:)
                 name: NSViewFrameDidChangeNotification
               object: [self superview]];
      [self layoutPreviews];
    }
}

- (void) previewViewportChanged: (NSNotification *)notification
{
  [self layoutPreviews];
}

- (void) layoutPreviews
{
  NSView *clip = [self superview];
  NSUInteger pass;

  if (_objectsPane || _layingOut || clip == nil)
    return;
  _layingOut = YES;
  /* A newly visible vertical scroller can reduce the available width. */
  for (pass = 0; pass < 3; pass++)
    {
      CGFloat width = MAX (1, [clip bounds].size.width);
      CGFloat inset = MIN (20, width / 4);
      CGFloat available = width - 2 * inset;
      CGFloat x = inset, y = _previewTop, rowHeight = 0;
      CGFloat bottom = _previewTop;
      NSUInteger index;
      NSEnumerator *labels = [[self subviews] objectEnumerator];
      NSView *label;

      while ((label = [labels nextObject]))
        if ([label isKindOfClass: [NSTextField class]])
          {
            NSRect frame = [label frame];
            frame.origin.x = inset;
            frame.size.width = available;
            [label setFrame: frame];
          }
      for (index = 0; index < [_previewViews count]; index++)
        {
          NSView *view = [_previewViews objectAtIndex: index];
          NSSize natural = [[_previewSizes objectAtIndex: index] sizeValue];
          CGFloat scale
              = natural.width > 0 ? MIN (1, available / natural.width) : 1;
          NSSize size
              = NSMakeSize (natural.width * scale, natural.height * scale);

          if (x > inset && x + size.width > width - inset)
            {
              x = inset;
              y += rowHeight + 24;
              rowHeight = 0;
            }
          /* Scale only oversized previews; retain the archived widget geometry. */
          [view setFrame: NSMakeRect (x, y, size.width, size.height)];
          [view setBoundsSize: natural];
          NSValue *origin = [_previewOrigins
              objectForKey: [NSValue valueWithNonretainedObject: view]];
          if (origin)
            {
              NSPoint point = [origin pointValue];
              point.x = MAX (0, MIN (point.x, width - size.width));
              point.y = MAX (_previewTop, point.y);
              [view setFrameOrigin: point];
            }
          bottom = MAX (bottom, NSMaxY ([view frame]));
          x += size.width + 24;
          rowHeight = MAX (rowHeight, size.height);
        }
      [self setFrameSize: NSMakeSize (width, MAX (bottom + 20,
                                                 [clip bounds].size.height))];
      if ([clip bounds].size.width == width)
        break;
    }
  _layingOut = NO;
  [self setNeedsDisplay: YES];
}

- (void) setObjectsPane: (BOOL)flag
{
  _objectsPane = flag;
  [self setNeedsDisplay: YES];
}

- (BOOL) isFlipped
{
  return YES;
}

- (NSView *) nextKeyView
{
  return nil;
}

- (NSView *) hitTest: (NSPoint)point
{
  return [super hitTest: point] ? self : nil;
}

- (void) mouseDown: (NSEvent *)event
{
  NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
  NSEnumerator *views = [[self subviews] reverseObjectEnumerator];
  NSView *view;

  _draggedPreview = nil;
  if (_objectsPane)
    return;
  while ((view = [views nextObject]))
    if ([_previewViews containsObject: view]
        && NSPointInRect (point, [view frame]))
      {
        if ([view isKindOfClass: [YCModelWindowFrame class]] &&
            [(YCModelWindowFrame *)view isTitlePoint: [view convertPoint: point
                                                               fromView: self]])
          {
            _draggedPreview = view;
            _dragOffset = NSMakePoint (point.x - NSMinX ([view frame]),
                                       point.y - NSMinY ([view frame]));
            [self addSubview: view positioned: NSWindowAbove relativeTo: nil];
          }
        break;
      }
}

- (void) mouseDragged: (NSEvent *)event
{
  if (_draggedPreview)
    {
      NSPoint point = [self convertPoint: [event locationInWindow]
                                fromView: nil];
      point.x = MAX (0, MIN (point.x - _dragOffset.x,
                             [self bounds].size.width -
                                 [_draggedPreview frame].size.width));
      point.y = MAX (_previewTop, point.y - _dragOffset.y);
      [_previewOrigins
          setObject: [NSValue valueWithPoint: point]
             forKey: [NSValue valueWithNonretainedObject: _draggedPreview]];
      [self layoutPreviews];
      [self autoscroll: event];
    }
}

- (void) mouseUp: (NSEvent *)event
{
  _draggedPreview = nil;
}

- (void) drawRect: (NSRect)rect
{
  [YCModelBackground (_objectsPane) set];
  NSRectFill (rect);
}

@end

/* These frames are views, not application windows: the archived interface
 * stays inside the editor and never enters NSApplication's window lifecycle. */

/* Approximate Window Maker's raised, square title-bar segments locally,
 * independently of the AppKit theme and without live window buttons. */
static void
YCModelTitleSegment (NSRect rect)
{
  [[NSColor blackColor] set];
  NSRectFill (rect);
  [[NSColor colorWithCalibratedWhite: 0.38 alpha: 1] set];
  NSRectFill (
      NSMakeRect (NSMinX (rect), NSMaxY (rect) - 1, rect.size.width, 1));
  NSRectFill (NSMakeRect (NSMinX (rect), NSMinY (rect), 1, rect.size.height));
  [[NSColor colorWithCalibratedWhite: 0.16 alpha: 1] set];
  NSRectFill (NSMakeRect (NSMinX (rect), NSMinY (rect), rect.size.width, 1));
  NSRectFill (
      NSMakeRect (NSMaxX (rect) - 1, NSMinY (rect), 1, rect.size.height));
}

@implementation YCModelWindowFrame
- (id) initWithContentView: (NSView *)view
                    title: (NSString *)title
                styleMask: (NSUInteger)style
{
  NSSize size = [view frame].size;
  CGFloat barHeight = (style & NSTitledWindowMask) ? YCModelTitleHeight : 0;
  if ((self = [super initWithFrame: NSMakeRect (0, 0, size.width + 2,
                                               size.height + barHeight + 2)]))
    {
      _previewStyle = style;
      [view removeFromSuperview];
      [view setFrameOrigin: NSMakePoint (1, 1)];
      [self addSubview: view];
      if (barHeight)
        {
          CGFloat titleInset
              = (style & (NSClosableWindowMask | NSMiniaturizableWindowMask))
                    ? 24
                    : 4;
          NSTextField *label = [[NSTextField alloc]
              initWithFrame: NSMakeRect (1 + titleInset, size.height + 3,
                                        MAX (0, size.width - 2 * titleInset),
                                        18)];
          [label setStringValue: title ? title : @""];
          [label setAlignment: NSCenterTextAlignment];
          [label setFont: [NSFont boldSystemFontOfSize: 12]];
          [label setTextColor: [NSColor whiteColor]];
          [[label cell] setLineBreakMode: NSLineBreakByTruncatingTail];
          [label setEditable: NO];
          [label setBezeled: NO];
          [label setDrawsBackground: NO];
          [self addSubview: label];
          [label release];
        }
    }
  return self;
}

- (BOOL) isTitlePoint: (NSPoint)point
{
  NSRect bar = NSMakeRect (1, NSMaxY ([self bounds]) - YCModelTitleHeight - 1,
                           [self bounds].size.width - 2, YCModelTitleHeight);
  return (_previewStyle & NSTitledWindowMask) && NSPointInRect (point, bar);
}

- (void) drawRect: (NSRect)rect
{
  [[NSColor windowBackgroundColor] set];
  NSRectFill ([self bounds]);
  [[NSColor blackColor] set];
  NSFrameRect ([self bounds]);
  if (_previewStyle & NSTitledWindowMask)
    {
      NSRect bar
          = NSMakeRect (1, NSMaxY ([self bounds]) - YCModelTitleHeight - 1,
                        [self bounds].size.width - 2, YCModelTitleHeight);
      YCModelTitleSegment (bar);
      if ((_previewStyle & NSMiniaturizableWindowMask) && bar.size.width >= 44)
        {
          NSRect button = NSMakeRect (NSMinX (bar), NSMinY (bar),
                                      YCModelTitleHeight, YCModelTitleHeight);
          YCModelTitleSegment (button);
          [[NSColor whiteColor] set];
          NSRectFill (
              NSMakeRect (NSMinX (button) + 7, NSMinY (button) + 6, 8, 2));
        }
      if ((_previewStyle & NSClosableWindowMask)
          && bar.size.width >= YCModelTitleHeight)
        {
          NSRect button
              = NSMakeRect (NSMaxX (bar) - YCModelTitleHeight, NSMinY (bar),
                            YCModelTitleHeight, YCModelTitleHeight);
          NSBezierPath *cross = [NSBezierPath bezierPath];
          YCModelTitleSegment (button);
          [[NSColor whiteColor] set];
          [cross setLineWidth: 2];
          [cross moveToPoint: NSMakePoint (NSMinX (button) + 7,
                                          NSMinY (button) + 7)];
          [cross lineToPoint: NSMakePoint (NSMinX (button) + 15,
                                          NSMinY (button) + 15)];
          [cross moveToPoint: NSMakePoint (NSMinX (button) + 7,
                                          NSMinY (button) + 15)];
          [cross lineToPoint: NSMakePoint (NSMinX (button) + 15,
                                          NSMinY (button) + 7)];
          [cross stroke];
        }
    }
}

@end

#ifdef GNUSTEP
@implementation YCModelMenuView
- (id) initWithPreviewMenu: (NSMenu *)menu
{
  if ((self = [super initWithFrame: NSZeroRect]))
    {
      _previewMenu = [menu retain];
      [menu setAutoenablesItems: NO];
      [self setMenu: menu];
      [self sizeToFit];
    }
  return self;
}

- (void) dealloc
{
  [self setMenu: nil];
  [_previewMenu release];
  [super dealloc];
}

@end
#endif

/* Keep keyboard traversal from entering archived text fields or controls. */
void
YCMakeModelViewReadOnly (NSView *view, NSView *canvas)
{
  NSEnumerator *enumerator = [[view subviews] objectEnumerator];
  NSView *child;
  [view setNextKeyView: canvas];
  if ([view isKindOfClass: [NSControl class]])
    [(NSControl *)view setRefusesFirstResponder: YES];
  if ([view isKindOfClass: [NSTextView class]])
    {
      [(NSTextView *)view setEditable: NO];
      [(NSTextView *)view setSelectable: NO];
    }
  while ((child = [enumerator nextObject]))
    YCMakeModelViewReadOnly (child, canvas);
}

/* The editor owns this view; its callback must not retain the document. */
@implementation YCModelEditorView
- (void) setOverlayOwner: (id)owner
{
  _overlayOwner = owner;
}

- (void) viewDidMoveToWindow
{
  [super viewDidMoveToWindow];
  [_overlayOwner performSelector: @selector (updateConnectionLine)];
}

- (void) setHidden: (BOOL)hidden
{
  [super setHidden: hidden];
  [_overlayOwner performSelector: @selector (updateConnectionLine)];
}

@end

@implementation YCModelConnectionWindow
- (BOOL) canBecomeKeyWindow
{
  return NO;
}

- (BOOL) canBecomeMainWindow
{
  return NO;
}

@end

@implementation YCModelConnectionLineView
- (void) drawRect: (NSRect)rect
{
  [[[self window] backgroundColor] set];
  NSRectFill (rect);
}

@end
@implementation YCModelConnectionTagView
- (void) setBackdrop: (NSImage *)image
{
  ASSIGN (_backdrop, image);
  [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)rect
{
  [_backdrop drawInRect: [self bounds]
               fromRect: NSZeroRect
              operation: NSCompositeCopy
               fraction: 1];
  [super drawRect: rect];
}

- (void) dealloc
{
  [_backdrop release];
  [super dealloc];
}

@end
