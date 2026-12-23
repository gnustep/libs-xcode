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

#import <objc/runtime.h>
#import "YCodeProjectNavigatorController.h"
#import "YCodeProjectNavigatorItem.h"
#import "YCodeProject.h"
#import "YCodeWorkspace.h"
#import "YCodeBuildSystem.h"
#import <XCode/PBXProject.h>
#import <XCode/PBXGroup.h>
#import <XCode/PBXFileReference.h>
#import <XCode/PBXTarget.h>
#import <XCode/PBXNativeTarget.h>

/* NSTextFieldCell preserves the table's selection colors, including dark themes. */
@interface YCodeNavigatorCell : NSTextFieldCell
{
  NSImage *_navigatorImage;
}

@end

@implementation YCodeNavigatorCell
- (void) dealloc
{
  RELEASE (_navigatorImage);
  [super dealloc];
}

- (id) copyWithZone: (NSZone *)zone
{
  YCodeNavigatorCell *cell = [super copyWithZone: zone];
  cell->_navigatorImage = RETAIN (_navigatorImage);
  return cell;
}

- (void) setImage: (NSImage *)image
{
  ASSIGN (_navigatorImage, image);
}

- (NSImage *) image
{
  return _navigatorImage;
}

- (NSRect) imageRectForBounds: (NSRect)bounds
{
  NSSize size = [_navigatorImage size];
  return NSMakeRect (NSMinX (bounds) + 2 + (16 - size.width) / 2,
                     NSMidY (bounds) - size.height / 2, size.width,
                     size.height);
}

- (void) drawInteriorWithFrame: (NSRect)frame inView: (NSView *)view
{
  if (_navigatorImage)
    {
      [NSGraphicsContext saveGraphicsState];
      NSRectClip (frame);
      [_navigatorImage drawInRect: [self imageRectForBounds: frame]
                         fromRect: NSZeroRect
                        operation: NSCompositeSourceOver
                         fraction: 1.0
                   respectFlipped: YES
                            hints: nil];
      [NSGraphicsContext restoreGraphicsState];
      frame.origin.x += 20;
      frame.size.width = MAX (0, frame.size.width - 20);
    }
  [super drawInteriorWithFrame: frame inView: view];
}

- (NSSize) cellSize
{
  NSSize size = [super cellSize];
  if (_navigatorImage)
    size.width += 20;
  size.height = MAX (20, size.height);
  return size;
}

@end

@implementation YCodeProjectNavigatorController

- (NSString *) resolvedPathForNavigatorItem: (YCodeProjectNavigatorItem *)item
{
  id object = [item representedObject];
  NSString *path;
  NSString *sourceTree;
  NSString *basePath = nil;

  if (item == nil || object == [_project project])
    {
      return [_project projectDirectoryPath];
    }
  if (![object isKindOfClass: [PBXFileReference class]]
      && ![object isKindOfClass: [PBXGroup class]])
    {
      return nil;
    }

  path = [object path];
  sourceTree = [object sourceTree];
  if ([path isAbsolutePath])
    {
      return [path stringByStandardizingPath];
    }
  if ([sourceTree length] == 0 || [sourceTree isEqualToString: @"<group>"])
    {
      basePath = [self resolvedPathForNavigatorItem: [item parent]];
    }
  else if ([sourceTree isEqualToString: @"SOURCE_ROOT"])
    {
      basePath = [_project projectDirectoryPath];
    }
  else if ([sourceTree isEqualToString: @"BUILT_PRODUCTS_DIR"])
    {
      NSString *directory = [_project projectDirectoryPath];
      if (!directory || ![path length])
        return nil;
      NSMutableArray *roots = [NSMutableArray array];
      NSEnumerator *targets = [[[_project project] targets] objectEnumerator];
      PBXTarget *target;
      while ((target = [targets nextObject]) != nil)
        {
          if ([target isKindOfClass: [PBXNativeTarget class]] &&
              [(PBXNativeTarget *)target productReference] == object &&
              [[target name] length])
            [roots addObject: [directory
                                 stringByAppendingPathComponent:
                                     [NSString
                                         stringWithFormat: @"build/%@/Products",
                                                          [target name]]]];
        }
      NSString *configuration = [[_project buildSystem] buildConfiguration];
      if ([configuration length])
        [roots
            addObject: [directory stringByAppendingPathComponent:
                                     [@"build" stringByAppendingPathComponent:
                                                   configuration]]];
      [roots addObject: [directory stringByAppendingPathComponent: @"build"]];
      [roots addObject: [directory stringByAppendingPathComponent: @"obj"]];
      [roots addObject: directory];
      NSEnumerator *enumerator = [roots objectEnumerator];
      NSString *root;
      while ((root = [enumerator nextObject]) != nil)
        {
          NSString *candidate = [root stringByAppendingPathComponent: path];
          if ([[NSFileManager defaultManager] fileExistsAtPath: candidate])
            return candidate;
        }
      return nil;
    }
  else
    {
      // SDK locations need a configured build context.
      return nil;
    }

  if ([path length] == 0)
    {
      return basePath;
    }
  return [[basePath stringByAppendingPathComponent: path]
      stringByStandardizingPath];
}

- (NSString *) resolvedFilePathForNavigatorItem:
    (YCodeProjectNavigatorItem *)item
{
  if (![item isFile] || [[[item representedObject] path] length] == 0)
    {
      return nil;
    }
  return [self resolvedPathForNavigatorItem: item];
}

- (void) updateThumbnailForItem: (YCodeProjectNavigatorItem *)item
{
  NSString *path = [self resolvedFilePathForNavigatorItem: item];
  NSString *extension = [[path pathExtension] lowercaseString];
  if ([extension isEqual: @"app"] &&
      [[NSFileManager defaultManager] fileExistsAtPath: path])
    {
      NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile: path];
      if (icon)
        [item setIcon: icon];
      return;
    }
  if (!path
      || (![[NSImage imageFileTypes] containsObject: extension]
          && ![[NSArray arrayWithObjects: @"png", @"jpg", @"jpeg", @"gif",
                                         @"tif", @"tiff", @"bmp", @"ico",
                                         @"icns", @"webp", nil]
              containsObject: extension]))
    return;
  NSImage *image = [[NSImage alloc] initWithContentsOfFile: path];
  NSSize size = [image size];
  if ([image isValid] && size.width > 0 && size.height > 0)
    {
      CGFloat scale = MIN (16 / size.width, 16 / size.height);
      NSSize thumbnailSize = NSMakeSize (MAX (1, size.width * scale),
                                         MAX (1, size.height * scale));
      NSImage *thumbnail = [[NSImage alloc] initWithSize: thumbnailSize];
      [thumbnail lockFocus];
      [image drawInRect: NSMakeRect (0, 0, thumbnailSize.width,
                                    thumbnailSize.height)
               fromRect: NSZeroRect
              operation: NSCompositeSourceOver
               fraction: 1];
      [thumbnail unlockFocus];
      // GNUstep image copies omit cached drawing representations. Keep a
      // concrete small bitmap so setIcon: preserves the rendered pixels.
      NSImage *bitmap =
          [[NSImage alloc] initWithData: [thumbnail TIFFRepresentation]];
      if (bitmap)
        [item setIcon: bitmap];
      RELEASE (bitmap);
      RELEASE (thumbnail);
    }
  RELEASE (image);
}

- (void) refreshApplicationIcons
{
  if ([_project isDirectoryProject])
    {
      // A successful build may have created a bundle absent from the old tree.
      [_project refreshDirectoryFiles];
      return;
    }
  NSEnumerator *items = [[_itemCache allValues] objectEnumerator];
  YCodeProjectNavigatorItem *item;
  while ((item = [items nextObject]) != nil)
    {
      if ([item isFile] &&
          [[[[[item representedObject] path] pathExtension] lowercaseString]
              isEqual: @"app"])
        {
          [item setRepresentedObject: [item representedObject]];
          [self updateThumbnailForItem: item];
        }
    }
  [_outlineView reloadData];
}

- (id) init
{
  self = [super init];
  if (self)
    {
      _rootItems = [[NSMutableArray alloc] init];
      _itemCache = [[NSMutableDictionary alloc] init];
      _thumbnailItems = [NSMutableSet new];
      [self setupContextMenu];
    }
  return self;
}

- (void) dealloc
{
  if (_outlineView)
    {
      if ([_outlineView dataSource] == self)
        {
          [_outlineView setDataSource: nil];
        }
      if ([_outlineView delegate] == self)
        {
          [_outlineView setDelegate: nil];
        }
      if ([_outlineView target] == self)
        {
          [_outlineView setTarget: nil];
        }
    }

  RELEASE (_project);
  RELEASE (_outlineView);
  RELEASE (_rootItems);
  RELEASE (_itemCache);
  RELEASE (_thumbnailItems);
  RELEASE (_contextMenu);
  [super dealloc];
}

#pragma mark - Project Association

- (YCodeProject *) project
{
  return _project;
}

- (void) setProject: (YCodeProject *)project
{
  ASSIGN (_project, project);
  [self projectDidChange];
}

#pragma mark - Outline View Association

- (NSOutlineView *) outlineView
{
  return _outlineView;
}

- (void) setOutlineView: (NSOutlineView *)outlineView
{
  if (_outlineView && _outlineView != outlineView)
    {
      if ([_outlineView dataSource] == self)
        {
          [_outlineView setDataSource: nil];
        }
      if ([_outlineView delegate] == self)
        {
          [_outlineView setDelegate: nil];
        }
      if ([_outlineView target] == self)
        {
          [_outlineView setTarget: nil];
        }
    }

  ASSIGN (_outlineView, outlineView);
  [_outlineView
      registerForDraggedTypes: [NSArray arrayWithObject: NSFilenamesPboardType]];
  NSTableColumn *column = [_outlineView outlineTableColumn];
  YCodeNavigatorCell *cell = [[YCodeNavigatorCell alloc] initTextCell: @""];
  // The outline view supplies disclosure triangles; the cell supplies the icon.
  [cell setEditable: NO];
  [cell setTextColor: [NSColor controlTextColor]];
  [cell setFont: [NSFont systemFontOfSize: [NSFont smallSystemFontSize]]];
  [column setDataCell: cell];
  RELEASE (cell);
  [_outlineView setRowHeight: MAX (20, [_outlineView rowHeight])];
  [_outlineView setDataSource: self];
  [_outlineView setDelegate: self];
  [_outlineView setTarget: self];
  [_outlineView setAction: @selector (outlineViewClick:)];
  [_outlineView setDoubleAction: @selector (outlineViewDoubleClick:)];
  // A newly attached outline has no expansion or selection state to restore.
  [_rootItems removeAllObjects];
  [self projectDidChange];
}

#pragma mark - Project Tree Management

- (void) projectDidChange
{
  BOOL restore = [_project isDirectoryProject] && [_rootItems count] > 0 &&
                 [_outlineView numberOfRows] > 0;
  NSMutableSet *expanded = [NSMutableSet set];
  NSMutableSet *selected = [NSMutableSet set];
  NSInteger row;
  if (restore)
    for (row = 0; row < [_outlineView numberOfRows]; row++)
      {
        YCodeProjectNavigatorItem *item = [_outlineView itemAtRow: row];
        NSString *resolved = [self resolvedPathForNavigatorItem: item];
        NSString *path
            = resolved
                  ? [NSString stringWithFormat: @"%ld:%@",
                                               (long)[item itemType], resolved]
                  : nil;
        if (!path)
          continue;
        if ([_outlineView isItemExpanded: item])
          [expanded addObject: path];
        if ([_outlineView isRowSelected: row])
          [selected addObject: path];
      }
  [self reloadProjectTree];
  if (_outlineView)
    {
      [_outlineView reloadData];
      if (restore)
        {
          NSMutableIndexSet *selection = [NSMutableIndexSet indexSet];
          // Expanding a row exposes its children for the following iterations.
          for (row = 0; row < [_outlineView numberOfRows]; row++)
            {
              YCodeProjectNavigatorItem *item = [_outlineView itemAtRow: row];
              NSString *resolved = [self resolvedPathForNavigatorItem: item];
              NSString *path
                  = resolved
                        ? [NSString stringWithFormat: @"%ld:%@",
                                                     (long)[item itemType],
                                                     resolved]
                        : nil;
              if (path && [expanded containsObject: path])
                [_outlineView expandItem: item];
              if (path && [selected containsObject: path])
                [selection addIndex: row];
            }
          [_outlineView selectRowIndexes: selection byExtendingSelection: NO];
        }
      else if ([_rootItems count] > 0)
        {
          [_outlineView expandItem: [_rootItems objectAtIndex: 0]];
          YCodeProjectNavigatorItem *mainItem =
              [self itemForObject: [[_project project] mainGroup]];
          if (mainItem)
            [_outlineView expandItem: mainItem
                      expandChildren: [_project isProjectCenterProject]];
        }
    }
}

- (void) reloadProjectTree
{
  _previousItems = [_itemCache copy];
  [_thumbnailItems removeAllObjects];
  [_rootItems removeAllObjects];
  [_itemCache removeAllObjects];

  if (_project && [_project project])
    {
      PBXProject *project = [_project project];

      // Create project root item
      YCodeProjectNavigatorItem *projectItem =
          [[YCodeProjectNavigatorItem alloc]
              initWithRepresentedObject: project
                                   type: YCodeNavigatorItemTypeProject];
      [_rootItems addObject: projectItem];
      [_itemCache setObject: projectItem
                     forKey: [NSValue valueWithPointer: project]];

      // Add main group
      PBXGroup *mainGroup = [project respondsToSelector: @selector (mainGroup)]
                                ? [project mainGroup]
                                : nil;
      if (mainGroup)
        {
          [self addGroupItem: mainGroup toParent: projectItem];
        }

      // Add targets
      NSArray *targets = [project respondsToSelector: @selector (targets)]
                             ? [project targets]
                             : nil;
      if (targets && [targets count] > 0)
        {
          // Create a targets group
          YCodeProjectNavigatorItem *targetsGroupItem =
              [[YCodeProjectNavigatorItem alloc]
                  initWithRepresentedObject: nil
                                       type: YCodeNavigatorItemTypeGroup];
          [targetsGroupItem setDisplayName: @"Targets"];
          [projectItem addChild: targetsGroupItem];

          NSEnumerator *targetEnum = [targets objectEnumerator];
          PBXTarget *target;
          while ((target = [targetEnum nextObject]) != nil)
            {
              YCodeProjectNavigatorItem *targetItem =
                  [[YCodeProjectNavigatorItem alloc]
                      initWithRepresentedObject: target
                                           type: YCodeNavigatorItemTypeTarget];
              [targetsGroupItem addChild: targetItem];
              [_itemCache setObject: targetItem
                             forKey: [NSValue valueWithPointer: target]];
            }
        }

      RELEASE (projectItem);
    }
  RELEASE (_previousItems);
  _previousItems = nil;
}

- (void) addGroupItem: (PBXGroup *)group
            toParent: (YCodeProjectNavigatorItem *)parentItem
{
  if (!group || !parentItem)
    {
      return;
    }

  YCodeProjectNavigatorItem *groupItem = [[YCodeProjectNavigatorItem alloc]
      initWithRepresentedObject: group
                           type: YCodeNavigatorItemTypeGroup];
  [parentItem addChild: groupItem];
  [_itemCache setObject: groupItem forKey: [NSValue valueWithPointer: group]];

  // Display groups first without changing the project's stored child order.
  if (![[group name] length] && [[group path] length])
    [groupItem setDisplayName: [[group path] lastPathComponent]];
  NSArray *children = [_project
      navigatorChildrenForGroup: group
                         atPath: [self resolvedPathForNavigatorItem: groupItem]];
  NSEnumerator *childEnum = [children objectEnumerator];
  id child;

  while ((child = [childEnum nextObject]) != nil)
    {
      if ([child isKindOfClass: [PBXGroup class]])
        {
          [self addGroupItem: child toParent: groupItem];
        }
    }
  childEnum = [children objectEnumerator];
  while ((child = [childEnum nextObject]) != nil)
    {
      if ([child isKindOfClass: [PBXFileReference class]])
        {
          YCodeProjectNavigatorItem *fileItem = [[_previousItems
              objectForKey: [NSValue valueWithPointer: child]] retain];
          if (!fileItem)
            fileItem = [[YCodeProjectNavigatorItem alloc]
                initWithRepresentedObject: child
                                     type: YCodeNavigatorItemTypeFile];
          [groupItem addChild: fileItem];
          [_itemCache setObject: fileItem
                         forKey: [NSValue valueWithPointer: child]];
          RELEASE (fileItem);
        }
    }

  RELEASE (groupItem);
}

- (NSArray *) rootItems
{
  return _rootItems;
}

#pragma mark - Item Management

- (YCodeProjectNavigatorItem *) itemForObject: (id)object
{
  return [_itemCache objectForKey: [NSValue valueWithPointer: object]];
}

- (void) expandItem: (YCodeProjectNavigatorItem *)item
{
  if (_outlineView && item)
    {
      [item setExpanded: YES];
      [_outlineView expandItem: item];
    }
}

- (void) selectItem: (YCodeProjectNavigatorItem *)item
{
  if (_outlineView && item)
    {
      NSInteger row = [_outlineView rowForItem: item];
      if (row >= 0)
        {
          [_outlineView selectRowIndexes: [NSIndexSet indexSetWithIndex: row]
                    byExtendingSelection: NO];
        }
    }
}

#pragma mark - NSOutlineViewDataSource

- (NSInteger) outlineView: (NSOutlineView *)outlineView
    numberOfChildrenOfItem: (id)item
{
  if (item == nil)
    {
      return [_rootItems count];
    }

  if ([item isKindOfClass: [YCodeProjectNavigatorItem class]])
    {
      YCodeProjectNavigatorItem *navItem = (YCodeProjectNavigatorItem *)item;
      return [[navItem children] count];
    }

  return 0;
}

- (id) outlineView: (NSOutlineView *)outlineView
            child: (NSInteger)index
           ofItem: (id)item
{
  if (item == nil)
    {
      if (index < [_rootItems count])
        {
          return [_rootItems objectAtIndex: index];
        }
    }

  if ([item isKindOfClass: [YCodeProjectNavigatorItem class]])
    {
      YCodeProjectNavigatorItem *navItem = (YCodeProjectNavigatorItem *)item;
      NSArray *children = [navItem children];
      if (index < [children count])
        {
          return [children objectAtIndex: index];
        }
    }

  return nil;
}

- (BOOL) outlineView: (NSOutlineView *)outlineView isItemExpandable: (id)item
{
  if ([item isKindOfClass: [YCodeProjectNavigatorItem class]])
    {
      YCodeProjectNavigatorItem *navItem = (YCodeProjectNavigatorItem *)item;
      return ![navItem isLeaf] && [[navItem children] count] > 0;
    }
  return NO;
}

- (id) outlineView: (NSOutlineView *)outlineView
    objectValueForTableColumn: (NSTableColumn *)tableColumn
                       byItem: (id)item
{
  if ([item isKindOfClass: [YCodeProjectNavigatorItem class]])
    {
      YCodeProjectNavigatorItem *navItem = (YCodeProjectNavigatorItem *)item;

      if ([[tableColumn identifier] isEqualToString: @"name"])
        {
          return [navItem displayName];
        }
    }

  return @"";
}

#pragma mark - NSOutlineViewDelegate

- (void) outlineView: (NSOutlineView *)outlineView
    willDisplayCell: (id)cell
     forTableColumn: (NSTableColumn *)tableColumn
               item: (id)item
{
  if ([item isKindOfClass: [YCodeProjectNavigatorItem class]] &&
      [[tableColumn identifier] isEqualToString: @"name"])
    {
      YCodeProjectNavigatorItem *navItem = (YCodeProjectNavigatorItem *)item;

      if ([cell respondsToSelector: @selector (setImage:)])
        {
          NSValue *identity = [NSValue valueWithPointer: navItem];
          if ([navItem isFile] && ![_thumbnailItems containsObject: identity])
            {
              [self updateThumbnailForItem: navItem];
              [_thumbnailItems addObject: identity];
            }
          [cell setImage: [navItem icon]];
        }
    }
}

- (BOOL) outlineView: (NSOutlineView *)outlineView shouldSelectItem: (id)item
{
  return YES;
}

- (void) openNavigatorFile: (NSString *)filePath
{
  NSString *extension = [filePath pathExtension];
  if ([_project isWorkspace]
      || ([_project isProjectCenterProject]
          && ([extension isEqual: @"subproj"] ||
              [extension isEqual: @"pcproj"])))
    {
      NSError *error = nil;
      if (![[NSDocumentController sharedDocumentController]
              openDocumentWithContentsOfURL: [NSURL fileURLWithPath: filePath]
                                    display: YES
                                      error: &error]
          && error)
        [[NSAlert alertWithError: error] runModal];
      return;
    }
  if (![[NSWorkspace sharedWorkspace] openFile: filePath])
    {
      NSRunAlertPanel (
          @"Unable to Open File",
          @"The default application could not open %@. Check the file's application association and that the file is accessible.",
          @"OK", nil, nil, filePath);
    }
}

- (void) outlineViewSelectionDidChange: (NSNotification *)notification
{
  NSInteger selectedRow = [_outlineView selectedRow];
  if (selectedRow >= 0)
    {
      id selectedItem = [_outlineView itemAtRow: selectedRow];
      if ([selectedItem isKindOfClass: [YCodeProjectNavigatorItem class]])
        {
          YCodeProjectNavigatorItem *navItem
              = (YCodeProjectNavigatorItem *)selectedItem;

          if ([navItem isFile])
            {
              // Single-click previews supported models internally; double-click
              // continues to open the workspace's associated application.
              NSString *filePath =
                  [self resolvedFilePathForNavigatorItem: navItem];
              NSArray *interfaceTypes =
                  [NSArray arrayWithObjects: @"nix", @"storyboard", @"gmodel",
                                            @"cib", nil];
              if ([_project isWorkspace])
                return;
              if ([_project isProjectCenterProject]
                  && ([[filePath pathExtension] isEqual: @"subproj"] ||
                      [[filePath pathExtension] isEqual: @"pcproj"]))
                return;
              if (filePath
                  && ![interfaceTypes containsObject: [[filePath pathExtension]
                                                         lowercaseString]])
                {
                  [[_project editorController] openFile: filePath];
                }
            }
        }
    }
}

- (void) outlineViewClick: (id)sender
{
  // A mouse click must also reopen the selected file after its tab was closed.
  // Keep the notification path for keyboard and programmatic selection changes.
  if (sender == _outlineView)
    [self outlineViewSelectionDidChange: nil];
}

- (void) outlineViewDoubleClick: (id)sender
{
  NSInteger clickedRow = [_outlineView clickedRow];
  if (clickedRow >= 0)
    {
      id clickedItem = [_outlineView itemAtRow: clickedRow];
      if ([clickedItem isKindOfClass: [YCodeProjectNavigatorItem class]])
        {
          YCodeProjectNavigatorItem *navItem
              = (YCodeProjectNavigatorItem *)clickedItem;

          if ([navItem isFile])
            {
              NSString *filePath =
                  [self resolvedFilePathForNavigatorItem: navItem];
              if (filePath)
                {
                  [self openNavigatorFile: filePath];
                }
            }
          else if (![navItem isLeaf])
            {
              // Toggle expansion
              if ([navItem isExpanded])
                {
                  [_outlineView collapseItem: navItem];
                  [navItem setExpanded: NO];
                }
              else
                {
                  [_outlineView expandItem: navItem];
                  [navItem setExpanded: YES];
                }
            }
        }
    }
}

#pragma mark - Context Menu

- (NSMenu *) contextMenu
{
  return _contextMenu;
}

- (void) setupContextMenu
{
  _contextMenu = [[NSMenu alloc] initWithTitle: @"Navigator Context Menu"];

  NSMenuItem *refresh = AUTORELEASE ([[NSMenuItem alloc]
      initWithTitle: @"Refresh Folder"
             action: @selector (refreshFolder:)
      keyEquivalent: @""]);
  [refresh setTarget: self];
  [_contextMenu addItem: refresh];
  NSMenuItem *addFileItem =
      [[NSMenuItem alloc] initWithTitle: @"Add File..."
                                 action: @selector (addFile:)
                          keyEquivalent: @""];
  [addFileItem setTarget: self];
  [_contextMenu addItem: addFileItem];
  RELEASE (addFileItem);

  NSMenuItem *addGroupItem =
      [[NSMenuItem alloc] initWithTitle: @"Add Group..."
                                 action: @selector (addGroup:)
                          keyEquivalent: @""];
  [addGroupItem setTarget: self];
  [_contextMenu addItem: addGroupItem];
  RELEASE (addGroupItem);

  [_contextMenu addItem: [NSMenuItem separatorItem]];

  NSMenuItem *deleteItem =
      [[NSMenuItem alloc] initWithTitle: @"Remove from Project..."
                                 action: @selector (deleteItem:)
                          keyEquivalent: @""];
  [deleteItem setTarget: self];
  [_contextMenu addItem: deleteItem];
  RELEASE (deleteItem);

  NSMenuItem *renameItem =
      [[NSMenuItem alloc] initWithTitle: @"Rename..."
                                 action: @selector (renameItem:)
                          keyEquivalent: @""];
  [renameItem setTarget: self];
  [_contextMenu addItem: renameItem];
  RELEASE (renameItem);
}

#pragma mark - File Operations

- (IBAction) addFile: (id)sender
{
  NSOpenPanel *openPanel = [NSOpenPanel openPanel];
  [openPanel setCanChooseFiles: YES];
  [openPanel setCanChooseDirectories: [_project isProjectCenterProject]];
  [openPanel setAllowsMultipleSelection: YES];

  if ([openPanel runModal] == NSModalResponseOK)
    {
      NSArray *urls = [openPanel URLs];
      NSMutableArray *filePaths = [NSMutableArray array];

      NSEnumerator *urlEnum = [urls objectEnumerator];
      NSURL *url;
      while ((url = [urlEnum nextObject]) != nil)
        {
          [filePaths addObject: [url path]];
        }

      [_project addFilesToProject: filePaths];
    }
}

- (IBAction) addGroup: (id)sender
{
  // Show alert for group name
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText: @"Create New Group"];
  [alert setInformativeText: @"Enter the name for the new group:"];
  [alert addButtonWithTitle: @"Create"];
  [alert addButtonWithTitle: @"Cancel"];

  NSTextField *input =
      [[NSTextField alloc] initWithFrame: NSMakeRect (0, 0, 200, 24)];
  if ([alert respondsToSelector: @selector (setAccessoryView:)])
    {
      [alert performSelector: @selector (setAccessoryView:) withObject: input];
    }

  if ([alert runModal] == NSAlertFirstButtonReturn)
    {
      NSString *groupName = [input stringValue];
      if (groupName && [groupName length] > 0)
        {
          [_project addGroupToProject: groupName];
        }
    }

  RELEASE (alert);
  RELEASE (input);
}

- (YCodeProjectNavigatorItem *) removalItemForSender: (id)sender
{
  NSInteger row = -1;
  if ([sender isKindOfClass: [NSMenuItem class]] &&
      [sender menu] == _contextMenu)
    row = [_outlineView clickedRow];
  if (row < 0)
    row = [_outlineView selectedRow];
  return row >= 0 ? [_outlineView itemAtRow: row] : nil;
}

- (BOOL) isFilesystemItem: (YCodeProjectNavigatorItem *)item
{
  if ([_project isDirectoryProject])
    return YES;
  YCodeProjectNavigatorItem *parent = [item parent];
  while (parent)
    {
      if ([[parent representedObject]
              isKindOfClass: [PBXFileSystemSynchronizedRootGroup class]])
        return YES;
      parent = [parent parent];
    }
  return NO;
}

- (BOOL) canRemoveItem: (YCodeProjectNavigatorItem *)item
{
  id object = [item representedObject];
  if (!object || (![item isFile] && ![item isGroup]))
    return NO;
  YCodeProjectNavigatorItem *ancestor = item;
  while (ancestor)
    {
      if ([ancestor representedObject] == [[_project project] productRefGroup])
        return NO;
      ancestor = [ancestor parent];
    }
  return object != [[_project project] mainGroup];
}

/* A pathless logical group resolves to its parent directory, which must never
   become the target of a Trash operation. Protect ancestors of the project too. */
- (NSString *) trashPathForItem: (YCodeProjectNavigatorItem *)item
{
  if (![[item representedObject] path]
      || ![[[item representedObject] path] length])
    return nil;
  NSString *path = [self resolvedPathForNavigatorItem: item];
  if (![path length]
      || ![[NSFileManager defaultManager] fileExistsAtPath: path])
    return nil;
  NSString *resolved = [path stringByResolvingSymlinksInPath];
  NSString *root =
      [[_project projectDirectoryPath] stringByResolvingSymlinksInPath];
  if ([resolved isEqual: @"/"] || [root isEqual: resolved] ||
      [root hasPrefix: [resolved stringByAppendingString: @"/"]])
    return nil;
  return path;
}

/* GNUstep delegates recycling to a workspace application, which may not be
   running on a freedesktop desktop. GIO supplies that desktop's trash service. */
- (NSString *) gioTrashExecutable
{
  NSArray *directories = [[[[NSProcessInfo processInfo] environment]
      objectForKey: @"PATH"] componentsSeparatedByString: @":"];
  NSEnumerator *enumerator = [directories objectEnumerator];
  NSString *directory;
  while ((directory = [enumerator nextObject]) != nil)
    {
      if (![directory isAbsolutePath])
        continue;
      NSString *candidate = [directory stringByAppendingPathComponent: @"gio"];
      if ([[NSFileManager defaultManager] isExecutableFileAtPath: candidate])
        return candidate;
    }
  return nil;
}

- (BOOL) movePathToDesktopTrash: (NSString *)path error: (NSString **)error
{
  NSString *executable = [self gioTrashExecutable];
  if (!executable)
    {
      if (error)
        *error
            = @"No trash service is available. Start a GNUstep workspace application or install gio and make it available on PATH.";
      return NO;
    }
  NSTask *task = AUTORELEASE ([[NSTask alloc] init]);
  NSPipe *output = [NSPipe pipe];
  [task setLaunchPath: executable];
  [task setArguments: [NSArray arrayWithObjects: @"trash", @"--", path, nil]];
  [task setStandardOutput: output];
  [task setStandardError: output];
  NS_DURING
  {
    [task launch];
    NSData *data = [[output fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    if ([task terminationStatus] == 0)
      NS_VALRETURN (YES);
    if (error)
      {
        NSString *message = AUTORELEASE ([[NSString alloc]
            initWithData: data
                encoding: NSUTF8StringEncoding]);
        *error =
            [message length] ? message : @"The desktop trash service failed.";
      }
  }
  NS_HANDLER
  {
    if (error)
      *error = [localException reason];
  }
  NS_ENDHANDLER
  return NO;
}

- (IBAction) deleteItem: (id)sender
{
  YCodeProjectNavigatorItem *item = [self removalItemForSender: sender];
  if (![self canRemoveItem: item])
    return;
  BOOL filesystem = [self isFilesystemItem: item];
  NSString *path = [self trashPathForItem: item];
  if (filesystem && !path)
    return;
  /* Keep the item alive across the modal loop and navigator refresh. */
  RETAIN (item);
  NSAlert *alert = AUTORELEASE ([[NSAlert alloc] init]);
  [alert setMessageText: [NSString stringWithFormat: @"Remove “%@”?",
                                                   [item displayName]]];
  [alert
      setInformativeText:
          path
              ? [NSString
                    stringWithFormat:
                        @"%@Move to Trash moves this path and its entire contents, including files not shown in the navigator:\n\n%@",
                        filesystem
                            ? @""
                            : @"Remove from Project keeps all files on disk. Descendant project references will be removed.\n\n",
                        path]
              : @"Remove this item and its descendant project references. Files on disk will be kept."];
  [alert addButtonWithTitle: filesystem ? @"Cancel" : @"Remove from Project"];
  [alert addButtonWithTitle: filesystem ? @"Move to Trash" : @"Cancel"];
  if (!filesystem && path)
    [alert addButtonWithTitle: @"Move to Trash"];
  NSInteger result = [alert runModal];
  BOOL trash = filesystem ? result == NSAlertSecondButtonReturn
                          : path && result == NSAlertThirdButtonReturn;
  if (trash)
    {
      NSInteger tag = 0;
      NSString *trashError = @"The workspace could not recycle this item.";
      BOOL recycled = [[NSWorkspace sharedWorkspace]
          performFileOperation: NSWorkspaceRecycleOperation
                        source: [path stringByDeletingLastPathComponent]
                   destination: @""
                         files: [NSArray
                                   arrayWithObject: [path lastPathComponent]]
                           tag: &tag];
#if defined(GNUSTEP) && !defined(_WIN32)
      if (!recycled)
        recycled = [self movePathToDesktopTrash: path error: &trashError];
#endif
      if (!recycled)
        {
          NSAlert *failure = AUTORELEASE ([[NSAlert alloc] init]);
          [failure setMessageText: @"Could not move the item to Trash"];
          [failure
              setInformativeText: [NSString stringWithFormat: @"%@\n\n%@", path,
                                                            trashError]];
          [failure runModal];
          RELEASE (item);
          return;
        }
    }
  if (trash || (!filesystem && result == NSAlertFirstButtonReturn))
    {
      if (filesystem)
        {
          [_project refreshDirectoryFiles];
          [self projectDidChange];
        }
      else if ([item isGroup])
        [_project removeGroupFromProject: [item representedObject]];
      else
        [_project removeFileReferenceFromProject: [item representedObject]];
    }
  RELEASE (item);
}

- (IBAction) refreshFolder: (id)sender
{
  [_project refreshDirectoryFiles];
}

- (BOOL) validateMenuItem: (NSMenuItem *)item
{
  if ([_project isProjectCenterProject]
      && sel_isEqual ([item action], @selector (addGroup:)))
    return NO;
  if (sel_isEqual ([item action], @selector (refreshFolder:)))
    return [_project isDirectoryProject];
  if ([_project isDirectoryProject]
      && sel_isEqual ([item action], @selector (addFile:)))
    return NO;
  if (sel_isEqual ([item action], @selector (deleteItem:)))
    {
      YCodeProjectNavigatorItem *selected = [self removalItemForSender: item];
      BOOL filesystem = [self isFilesystemItem: selected];
      [item setTitle: filesystem ? @"Move to Trash..."
                                : @"Remove from Project..."];
      return [self canRemoveItem: selected]
             && (!filesystem || [self trashPathForItem: selected] != nil);
    }
  return _project != nil;
}

- (IBAction) renameItem: (id)sender
{
  NSInteger selectedRow = [_outlineView selectedRow];
  if (selectedRow >= 0)
    {
      id selectedItem = [_outlineView itemAtRow: selectedRow];
      if ([selectedItem isKindOfClass: [YCodeProjectNavigatorItem class]])
        {
          // Implement rename logic
          NSLog (@"Rename item: %@", selectedItem);
        }
    }
}

#pragma mark - NSOutlineViewDataSource Protocol Stubs

- (BOOL) outlineView: (NSOutlineView *)outlineView
         acceptDrop: (id<NSDraggingInfo>)info
               item: (id)item
         childIndex: (NSInteger)index
{
  NSArray *paths =
      [[info draggingPasteboard] propertyListForType: NSFilenamesPboardType];
  if (![paths isKindOfClass: [NSArray class]] || [_project isDirectoryProject])
    return NO;
  [_project addFilesToProject: paths];
  return YES;
}

- (id) outlineView: (NSOutlineView *)outlineView
    itemForPersistentObject: (id)object
{
  return nil; // TODO: Implement persistence support
}

- (id) outlineView: (NSOutlineView *)outlineView persistentObjectForItem: (id)item
{
  return nil; // TODO: Implement persistence support
}

- (void) outlineView: (NSOutlineView *)outlineView
     setObjectValue: (id)object
     forTableColumn: (NSTableColumn *)tableColumn
             byItem: (id)item
{
  // TODO: Implement editing support
}

- (NSDragOperation) outlineView: (NSOutlineView *)outlineView
                  validateDrop: (id<NSDraggingInfo>)info
                  proposedItem: (id)item
            proposedChildIndex: (NSInteger)index
{
  if ([_project isDirectoryProject] || [info draggingSource] == outlineView)
    return NSDragOperationNone;
  NSArray *paths =
      [[info draggingPasteboard] propertyListForType: NSFilenamesPboardType];
  if (![paths isKindOfClass: [NSArray class]] || ![paths count])
    return NSDragOperationNone;
  NSEnumerator *en = [paths objectEnumerator];
  NSString *path;
  while ((path = [en nextObject]))
    {
      BOOL directory = NO;
      if (![path isKindOfClass: [NSString class]]
          || ![[NSFileManager defaultManager] fileExistsAtPath: path
                                                   isDirectory: &directory]
          || directory)
        return NSDragOperationNone;
    }
  [outlineView setDropItem: nil dropChildIndex: NSOutlineViewDropOnItemIndex];
  return NSDragOperationCopy;
}

- (BOOL) outlineView: (NSOutlineView *)outlineView
         writeItems: (NSArray *)items
       toPasteboard: (NSPasteboard *)pasteboard
{
  NSMutableArray *paths = [NSMutableArray array];
  NSEnumerator *en = [items objectEnumerator];
  id item;
  while ((item = [en nextObject]))
    {
      NSString *path = [self resolvedFilePathForNavigatorItem: item];
      if (path)
        [paths addObject: path];
    }
  if (![paths count])
    return NO;
  [pasteboard declareTypes: [NSArray arrayWithObject: NSFilenamesPboardType]
                     owner: nil];
  return [pasteboard setPropertyList: paths forType: NSFilenamesPboardType];
}

- (void) outlineView: (NSOutlineView *)outlineView
    sortDescriptorsDidChange: (NSArray *)oldDescriptors
{
  // TODO: Implement sorting support
}

- (NSArray *) outlineView: (NSOutlineView *)outlineView
    namesOfPromisedFilesDroppedAtDestination: (NSURL *)dropDestination
                             forDraggedItems: (NSArray *)items
{
  return nil; // TODO: Implement promised files support
}

#pragma mark - NSOutlineViewDelegate Protocol Stubs

- (void) outlineViewColumnDidMove: (NSNotification *)notification
{
}

- (void) outlineViewColumnDidResize: (NSNotification *)notification
{
}

- (void) outlineViewItemDidCollapse: (NSNotification *)notification
{
}

- (void) outlineViewItemDidExpand: (NSNotification *)notification
{
}

- (void) outlineViewItemWillCollapse: (NSNotification *)notification
{
}

- (void) outlineViewItemWillExpand: (NSNotification *)notification
{
}

- (void) outlineViewSelectionIsChanging: (NSNotification *)notification
{
}

- (BOOL) outlineView: (NSOutlineView *)outlineView shouldCollapseItem: (id)item
{
  return YES;
}

- (BOOL) outlineView: (NSOutlineView *)outlineView
    shouldEditTableColumn: (NSTableColumn *)tableColumn
                     item: (id)item
{
  return NO;
}

- (BOOL) outlineView: (NSOutlineView *)outlineView shouldExpandItem: (id)item
{
  return YES;
}

- (BOOL) outlineView: (NSOutlineView *)outlineView
    shouldSelectTableColumn: (NSTableColumn *)tableColumn
{
  return YES;
}

- (NSCell *) outlineView: (NSOutlineView *)outlineView
    dataCellForTableColumn: (NSTableColumn *)tableColumn
                      item: (id)item
{
  return nil;
}

- (CGFloat) outlineView: (NSOutlineView *)outlineView heightOfRowByItem: (id)item
{
  return [outlineView rowHeight];
}

- (CGFloat) outlineView: (NSOutlineView *)outlineView
    sizeToFitWidthOfColumn: (NSInteger)column
{
  return 0;
}

- (void) outlineView: (NSOutlineView *)outlineView
    willDisplayOutlineCell: (id)cell
            forTableColumn: (NSTableColumn *)tableColumn
                      item: (id)item
{
}

- (BOOL) selectionShouldChangeInOutlineView: (NSOutlineView *)outlineView
{
  return YES;
}

- (void) outlineView: (NSOutlineView *)outlineView
    didClickTableColumn: (NSTableColumn *)tableColumn
{
}

#ifdef GNUSTEP
#if OS_API_VERSION(MAC_OS_X_VERSION_10_7, GS_API_LATEST)
/* GNUstep requires these delegate methods even for cell-based outlines. */
- (NSView *) outlineView: (NSOutlineView *)outlineView
     viewForTableColumn: (NSTableColumn *)tableColumn
                   item: (id)item
{
  return nil;
}

- (NSTableRowView *) outlineView: (NSOutlineView *)outlineView
                 rowViewForItem: (id)item
{
  return nil;
}

- (void) outlineView: (NSOutlineView *)outlineView
      didAddRowView: (NSTableRowView *)rowView
             forRow: (NSInteger)rowIndex
{
}

- (void) outlineView: (NSOutlineView *)outlineView
    didRemoveRowView: (NSTableRowView *)rowView
              forRow: (NSInteger)rowIndex
{
}

#endif
#endif

@end
