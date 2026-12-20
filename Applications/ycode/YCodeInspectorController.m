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

#import "YCodeInspectorController.h"
#import "YCodeWindowControllerPrivate.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCInspectorView.h"
#import "YCFileInspectorView.h"
#import "YCImageInspectorView.h"
#import "YCSoundInspectorView.h"

@implementation YCodeInspectorController

- (id) initWithOwner: (YCodeWindowController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [super dealloc];
}

- (void) setupInspectorArea
{
  if (_inspectorTabView == nil)
    {
      _inspectorTabView =
          [[NSTabView alloc] initWithFrame: [[_owner inspectorView] bounds]];
      [_inspectorTabView
          setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [[_owner inspectorView] addSubview: _inspectorTabView];
      RELEASE (_inspectorTabView);
    }

  if ([_inspectorTabView numberOfTabViewItems] == 0)
    {
      YCFileInspectorView *inspector = [[YCFileInspectorView alloc]
          initWithFrame: [_inspectorTabView contentRect]];
      [self registerInspectorView: inspector];
      RELEASE (inspector);
      YCImageInspectorView *imageInspector = [[YCImageInspectorView alloc]
          initWithFrame: [_inspectorTabView contentRect]];
      [self registerInspectorView: imageInspector];
      RELEASE (imageInspector);
      YCSoundInspectorView *soundInspector = [[YCSoundInspectorView alloc]
          initWithFrame: [_inspectorTabView contentRect]];
      [self registerInspectorView: soundInspector];
      RELEASE (soundInspector);
    }
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  [center removeObserver: self
                    name: YCodeCurrentDocumentDidChangeNotification
                  object: nil];
  [center addObserver: self
             selector: @selector (updateInspectors:)
                 name: YCodeCurrentDocumentDidChangeNotification
               object: nil];
  [center removeObserver: _owner
                    name: @"YCodeFileModificationDidChange"
                  object: nil];
  [center addObserver: _owner
             selector: @selector (fileModificationChanged:)
                 name: @"YCodeFileModificationDidChange"
               object: nil];
  [self updateInspectors: nil];
}

- (void) registerInspectorView: (YCInspectorView *)inspector
{
  {
    NSEnumerator *itemEnumerator =
        [[_inspectorTabView tabViewItems] objectEnumerator];
    NSTabViewItem *item;
    while ((item = [itemEnumerator nextObject]) != nil)
      if ([[item identifier] isEqual: [inspector inspectorIdentifier]])
        return;
  }
  NSTabViewItem *item = [[NSTabViewItem alloc]
      initWithIdentifier: [inspector inspectorIdentifier]];
  [item setLabel: [inspector inspectorTitle]];
  [inspector setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [item setView: inspector];
  [_inspectorTabView addTabViewItem: item];
  RELEASE (item);
  [inspector inspectDocument: [[_owner editorController] currentDocument]];
}

- (void) updateInspectors: (NSNotification *)notification
{
  if (notification && [notification object] != [_owner editorController])
    return;
  [_owner fileModificationChanged: nil];
  [_owner updateBuildStatus: nil];
  [_owner updateDebuggerViews];
  NSString *identifier =
      [[[_owner editorController] currentDocument] isImageDocument] ? @"image"
                                                                    : @"file";
  if ([[[_owner editorController] currentDocument] isSoundDocument])
    {
      identifier = @"sound";
      // The sound preview's waveform and playback controls live in this pane.
      if ([_owner project] && ![_owner isInspectorVisible])
        [_owner setInspectorVisible: YES];
    }
  [_inspectorTabView selectTabViewItemWithIdentifier: identifier];
  {
    NSEnumerator *itemEnumerator =
        [[_inspectorTabView tabViewItems] objectEnumerator];
    NSTabViewItem *item;
    while ((item = [itemEnumerator nextObject]) != nil)
      [(YCInspectorView *)[item view]
          inspectDocument: [_owner project]
                              ? [[_owner editorController] currentDocument]
                              : nil];
  }
}

@end
