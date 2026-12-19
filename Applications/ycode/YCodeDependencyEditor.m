/*
   Project: Ycode

   Copyright (C) 2026 Free Software Foundation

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

#import "YCodeDependencyEditor.h"
#import "YCodeProject.h"
#import "YCodeWorkspace.h"
#import "YCodeProjectSettings.h"
#import "YCodeBuildSystem.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeANSITranscript.h"

@interface YCodeDependencyEditor (Canvas)
- (NSString *) nameForNode: (NSString *)node;
- (NSString *) stateForNode: (NSString *)node;
- (NSString *) selection;
- (void) selectNode: (NSString *)node;
- (void) openNode: (NSString *)node;
- (void) refresh;
@end

@interface YCodeDependencyCanvas : NSView
{
  YCodeDependencyEditor *_editor;
  NSMutableDictionary *_frames;
  NSString *_drag;
  NSPoint _point;
}

- (id) initWithEditor: (YCodeDependencyEditor *)editor;
- (void) arrange;
- (NSString *) nodeAt: (NSPoint)point;
- (void) reveal: (NSString *)node;
@end

/* Resolve one wave at a time. An empty frontier with work remaining
 * identifies a cycle. Keep sibling order stable within each wave. */
NSArray *
YCWaves (NSArray *nodes, NSDictionary *links)
{
  NSMutableArray *remaining = [NSMutableArray arrayWithArray: nodes];
  NSMutableArray *waves = [NSMutableArray array];
  NSMutableSet *done = [NSMutableSet set];
  while ([remaining count])
    {
      NSMutableArray *ready = [NSMutableArray array];
      NSEnumerator *items = [remaining objectEnumerator];
      NSString *node;
      while ((node = [items nextObject]))
        {
          NSEnumerator *inputs = [[links objectForKey: node] objectEnumerator];
          NSString *input;
          while ((input = [inputs nextObject]) && [done containsObject: input])
            {
            }
          if (!input)
            [ready addObject: node];
        }
      if (![ready count])
        return nil;
      [waves addObject: ready];
      [done addObjectsFromArray: ready];
      [remaining removeObjectsInArray: ready];
    }
  return waves;
}

static NSMutableDictionary *
YCReadProject (NSData *data)
{
  if (!data)
    return nil;
  id raw = [NSPropertyListSerialization
      propertyListWithData: data
                   options: NSPropertyListMutableContainersAndLeaves
                    format: NULL
                     error: NULL];
  return [raw isKindOfClass: [NSMutableDictionary class]] ? raw : nil;
}

static NSString *
YCNewIdentifier (NSDictionary *objects)
{
  NSString *key;
  do
    {
      key = [[[[NSUUID UUID] UUIDString]
          stringByReplacingOccurrencesOfString: @"-"
                                    withString: @""] substringToIndex: 24];
    }
  while ([objects objectForKey: key]);
  return key;
}

/* Preserve existing objects verbatim, including external proxies, platform
 * filters and Swift package products. Remove only unshared local edges. */
static void
YCUpdateEdges (NSMutableDictionary *raw, NSArray *nodes, NSDictionary *links)
{
  NSMutableDictionary *objects = [raw objectForKey: @"objects"];
  NSMutableSet *removed = [NSMutableSet set];
  NSMutableSet *proxies = [NSMutableSet set];
  NSEnumerator *items = [nodes objectEnumerator];
  NSString *node;
  while ((node = [items nextObject]))
    {
      NSMutableDictionary *owner = [objects objectForKey: node];
      NSMutableArray *missing =
          [NSMutableArray arrayWithArray: [links objectForKey: node]];
      NSMutableArray *edges = [NSMutableArray array];
      NSEnumerator *ids =
          [[owner objectForKey: @"dependencies"] objectEnumerator];
      NSString *identifier;
      while ((identifier = [ids nextObject]))
        {
          NSDictionary *edge = [objects objectForKey: identifier];
          NSString *target = [edge objectForKey: @"target"];
          if (target && [nodes containsObject: target]
              && ![[links objectForKey: node] containsObject: target])
            {
              [removed addObject: identifier];
              if ([edge objectForKey: @"targetProxy"])
                [proxies addObject: [edge objectForKey: @"targetProxy"]];
            }
          else
            {
              [edges addObject: identifier];
              if (target)
                [missing removeObject: target];
            }
        }
      NSEnumerator *inputs = [missing objectEnumerator];
      NSString *target;
      while ((target = [inputs nextObject]))
        {
          NSString *proxy = YCNewIdentifier (objects);
          [objects setObject: [NSDictionary
                                 dictionaryWithObjectsAndKeys:
                                     @"PBXContainerItemProxy", @"isa",
                                     [raw objectForKey: @"rootObject"],
                                     @"containerPortal", @"1", @"proxyType",
                                     target, @"remoteGlobalIDString",
                                     [[objects objectForKey: target]
                                         objectForKey: @"name"],
                                     @"remoteInfo", nil]
                      forKey: proxy];
          NSString *edge = YCNewIdentifier (objects);
          [objects setObject: [NSDictionary dictionaryWithObjectsAndKeys:
                                               @"PBXTargetDependency", @"isa",
                                               target, @"target", proxy,
                                               @"targetProxy", nil]
                      forKey: edge];
          [edges addObject: edge];
        }
      if ([edges count] || [owner objectForKey: @"dependencies"])
        [owner setObject: edges forKey: @"dependencies"];
    }
  NSEnumerator *records = [objects objectEnumerator];
  NSDictionary *record;
  while ((record = [records nextObject]))
    if ([[record objectForKey: @"dependencies"] isKindOfClass: [NSArray class]])
      [removed
          minusSet: [NSSet setWithArray: [record objectForKey: @"dependencies"]]];
  [objects removeObjectsForKeys: [removed allObjects]];
  records = [objects objectEnumerator];
  while ((record = [records nextObject]))
    {
      if ([record objectForKey: @"targetProxy"])
        [proxies removeObject: [record objectForKey: @"targetProxy"]];
      if ([record objectForKey: @"remoteRef"])
        [proxies removeObject: [record objectForKey: @"remoteRef"]];
    }
  [objects removeObjectsForKeys: [proxies allObjects]];
}

static id
YCControl (NSView *view, Class type, NSRect frame, id owner, SEL action,
           NSString *title)
{
  id control = AUTORELEASE ([[type alloc] initWithFrame: frame]);
  if (type == [NSTextField class])
    {
      [control setBezeled: NO];
      [control setTextColor: [NSColor controlTextColor]];
      [control setSelectable: NO];
      [control setDrawsBackground: NO];
      [control setEditable: NO];
      [control setStringValue: title];
    }
  else
    {
      [control setTarget: owner];
      [control setAction: action];
      if (type == [NSButton class])
        {
          [control setTitle: title];
          [control setBezelStyle: NSRoundedBezelStyle];
        }
    }
  [view addSubview: control];
  return control;
}

@implementation YCodeDependencyEditor

- (id) initWithProject: (YCodeProject *)project
{
  if ((self = [super init]))
    {
      _project = project;
      _nodes = [NSMutableArray new];
      _names = [NSMutableDictionary new];
      _links = [NSMutableDictionary new];
      _states = [NSMutableDictionary new];
      _line = [NSMutableString new];
      _panel = [[NSPanel alloc]
          initWithContentRect: NSMakeRect (100, 120, 900, 552)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                              | NSResizableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_panel setReleasedWhenClosed: NO];
      [_panel setDelegate: (id)self];
      [_panel setContentMinSize: NSMakeSize (900, 420)];
      [_panel setTitle: [NSString stringWithFormat: @"Dependencies — %@",
                                                  [[project projectPath]
                                                      lastPathComponent]]];
      NSView *view = [_panel contentView];
      _summary = YCControl (view, [NSTextField class],
                            NSMakeRect (16, 516, 865, 22), nil, NULL, @"");
      [_summary setFont: [NSFont boldSystemFontOfSize: 14]];
      [_summary setTextColor: [NSColor controlTextColor]];
      [_summary setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
      NSTextField *hint = YCControl (
          view, [NSTextField class], NSMakeRect (16, 491, 865, 21), nil, NULL,
          @"Drag a prerequisite onto its consumer. Targets in one column can build independently. Double-click a target to open it.");
      [hint setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
      NSScrollView *scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 102, 876, 384)]);
      [scroll setHasVerticalScroller: YES];
      [scroll setHasHorizontalScroller: YES];
      [scroll setBorderType: NSBezelBorder];
      [scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      _canvas
          = AUTORELEASE ([[YCodeDependencyCanvas alloc] initWithEditor: self]);
      [scroll setDocumentView: _canvas];
      [[scroll contentView] setPostsFrameChangedNotifications: YES];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (resized:)
                 name: NSViewFrameDidChangeNotification
               object: [scroll contentView]];
      [view addSubview: scroll];
      _consumer = YCControl (view, [NSPopUpButton class],
                             NSMakeRect (14, 60, 202, 28), self,
                             @selector (chooseNode:), nil);
      YCControl (view, [NSTextField class], NSMakeRect (223, 62, 79, 22), nil,
                 NULL, @"requires");
      _input = YCControl (view, [NSPopUpButton class],
                          NSMakeRect (294, 60, 201, 28), self,
                          @selector (chooseInput:), nil);
      _toggle
          = YCControl (view, [NSButton class], NSMakeRect (500, 58, 130, 32),
                       self, @selector (toggle:), @"Add Link");
      _earlier
          = YCControl (view, [NSButton class], NSMakeRect (649, 58, 115, 32),
                       self, @selector (move:), @"Earlier");
      _later
          = YCControl (view, [NSButton class], NSMakeRect (769, 58, 115, 32),
                       self, @selector (move:), @"Later");
      _message = YCControl (view, [NSTextField class],
                            NSMakeRect (16, 11, 620, 38), nil, NULL, @"");
      [_message setAutoresizingMask: NSViewWidthSizable];
      NSButton *reload
          = YCControl (view, [NSButton class], NSMakeRect (649, 13, 102, 32),
                       self, @selector (reloadAction:), @"Reload");
      _apply
          = YCControl (view, [NSButton class], NSMakeRect (756, 13, 128, 32),
                       self, @selector (apply:), @"Save Graph");
      [reload setAutoresizingMask: NSViewMinXMargin];
      [_apply setAutoresizingMask: NSViewMinXMargin];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [_panel setDelegate: nil];
  [_panel orderOut: nil];
  RELEASE (_panel);
  RELEASE (_path);
  RELEASE (_original);
  RELEASE (_snapshot);
  RELEASE (_nodes);
  RELEASE (_links);
  RELEASE (_names);
  RELEASE (_waves);
  RELEASE (_selected);
  RELEASE (_active);
  RELEASE (_decoder);
  RELEASE (_line);
  RELEASE (_states);
  [super dealloc];
}

- (void) resized: (NSNotification *)notification
{
  [_canvas arrange];
}

- (NSArray *) nodes
{
  return _nodes;
}

- (NSArray *) waves
{
  return _waves;
}

- (BOOL) isDirty
{
  return _dirty;
}

- (NSString *) selection
{
  return _selected;
}

- (NSString *) nameForNode: (NSString *)node
{
  return [_names objectForKey: node];
}

- (NSString *) stateForNode: (NSString *)node
{
  return [_states objectForKey: node];
}

- (NSArray *) prerequisites: (NSString *)node
{
  return [_links objectForKey: node];
}

- (BOOL) fail: (NSString *)text
{
  [_message setStringValue: text];
  return NO;
}

- (BOOL) reload
{
  if ([_project isDocumentEdited])
    return [self fail: @"Save project changes before loading dependencies."];
  BOOL workspace = [_project isWorkspace];
  BOOL aggregate = [_project isProjectCenterProject];
  NSDictionary *metadata =
      [[_project settings] objectForKey: @"ProjectCenterMetadata"];
  NSString *path = [_project projectPath];
  if (workspace)
    path = [_project workspaceGraphPath];
  else if (!aggregate)
    path = [path stringByAppendingPathComponent: @"project.pbxproj"];
  else if ([[path pathExtension] isEqual: @"pcproj"] &&
           [[NSFileManager defaultManager]
               fileExistsAtPath:
                   [path stringByAppendingPathComponent: @"PC.project"]])
    path = [path stringByAppendingPathComponent: @"PC.project"];
  NSData *data = [NSData dataWithContentsOfFile: path];
  NSDictionary *raw
      = workspace ? [_project workspaceLinks] : YCReadProject (data);
  if (workspace && !data)
    data = [NSData data];
  if (!raw || (aggregate && ![raw isEqual: metadata]))
    return [self
        fail:
            @"Cannot read a matching project. Reopen the document to pick up external changes."];
  NSDictionary *objects = [raw objectForKey: @"objects"];
  NSArray *nodes;
  BOOL editable = YES;
  if (workspace)
    nodes = [_project workspaceProjects];
  else if (aggregate)
    {
      if ([raw objectForKey: @"YCodeDependencies"]
          && ![[raw objectForKey: @"YCodeDependencies"]
              isKindOfClass: [NSDictionary class]])
        return [self fail: @"Invalid ProjectCenter dependency dictionary."];
      nodes = [_project subprojectPaths] ?: [NSArray array];
      NSString *make =
          [NSString stringWithContentsOfFile:
                        [[_project projectDirectoryPath]
                            stringByAppendingPathComponent: @"GNUmakefile"]
                                    encoding: NSUTF8StringEncoding
                                       error: NULL];
      editable = make &&
                 [make rangeOfString: @"# Begin Ycode project files\n"].location
                     != NSNotFound;
    }
  else
    {
      if (![objects isKindOfClass: [NSDictionary class]]
          || ![raw objectForKey: @"rootObject"])
        return [self fail: @"Missing Xcode project objects."];
      nodes = [[objects objectForKey: [raw objectForKey: @"rootObject"]]
          objectForKey: @"targets"];
    }
  if (![nodes isKindOfClass: [NSArray class]] ||
      [[NSSet setWithArray: nodes] count] != [nodes count])
    return [self fail: @"Cannot edit an invalid or duplicated target list."];
  NSMutableDictionary *names = [NSMutableDictionary dictionary];
  NSMutableDictionary *links = [NSMutableDictionary dictionary];
  NSEnumerator *items = [nodes objectEnumerator];
  NSString *node;
  while ((node = [items nextObject]))
    {
      NSDictionary *record = [objects objectForKey: node];
      NSString *name = workspace   ? node
                       : aggregate ? [node stringByDeletingPathExtension]
                                   : [record objectForKey: @"name"];
      if (![name isKindOfClass: [NSString class]] || ![name length])
        return [self fail: @"A target has no name."];
      [names setObject: name forKey: node];
      NSArray *edges = workspace   ? [raw objectForKey: node]
                       : aggregate ? [[raw objectForKey: @"YCodeDependencies"]
                                         objectForKey: node]
                                   : [record objectForKey: @"dependencies"];
      if (edges && ![edges isKindOfClass: [NSArray class]])
        return [self fail: @"Invalid dependency list."];
      NSMutableArray *inputs = [NSMutableArray array];
      NSEnumerator *ids = [edges objectEnumerator];
      NSString *edge;
      while ((edge = [ids nextObject]))
        {
          NSString *input
              = (workspace || aggregate)
                    ? edge
                    : [[objects objectForKey: edge] objectForKey: @"target"];
          if (input && [nodes containsObject: input]
              && ![inputs containsObject: input])
            [inputs addObject: input];
        }
      [links setObject: inputs forKey: node];
    }
  _aggregate = aggregate;
  ASSIGN (_path, path);
  ASSIGN (_snapshot, [_project projectPath]);
  ASSIGN (_original, data);
  [_nodes setArray: nodes];
  [_links setDictionary: links];
  [_names setDictionary: names];
  [_states removeAllObjects];
  _editable = editable;
  _dirty = NO;
  if (!_selected || ![_nodes containsObject: _selected])
    ASSIGN (_selected, [_nodes lastObject]);
  [self refresh];
  if (![_nodes count])
    return [self
        fail:
            _aggregate
                ? @"Add .subproj folders in the navigator and save the project first."
                : @"This project contains no targets."];
  if (!_waves)
    return [self
        fail:
            @"Circular dependencies detected. Remove a link before saving or building."];
  [_message
      setStringValue:
          workspace
              ? @"Links control workspace builds. Double-click a project to open it."
          : !_editable
              ? @"Read only. This project uses a manually maintained GNUmakefile."
          : _aggregate
              ? @"Numbers show the GNUstep subproject build order."
              : @"Only local target dependencies are shown. External references are preserved."];
  return YES;
}

- (void) chooseInput: (id)sender
{
  NSString *input = [[_input selectedItem] representedObject];
  BOOL linked = input && [[self prerequisites: _selected] containsObject: input];
  [_toggle setTitle: linked ? @"Remove Link" : @"Add Link"];
  [_toggle setEnabled: _editable && input != nil];
}

- (void) refresh
{
  ASSIGN (_waves, YCWaves (_nodes, _links));
  [_apply setEnabled: _editable && _dirty && _waves != nil];
  [_panel setDocumentEdited: _dirty];
  [_summary
      setStringValue:
          [NSString
              stringWithFormat: @"%@    ·    %lu %@    ·    %lu build stages%@",
                               [[_project projectPath] lastPathComponent],
                               (unsigned long)[_nodes count],
                               [_project isWorkspace] ? @"projects"
                               : _aggregate           ? @"subprojects"
                                                      : @"targets",
                               (unsigned long)[_waves count],
                               _waves ? @"" : @"    ·    Cycle detected"]];
  [_consumer removeAllItems];
  [_input removeAllItems];
  NSEnumerator *items = [_nodes objectEnumerator];
  NSString *node;
  NSInteger index = 0;
  while ((node = [items nextObject]))
    {
      NSString *name = [self nameForNode: node];
      [_consumer
          addItemWithTitle: [NSString stringWithFormat: @"%ld. %@",
                                                      (long)++index, name]];
      [[_consumer lastItem] setRepresentedObject: node];
      if ([node isEqual: _selected])
        [_consumer selectItem: [_consumer lastItem]];
      else
        {
          BOOL linked = [[self prerequisites: _selected] containsObject: node];
          [_input
              addItemWithTitle: [NSString stringWithFormat: @"%@%ld. %@",
                                                          linked ? @"✓ " : @"",
                                                          (long)index, name]];
          [[_input lastItem] setRepresentedObject: node];
          if (linked)
            [_input selectItem: [_input lastItem]];
        }
    }
  [self chooseInput: nil];
  [_earlier setHidden: !_aggregate];
  [_later setHidden: !_aggregate];
  NSUInteger row = [_nodes indexOfObject: _selected];
  [_earlier setEnabled: _editable && row != NSNotFound && row > 0];
  [_later
      setEnabled: _editable && row != NSNotFound && row + 1 < [_nodes count]];
  [_canvas arrange];
}

- (void) selectNode: (NSString *)node
{
  if (node && [_nodes containsObject: node])
    {
      ASSIGN (_selected, node);
      [self refresh];
    }
}

- (void) chooseNode: (id)sender
{
  [self selectNode: [[sender selectedItem] representedObject]];
  [_canvas reveal: _selected];
}

- (void) openNode: (NSString *)node
{
  if ([_project isWorkspace])
    node = [_project workspaceMember: node];
  else if (!_aggregate)
    {
      [_project showSettingsForTarget: node];
      return;
    }
  NSString *path = [node isAbsolutePath]
                       ? node
                       : [[_project projectDirectoryPath]
                             stringByAppendingPathComponent: node];
  NSError *error = nil;
  if (![[NSDocumentController sharedDocumentController]
          openDocumentWithContentsOfURL: [NSURL fileURLWithPath: path]
                                display: YES
                                  error: &error])
    [self fail: [error localizedDescription]
                   ?: @"Unable to open this subproject."];
}

- (BOOL) setPrerequisite: (NSString *)input
                forNode: (NSString *)node
                enabled: (BOOL)enabled
{
  if (!_editable || !node || !input || ![_nodes containsObject: node]
      || ![_nodes containsObject: input])
    return NO;
  if ([node isEqual: input])
    return [self fail: @"A target cannot depend on itself."];
  NSMutableArray *inputs = [_links objectForKey: node];
  if ([inputs containsObject: input] == enabled)
    return NO;
  if (enabled)
    {
      [inputs addObject: input];
      NSArray *waves = YCWaves (_nodes, _links);
      if (!waves)
        {
          [inputs removeObject: input];
          return [self
              fail: [NSString
                       stringWithFormat:
                           @"Cannot link %@ to %@. This creates a cycle.",
                           [self nameForNode: input], [self nameForNode: node]]];
        }
      if (_aggregate &&
          [_nodes indexOfObject: input] > [_nodes indexOfObject: node])
        {
          /* Prefer the original order among targets ready to build. */
          NSMutableArray *pending = [NSMutableArray arrayWithArray: _nodes];
          [_nodes removeAllObjects];
          while ([pending count])
            {
              NSSet *waiting = [NSSet setWithArray: pending];
              NSEnumerator *items = [pending objectEnumerator];
              NSString *item;
              while ((item = [items nextObject]))
                if (![waiting
                        intersectsSet:
                            [NSSet setWithArray: [_links objectForKey: item]]])
                  break;
              [_nodes addObject: item];
              [pending removeObject: item];
            }
        }
    }
  else
    [inputs removeObject: input];
  _dirty = YES;
  [self selectNode: node];
  [_message
      setStringValue:
          _waves
              ? @"Unsaved dependencies. Save Graph applies them to future builds."
              : @"A cycle remains. Remove another link."];
  return YES;
}

- (void) toggle: (id)sender
{
  NSString *input = [[_input selectedItem] representedObject];
  [self
      setPrerequisite: input
              forNode: _selected
              enabled: ![[self prerequisites: _selected] containsObject: input]];
}

- (BOOL) moveNode: (NSString *)node by: (NSInteger)offset
{
  if (!_editable || !_aggregate || ![_nodes containsObject: node]
      || (offset != -1 && offset != 1))
    return NO;
  NSInteger row = [_nodes indexOfObject: node];
  NSInteger next = row + offset;
  if (next < 0 || next >= (NSInteger)[_nodes count])
    return NO;
  NSString *other = [_nodes objectAtIndex: next];
  if (offset < 0 ? [[self prerequisites: node] containsObject: other]
                 : [[self prerequisites: other] containsObject: node])
    return
        [self fail: @"This move would place a target before its prerequisite."];
  [_nodes exchangeObjectAtIndex: row withObjectAtIndex: next];
  _dirty = YES;
  [self selectNode: node];
  [_canvas reveal: node];
  [_message setStringValue: @"Unsaved build order."];
  return YES;
}

- (void) move: (id)sender
{
  [self moveNode: _selected by: sender == _earlier ? -1 : 1];
}

- (BOOL) save
{
  if (!_editable || !_waves || !_original)
    return NO;
  if (!_dirty)
    return YES;
  if ([[_project buildSystem] isBusy] || [_project isDocumentEdited]
      || ![[_project projectPath] isEqual: _snapshot])
    return [self
        fail:
            @"Finish the build, save project changes and reload the graph before saving."];
  NSEnumerator *editors =
      [[[_project editorController] openDocuments] objectEnumerator];
  YCodeEditorDocument *editor;
  while ((editor = [editors nextObject]))
    if ([editor isModified]
        && ([[editor filePath] isEqual: _path]
            || (_aggregate &&
                [[editor filePath] isEqual: [[_project projectDirectoryPath]
                                               stringByAppendingPathComponent:
                                                   @"GNUmakefile"]])))
      return [self
          fail:
              @"Save or discard the open project or GNUmakefile text edits first."];
  NSData *current = [NSData dataWithContentsOfFile: _path];
  if ([_project isWorkspace] && !current
      && ![[NSFileManager defaultManager] fileExistsAtPath: _path])
    current = [NSData data];
  if (![current isEqual: _original]
      || ([_project isWorkspace]
          && ![[_project workspaceProjects] isEqual: _nodes]))
    return [self
        fail:
            @"The project changed on disk. Reload before saving. Your draft is still open."];
  NSError *error = nil;
  if ([_project isWorkspace])
    {
      if (![_links writeToFile: _path atomically: YES])
        return [self fail: @"Cannot write workspace dependencies."];
    }
  else if (_aggregate)
    {
      if (![_project saveSubprojects: _nodes dependencies: _links error: &error])
        return [self fail: [error localizedDescription]
                              ?: @"Could not save the aggregate."];
    }
  else
    {
      NSMutableDictionary *raw = YCReadProject (_original);
      YCUpdateEdges (raw, _nodes, _links);
      NSData *data =
          [YCodeProjectSource (raw) dataUsingEncoding: NSUTF8StringEncoding];
      if (![YCReadProject (data) isEqual: raw]
          || ![data writeToFile: _path atomically: YES])
        return [self
            fail: @"Cannot write the Xcode project. Your draft is still open."];
      if (![_project readFromURL: [NSURL fileURLWithPath: [_project projectPath]]
                          ofType: @"YCodeXcodeProjectType"
                           error: &error])
        {
          if (![_original writeToFile: _path atomically: YES])
            return [self
                fail:
                    @"Could not reload or restore the Xcode project. Check project.pbxproj."];
          return [self
              fail:
                  @"Could not reload the changes. Restored the original project."];
        }
    }
  if (![self reload])
    return NO;
  [_message setStringValue: @"Dependencies saved."];
  return YES;
}

- (void) apply: (id)sender
{
  [self save];
}

- (BOOL) canClose
{
  if (!_dirty)
    return YES;
  NSAlert *alert = AUTORELEASE ([NSAlert new]);
  [alert setMessageText: @"Save changes to the dependency graph?"];
  [alert addButtonWithTitle: @"Save"];
  [alert addButtonWithTitle: @"Discard"];
  [alert addButtonWithTitle: @"Cancel"];
  NSInteger choice = [alert runModal];
  if (choice == NSAlertFirstButtonReturn)
    return [self save];
  if (choice != NSAlertSecondButtonReturn)
    return NO;
  _dirty = NO;
  DESTROY (_original);
  [_panel setDocumentEdited: NO];
  return YES;
}

- (void) reloadAction: (id)sender
{
  if ([self canClose])
    [self reload];
}

- (BOOL) windowShouldClose: (id)sender
{
  return [self canClose];
}

- (void) close
{
  [_panel orderOut: nil];
}

- (void) show
{
  if (!_dirty && (![_panel isVisible] || !_original))
    {
      [self reload];
      if ([[_project buildSystem] status] == YCodeBuildStatusBuilding)
        {
          [self buildStarted];
          [self buildOutput: [[_project buildSystem] buildOutput]];
        }
    }
  [_panel makeKeyAndOrderFront: nil];
}

- (void) buildStarted
{
  [_states removeAllObjects];
  DESTROY (_active);
  [_line setString: @""];
  RELEASE (_decoder);
  _decoder =
      [[YCodeANSITranscript alloc] initWithFont: [NSFont systemFontOfSize: 12]
                                foregroundColor: [NSColor textColor]];
  [_message setStringValue:
                _dirty
                    ? @"Building the saved graph. Draft changes are pending."
                    : @"Building…"];
  [_canvas setNeedsDisplay: YES];
}

- (void) buildOutput: (NSString *)text
{
  if (!_decoder)
    return;
  [_line appendString: [[_decoder decode: text] string]];
  NSRange end;
  while ((end = [_line rangeOfString: @"\n"]).location != NSNotFound)
    {
      NSString *line = [_line substringToIndex: end.location];
      [_line deleteCharactersInRange: NSMakeRange (0, NSMaxRange (end))];
      NSEnumerator *items = [_nodes objectEnumerator];
      NSString *node;
      while ((node = [items nextObject]))
        {
          if (_aggregate &&
              [line isEqual: [@"Ycode built " stringByAppendingString: node]])
            {
              [_states setObject: @"Built" forKey: node];
              [_canvas setNeedsDisplay: YES];
              break;
            }
          if ([_project isWorkspace])
            {
              if ([line isEqual: [@"Ycode building "
                                    stringByAppendingString: node]])
                [_states setObject: @"Building" forKey: node];
              else if ([line isEqual: [@"Ycode built "
                                         stringByAppendingString: node]])
                [_states setObject: @"Built" forKey: node];
              else if ([line isEqual: [@"Ycode failed "
                                         stringByAppendingString: node]])
                [_states setObject: @"Failed" forKey: node];
              else
                continue;
              [_canvas setNeedsDisplay: YES];
              break;
            }
          NSString *name = [self nameForNode: node];
          if (![line isEqual: [@"=== Building Target "
                                 stringByAppendingString: name]]
              && ![line
                  hasPrefix: [NSString
                                stringWithFormat:
                                    @"=== BUILD TARGET %@ OF PROJECT ", name]]
              && !([line hasPrefix: @"Making "] &&
                   [line hasSuffix: [NSString
                                       stringWithFormat: @" in %@ ...", node]]))
            continue;
          if (_aggregate)
            {
              NSEnumerator *deps =
                  [[self prerequisites: node] objectEnumerator];
              NSString *dep;
              while ((dep = [deps nextObject]))
                [_states setObject: @"Built" forKey: dep];
            }
          if (!_aggregate && _active && ![_active isEqual: node])
            [_states setObject: @"Built" forKey: _active];
          ASSIGN (_active, node);
          [_states setObject: @"Building" forKey: node];
          [_canvas setNeedsDisplay: YES];
          break;
        }
    }
}

- (void) buildFinished: (NSString *)state
{
  if (!_decoder)
    return;
  [self buildOutput: @"\n"];
  DESTROY (_decoder);
  NSEnumerator *running = [_nodes objectEnumerator];
  NSString *node;
  while ((node = [running nextObject]))
    if ([[_states objectForKey: node] isEqual: @"Building"])
      [_states setObject: state forKey: node];
  [_message
      setStringValue: [NSString stringWithFormat: @"Build result • %@", state]];
  [_canvas setNeedsDisplay: YES];
}

@end

static NSColor *
YCGraphColor (CGFloat r, CGFloat g, CGFloat b)
{
  return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1];
}

static void
YCGraphText (NSString *text, NSRect rect, NSFont *font, NSColor *color)
{
  NSMutableParagraphStyle *style = AUTORELEASE ([NSMutableParagraphStyle new]);
  [style setLineBreakMode: NSLineBreakByTruncatingMiddle];
  [text drawInRect: rect
      withAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
                                       font, NSFontAttributeName, color,
                                       NSForegroundColorAttributeName, style,
                                       NSParagraphStyleAttributeName, nil]];
}

static void
YCArrow (NSPoint start, NSPoint end, NSColor *color, BOOL bold)
{
  NSBezierPath *path = [NSBezierPath bezierPath];
  [path moveToPoint: start];
  CGFloat bend = MAX (26, (end.x - start.x) * 0.48);
  if (end.x - start.x > 100)
    {
      /* Route long links above intervening columns. */
      [path lineToPoint: NSMakePoint (start.x + 16, start.y)];
      [path lineToPoint: NSMakePoint (start.x + 16, 42)];
      [path lineToPoint: NSMakePoint (end.x - 16, 42)];
      [path lineToPoint: NSMakePoint (end.x - 16, end.y)];
      [path lineToPoint: end];
    }
  else
    [path curveToPoint: end
         controlPoint1: NSMakePoint (start.x + bend, start.y)
         controlPoint2: NSMakePoint (end.x - bend, end.y)];
  [color set];
  [path setLineWidth: bold ? 2.6 : 1.5];
  [path stroke];
  [path removeAllPoints];
  [path moveToPoint: end];
  [path relativeLineToPoint: NSMakePoint (-9, -5)];
  [path relativeLineToPoint: NSMakePoint (0, 10)];
  [path closePath];
  [path fill];
}

@implementation YCodeDependencyCanvas

- (id) initWithEditor: (YCodeDependencyEditor *)editor
{
  if ((self = [super initWithFrame: NSMakeRect (0, 0, 852, 360)]))
    {
      _editor = editor;
      _frames = [NSMutableDictionary new];
    }
  return self;
}

- (void) dealloc
{
  RELEASE (_frames);
  RELEASE (_drag);
  [super dealloc];
}

- (BOOL) isFlipped
{
  return YES;
}

- (void) arrange
{
  [_frames removeAllObjects];
  NSArray *waves =
      [_editor waves] ?: [NSArray arrayWithObject: [_editor nodes]];
  NSSize viewport = [[[self enclosingScrollView] contentView] bounds].size;
  CGFloat width = MAX (viewport.width, [waves count] * 280.0);
  CGFloat height = viewport.height;
  NSEnumerator *columns = [waves objectEnumerator];
  NSArray *column;
  while ((column = [columns nextObject]))
    height = MAX (height, 60 + [column count] * 100);
  if (!NSEqualSizes ([self frame].size, NSMakeSize (width, height)))
    [self setFrameSize: NSMakeSize (width, height)];
  NSUInteger i, j;
  for (i = 0; i < [waves count]; i++)
    {
      column = [waves objectAtIndex: i];
      CGFloat x = (width - 280 * [waves count]) / 2 + 280 * i + 35;
      CGFloat y = 36 + (height - 36 - [column count] * 100) / 2 + 12;
      for (j = 0; j < [column count]; j++)
        [_frames setObject: [NSValue valueWithRect: NSMakeRect (x, y + j * 100,
                                                              210, 76)]
                    forKey: [column objectAtIndex: j]];
    }
  [self setNeedsDisplay: YES];
}

- (void) reveal: (NSString *)node
{
  if (node)
    [self scrollRectToVisible: NSInsetRect (
                                  [[_frames objectForKey: node] rectValue], -14,
                                  -12)];
}

- (void) drawRect: (NSRect)rect
{
  NSColor *ink = YCGraphColor (0.10, 0.18, 0.27);
  NSColor *muted = YCGraphColor (0.31, 0.40, 0.49);
  NSColor *blue = YCGraphColor (0.08, 0.37, 0.74);
  NSColor *gray = YCGraphColor (0.58, 0.66, 0.74);
  [YCGraphColor (0.94, 0.96, 0.98) set];
  NSRectFill (rect);
  NSArray *nodes = [_editor nodes];
  if (![nodes count])
    {
      YCGraphText (@"No targets to display", NSMakeRect (28, 40, 420, 30),
                   [NSFont boldSystemFontOfSize: 16], muted);
      return;
    }
  NSUInteger stage = 0;
  NSEnumerator *columns = [[_editor waves] objectEnumerator];
  NSArray *column;
  while ((column = [columns nextObject]))
    {
      NSRect first =
          [[_frames objectForKey: [column objectAtIndex: 0]] rectValue];
      NSString *title = [NSString
          stringWithFormat: @"STAGE %lu    /    %lu %@", (unsigned long)++stage,
                           (unsigned long)[column count],
                           [column count] > 1 ? @"INDEPENDENT" : @"TARGET"];
      YCGraphText (title, NSMakeRect (first.origin.x, 16, 210, 20),
                   [NSFont boldSystemFontOfSize: 11], muted);
    }
  NSEnumerator *items = [nodes objectEnumerator];
  NSString *node;
  while ((node = [items nextObject]))
    {
      NSRect to = [[_frames objectForKey: node] rectValue];
      NSEnumerator *edges = [[_editor prerequisites: node] objectEnumerator];
      NSString *edge;
      while ((edge = [edges nextObject]))
        {
          NSRect from = [[_frames objectForKey: edge] rectValue];
          BOOL focus = [node isEqual: [_editor selection]] ||
                       [edge isEqual: [_editor selection]];
          YCArrow (NSMakePoint (NSMaxX (from), NSMidY (from)),
                   NSMakePoint (NSMinX (to), NSMidY (to)), focus ? blue : gray,
                   focus);
        }
    }
  NSUInteger index = 0;
  items = [nodes objectEnumerator];
  while ((node = [items nextObject]))
    {
      index++;
      NSRect box = [[_frames objectForKey: node] rectValue];
      if (!NSIntersectsRect (box, rect))
        continue;
      BOOL selected = [node isEqual: [_editor selection]];
      NSString *state = [_editor stateForNode: node];
      NSColor *accent =
          [state isEqual: @"Failed"]     ? YCGraphColor (0.75, 0.14, 0.14)
          : [state isEqual: @"Built"]    ? YCGraphColor (0.02, 0.48, 0.30)
          : [state isEqual: @"Building"] ? YCGraphColor (0.78, 0.39, 0.02)
          : selected                    ? blue
                                        : muted;
      NSBezierPath *card = [NSBezierPath bezierPathWithRoundedRect: box
                                                           xRadius: 9
                                                           yRadius: 9];
      [(selected ? YCGraphColor (0.88, 0.93, 1) : [NSColor whiteColor]) set];
      [card fill];
      [(selected ? blue : state ? accent : gray) set];
      [card setLineWidth: selected ? 2.5 : 1];
      [card stroke];
      CGFloat x = NSMinX (box), y = NSMinY (box);
      [accent set];
      [[NSBezierPath
          bezierPathWithOvalInRect: NSMakeRect (x + 14, y + 47, 9, 9)] fill];
      YCGraphText ([_editor nameForNode: node],
                   NSMakeRect (x + 14, y + 12, 181, 24),
                   [NSFont boldSystemFontOfSize: 15], ink);
      NSUInteger count = [[_editor prerequisites: node] count];
      NSString *description
          = state
                ?: (count ? [NSString stringWithFormat: @"%lu prerequisite%@",
                                                       (unsigned long)count,
                                                       count == 1 ? @"" : @"s"]
                          : @"Independent");
      YCGraphText ([NSString stringWithFormat: @"%02lu   %@",
                                              (unsigned long)index,
                                              description],
                   NSMakeRect (x + 30, y + 41, 168, 22),
                   [NSFont systemFontOfSize: 12], accent);
    }
  if (_drag && ![[self nodeAt: _point] isEqual: _drag])
    {
      NSRect box = [[_frames objectForKey: _drag] rectValue];
      YCArrow (NSMakePoint (NSMaxX (box), NSMidY (box)), _point, blue, YES);
    }
}

- (NSString *) nodeAt: (NSPoint)point
{
  NSEnumerator *nodes = [_frames keyEnumerator];
  NSString *node;
  while ((node = [nodes nextObject]))
    if (NSPointInRect (point, [[_frames objectForKey: node] rectValue]))
      return node;
  return nil;
}

- (void) mouseDown: (NSEvent *)event
{
  DESTROY (_drag);
  _point = [self convertPoint: [event locationInWindow] fromView: nil];
  NSString *node = [self nodeAt: _point];
  if (!node)
    return;
  [_editor selectNode: node];
  if ([event clickCount] == 2)
    [_editor openNode: node];
  else
    ASSIGN (_drag, node);
}

- (void) mouseDragged: (NSEvent *)event
{
  if (!_drag)
    return;
  [self autoscroll: event];
  _point = [self convertPoint: [event locationInWindow] fromView: nil];
  [self setNeedsDisplay: YES];
}

- (void) mouseUp: (NSEvent *)event
{
  NSString *node = [self nodeAt: [self convertPoint: [event locationInWindow]
                                          fromView: nil]];
  if (_drag && node && ![node isEqual: _drag])
    [_editor setPrerequisite: _drag forNode: node enabled: YES];
  DESTROY (_drag);
  [self setNeedsDisplay: YES];
}

@end
