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

#import "YCodeProjectNavigatorItem.h"
#import "YCodeEditorDocument.h"
#import "YCodeControlIcons.h"
#import <XCode/PBXFileReference.h>
#import <XCode/PBXGroup.h>

static NSImage *
YCodeProjectCenterIcon (NSString *name)
{
  static NSMutableDictionary *icons = nil;
  if (!icons)
    icons = [NSMutableDictionary new];
  NSImage *image = [icons objectForKey: name];
  if (!image)
    {
      NSString *path =
          [[NSBundle mainBundle] pathForResource: name
                                          ofType: @"tiff"
                                     inDirectory: @"ProjectCenterIcons"];
      image = path
                  ? AUTORELEASE ([[NSImage alloc] initWithContentsOfFile: path])
                  : nil;
      if (image)
        [icons setObject: image forKey: name];
    }
  return image;
}

@implementation YCodeProjectNavigatorItem

- (id) initWithRepresentedObject: (id)object type: (YCodeNavigatorItemType)type
{
  self = [super init];
  if (self)
    {
      _representedObject = [object retain];
      _itemType = type;
      _children = [[NSMutableArray alloc] init];
      _childIdentities = [NSMutableSet new];
      _isExpanded = NO;
      _isLeaf = (type == YCodeNavigatorItemTypeFile);

      [self updateDisplayProperties];
    }
  return self;
}

- (void) dealloc
{
  RELEASE (_representedObject);
  RELEASE (_children);
  RELEASE (_childIdentities);
  RELEASE (_displayName);
  RELEASE (_icon);
  [super dealloc];
}

- (void) updateDisplayProperties
{
  switch (_itemType)
    {
    case YCodeNavigatorItemTypeProject:
      if ([_representedObject respondsToSelector: @selector (name)])
        {
          [self setDisplayName: [_representedObject name]];
        }
      else
        {
          [self setDisplayName: @"Project"];
        }
      [self setIcon: YCodeProjectCenterIcon (@"FileProject")];
      break;

    case YCodeNavigatorItemTypeGroup:
      if ([_representedObject respondsToSelector: @selector (name)])
        {
          NSString *groupName = [_representedObject name];
          [self setDisplayName: groupName ? groupName : @"Group"];
        }
      else
        {
          [self setDisplayName: @"Group"];
        }
      [self setIcon: [[NSWorkspace sharedWorkspace]
                        iconForFileType: NSFileTypeForHFSTypeCode ('fldr')]];
      break;

    case YCodeNavigatorItemTypeFile:
      if ([_representedObject respondsToSelector: @selector (path)])
        {
          NSString *path = [_representedObject path];
          NSString *filename = [path lastPathComponent];
          NSImage *icon = nil;
          [self setDisplayName: filename];
          if ([filename isEqualToString: @"COPYING.LIB"] ||
              [filename isEqualToString: @"LICENSE"])
            icon = YCodeProjectCenterIcon (@"FileLicense");
          else if ([filename isEqualToString: @"GNUmakefile"] ||
                   [filename isEqualToString: @"GNUmakefile.preamble"] ||
                   [filename isEqualToString: @"GNUmakefile.postamble"])
            icon = YCodeProjectCenterIcon (@"FileGNUmakefile");
          else if ([filename isEqualToString: @"Version"])
            icon = YCodeProjectCenterIcon (@"FileVersion");
          else if ([filename isEqualToString: @"ChangeLog"])
            icon = YCodeProjectCenterIcon (@"FileChangeLog");
          if (!icon)
            icon = [self iconForFileExtension: [path pathExtension]];
          [self setIcon: icon];
        }
      else
        {
          [self setDisplayName: @"File"];
          [self setIcon: [self iconForFileExtension: @""]];
        }
      break;

    case YCodeNavigatorItemTypeTarget:
      if ([_representedObject respondsToSelector: @selector (name)])
        {
          [self setDisplayName: [_representedObject name]];
        }
      else
        {
          [self setDisplayName: @"Target"];
        }
      [self setIcon: [NSImage imageNamed: @"target"]];
      break;

    case YCodeNavigatorItemTypeBuildPhase:
      [self setDisplayName: @"Build Phase"];
      [self setIcon: [NSImage imageNamed: @"buildphase"]];
      break;
    }
}

- (NSImage *) iconForFileExtension: (NSString *)extension
{
  NSString *ext = [extension lowercaseString];
  if ([YCodeEditorDocument
          isSoundFilePath: [@"sound." stringByAppendingString: ext ?: @""]])
    return YCodeControlIcon (@"sound", 16);
  NSString *name = nil;
  if ([ext isEqualToString: @"m"])
    name = @"FileM";
  else if ([ext isEqualToString: @"mm"])
    name = @"FileMM";
  else if ([[NSArray arrayWithObjects: @"h", @"hh", @"hpp", @"hxx", @"h++", nil]
               containsObject: ext])
    name = @"FileH";
  else if ([[NSArray arrayWithObjects: @"c", @"cc", @"cp", @"cpp", @"cxx",
                                      @"c++", nil] containsObject: ext])
    name = @"FileC";
  else if ([ext isEqualToString: @"pch"])
    name = @"FilePCH";
  else if ([ext isEqualToString: @"gsdoc"])
    name = @"FileGSDoc";
  else if ([ext isEqualToString: @"entitlements"])
    name = @"FileEntitlements";
  else if ([ext isEqualToString: @"xcasset"] ||
           [ext isEqualToString: @"xcassets"])
    name = @"FileAssetCatalog";
  else if ([ext isEqualToString: @"plist"])
    name = @"FilePlist";
  else if ([ext isEqualToString: @"strings"])
    name = @"FileStrings";
  else if ([ext isEqualToString: @"swift"])
    name = @"FileSwift";
  else if ([ext isEqualToString: @"rs"])
    name = @"FileRust";
  else if ([[NSArray arrayWithObjects: @"rb", @"rake", @"gemspec", @"ru", nil]
               containsObject: ext])
    name = @"FileRuby";
  else if ([ext isEqualToString: @"java"])
    name = @"FileJava";
  NSImage *image = name ? YCodeProjectCenterIcon (name) : nil;
  if (!image)
    image = [[NSWorkspace sharedWorkspace] iconForFileType: ext ? ext : @""];
  if (!image)
    image = [[NSWorkspace sharedWorkspace] iconForFileType: @"unknown"];
  return image;
}

#pragma mark - Accessors

- (id) representedObject
{
  return _representedObject;
}

- (void) setRepresentedObject: (id)object
{
  ASSIGN (_representedObject, object);
  [self updateDisplayProperties];
}

- (YCodeNavigatorItemType) itemType
{
  return _itemType;
}

- (void) setItemType: (YCodeNavigatorItemType)type
{
  _itemType = type;
  _isLeaf = (type == YCodeNavigatorItemTypeFile);
  [self updateDisplayProperties];
}

- (NSString *) displayName
{
  return _displayName;
}

- (void) setDisplayName: (NSString *)name
{
  ASSIGN (_displayName, name);
}

- (NSImage *) icon
{
  return _icon;
}

- (void) setIcon: (NSImage *)icon
{
  // Workspace images are shared; resize only our own copy.
  NSImage *smallIcon = [icon copy];
  NSSize size = [smallIcon size];
  if (size.width > 0 && size.height > 0)
    {
      CGFloat scale = MIN (16 / size.width, 16 / size.height);
      [smallIcon setSize: NSMakeSize (size.width * scale, size.height * scale)];
    }
  RELEASE (_icon);
  _icon = smallIcon;
}

#pragma mark - Tree Structure

- (NSArray *) children
{
  return _children;
}

- (void) addChild: (YCodeProjectNavigatorItem *)child
{
  NSValue *identity = [NSValue valueWithPointer: child];
  if (child && ![_childIdentities containsObject: identity])
    {
      [_children addObject: child];
      [_childIdentities addObject: identity];
      [child setParent: self];
    }
}

- (void) removeChild: (YCodeProjectNavigatorItem *)child
{
  if ([_children containsObject: child])
    {
      [child setParent: nil];
      [_childIdentities removeObject: [NSValue valueWithPointer: child]];
      [_children removeObject: child];
    }
}

- (YCodeProjectNavigatorItem *) parent
{
  return _parent;
}

- (void) setParent: (YCodeProjectNavigatorItem *)parent
{
  _parent = parent; // weak reference to avoid cycles
}

#pragma mark - State

- (BOOL) isExpanded
{
  return _isExpanded;
}

- (void) setExpanded: (BOOL)expanded
{
  _isExpanded = expanded;
}

- (BOOL) isLeaf
{
  return _isLeaf;
}

- (void) setLeaf: (BOOL)leaf
{
  _isLeaf = leaf;
}

#pragma mark - Convenience Methods

- (BOOL) isGroup
{
  return _itemType == YCodeNavigatorItemTypeGroup;
}

- (BOOL) isFile
{
  return _itemType == YCodeNavigatorItemTypeFile;
}

- (BOOL) isProject
{
  return _itemType == YCodeNavigatorItemTypeProject;
}

- (BOOL) isTarget
{
  return _itemType == YCodeNavigatorItemTypeTarget;
}

- (NSString *) filePath
{
  if (_itemType == YCodeNavigatorItemTypeFile &&
      [_representedObject respondsToSelector: @selector (path)])
    {
      return [_representedObject path];
    }
  return nil;
}

@end
