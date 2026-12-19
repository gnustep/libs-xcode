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

#import "YCodeProjectSettings.h"
#import "YCodeProject.h"
#import "YCodeBuildSystem.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import <XCode/XCode.h>

/* Quote every string so paths, inherited expressions and numeric-looking
   strings retain their exact type and value on both Foundation implementations. */
static NSString *
YCSettingsSource (id value)
{
  if ([value isKindOfClass: [NSString class]])
    {
      NSMutableString *text = [NSMutableString stringWithString: value];
      [text replaceOccurrencesOfString: @"\\"
                            withString: @"\\\\"
                               options: 0
                                 range: NSMakeRange (0, [text length])];
      [text replaceOccurrencesOfString: @"\""
                            withString: @"\\\""
                               options: 0
                                 range: NSMakeRange (0, [text length])];
      [text replaceOccurrencesOfString: @"\n"
                            withString: @"\\n"
                               options: 0
                                 range: NSMakeRange (0, [text length])];
      [text replaceOccurrencesOfString: @"\r"
                            withString: @"\\r"
                               options: 0
                                 range: NSMakeRange (0, [text length])];
      [text replaceOccurrencesOfString: @"\t"
                            withString: @"\\t"
                               options: 0
                                 range: NSMakeRange (0, [text length])];
      return [NSString stringWithFormat: @"\"%@\"", text];
    }
  if ([value isKindOfClass: [NSDictionary class]])
    {
      NSMutableString *text = [NSMutableString stringWithString: @"{\n"];
      NSEnumerator *keys = [[[value allKeys]
          sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
      NSString *key;
      while ((key = [keys nextObject]))
        {
          NSString *item = [YCSettingsSource ([value objectForKey: key])
              stringByReplacingOccurrencesOfString: @"\n"
                                        withString: @"\n  "];
          [text appendFormat: @"  %@ = %@;\n", YCSettingsSource (key), item];
        }
      [text appendString: @"}"];
      return text;
    }
  if ([value isKindOfClass: [NSArray class]])
    {
      NSMutableArray *items = [NSMutableArray array];
      NSEnumerator *values = [value objectEnumerator];
      id item;
      while ((item = [values nextObject]))
        [items addObject: YCSettingsSource (item)];
      return [NSString
          stringWithFormat: @"(%@)", [items componentsJoinedByString: @", "]];
    }
  return [value description];
}

static id
YCSettingsParse (NSString *text)
{
  @try
    {
      return [NSPropertyListSerialization
          propertyListWithData: [text dataUsingEncoding: NSUTF8StringEncoding]
                       options: NSPropertyListMutableContainersAndLeaves
                        format: NULL
                         error: NULL];
    }
  @catch (NSException *exception)
    {
      return nil;
    }
}

NSString *
YCodeProjectSource (NSDictionary *project)
{
  NSString *text = YCSettingsSource (project);
  if ([YCSettingsParse (text) isEqual: project])
    return [@"// !$*UTF8*$!\n" stringByAppendingString: text];
  NSData *data = [NSPropertyListSerialization
      dataWithPropertyList: project
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: NULL];
  return AUTORELEASE ([[NSString alloc] initWithData: data
                                            encoding: NSUTF8StringEncoding]);
}

static id
YCSettingsCopy (id value)
{
  NSData *data = [NSPropertyListSerialization
      dataWithPropertyList: value
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: NULL];
  return data ? [NSPropertyListSerialization
                    propertyListWithData: data
                                 options:
                                     NSPropertyListMutableContainersAndLeaves
                                  format: NULL
                                   error: NULL]
              : nil;
}

static BOOL
YCSettingValueValid (id value)
{
  if ([value isKindOfClass: [NSString class]])
    return YES;
  if (![value isKindOfClass: [NSArray class]])
    return NO;
  NSEnumerator *items = [value objectEnumerator];
  id item;
  while ((item = [items nextObject]))
    if (![item isKindOfClass: [NSString class]])
      return NO;
  return YES;
}

static NSTextField *
YCSettingsLabel (NSView *view, NSString *text, NSRect frame)
{
  NSTextField *label = AUTORELEASE ([[NSTextField alloc] initWithFrame: frame]);
  [label setTextColor: [NSColor controlTextColor]];
  [label setEditable: NO];
  [label setSelectable: YES];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [label setStringValue: text];
  [view addSubview: label];
  return label;
}

static NSButton *
YCSettingsButton (NSView *view, NSString *title, NSRect frame, id target,
                  SEL action)
{
  NSButton *button = AUTORELEASE ([[NSButton alloc] initWithFrame: frame]);
  [button setTitle: title];
  [button setBezelStyle: NSRoundedBezelStyle];
  [button setTarget: target];
  [button setAction: action];
  [view addSubview: button];
  return button;
}

@interface YCodeProjectSettings (Private)
- (void) scopeChanged: (id)sender;
- (void) configurationChanged: (id)sender;
- (void) refreshRows;
- (void) modeChanged: (id)sender;
- (NSMutableDictionary *) selectedSettings;
- (BOOL) commitPendingOverride;
- (void) markDirty;
@end

@implementation YCodeProjectSettings
- (id) initWithProject: (YCodeProject *)project
{
  if ((self = [super init]))
    {
      _project = project;
      _models = [NSMutableDictionary new];
      _panel = [[NSPanel alloc]
          initWithContentRect: NSMakeRect (100, 100, 900, 650)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_panel setReleasedWhenClosed: NO];
      [_panel setDelegate: (id)self];
      [_panel setTitle: [NSString stringWithFormat: @"Project Settings — %@",
                                                  [project displayName]]];
      NSView *view = [_panel contentView];
      YCSettingsLabel (view, @"Scope", NSMakeRect (20, 608, 60, 24));
      _scope =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (80, 605, 330, 28)
                                     pullsDown: NO];
      [_scope setTarget: self];
      [_scope setAction: @selector (scopeChanged:)];
      [view addSubview: _scope];
      YCSettingsLabel (view, @"Configuration", NSMakeRect (430, 608, 105, 24));
      _configuration =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (540, 605, 165, 28)
                                     pullsDown: NO];
      [_configuration setTarget: self];
      [_configuration setAction: @selector (configurationChanged:)];
      [view addSubview: _configuration];
      _mode =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (720, 605, 160, 28)
                                     pullsDown: NO];
      [_mode addItemsWithTitles: [NSArray arrayWithObjects: @"Form", @"Advanced",
                                                          @"Source", nil]];
      [_mode setTarget: self];
      [_mode setAction: @selector (modeChanged:)];
      [view addSubview: _mode];
      _form = [[NSView alloc] initWithFrame: NSMakeRect (20, 90, 860, 505)];
      [view addSubview: _form];
      YCSettingsLabel (_form, @"Automatic Reference Counting (ARC)",
                       NSMakeRect (0, 469, 300, 24));
      _arc =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (300, 466, 220, 28)
                                     pullsDown: NO];
      [_arc
          addItemsWithTitles: [NSArray arrayWithObjects: @"Inherit / Default",
                                                       @"Yes", @"No",
                                                       @"Custom (see setting)",
                                                       nil]];
      [_arc setTarget: self];
      [_arc setAction: @selector (arcChanged:)];
      [_form addSubview: _arc];
      YCSettingsLabel (
          _form,
          @"ARC needs Clang and a compatible runtime. SDK and .xcconfig values resolve during build.",
          NSMakeRect (0, 437, 850, 24));
      NSScrollView *scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (0, 187, 860, 245)]);
      [scroll setHasVerticalScroller: YES];
      [scroll setHasHorizontalScroller: YES];
      [scroll setBorderType: NSBezelBorder];
      _table = [[NSTableView alloc] initWithFrame: [scroll bounds]];
      NSArray *titles = [NSArray
          arrayWithObjects: @"Build setting", @"Local override",
                           @"Project value (same configuration)", nil];
      NSUInteger i;
      for (i = 0; i < 3; i++)
        {
          NSTableColumn *column = AUTORELEASE ([[NSTableColumn alloc]
              initWithIdentifier: [titles objectAtIndex: i]]);
          [[column headerCell] setStringValue: [titles objectAtIndex: i]];
          [column setWidth: 275];
          [column setEditable: NO];
          [_table addTableColumn: column];
        }
      [_table setDelegate: self];
      [_table setDataSource: self];
      [scroll setDocumentView: _table];
      [_form addSubview: scroll];
      _key = [[NSTextField alloc] initWithFrame: NSMakeRect (0, 151, 500, 24)];
      [_form addSubview: _key];
      [_key setDelegate: (id)self];
      [_key setTarget: self];
      [_key setAction: @selector (setOverride:)];
      [_key
          setToolTip:
              @"Select a setting above or enter an additional build-setting key."];
      _valueType =
          [[NSPopUpButton alloc] initWithFrame: NSMakeRect (515, 148, 160, 28)
                                     pullsDown: NO];
      [_valueType setTarget: self];
      [_valueType setAction: @selector (valueTypeChanged:)];
      [_valueType
          addItemsWithTitles: [NSArray arrayWithObjects: @"String",
                                                       @"List (one per line)",
                                                       nil]];
      [_form addSubview: _valueType];
      YCSettingsButton (_form, @"Set Override", NSMakeRect (690, 148, 170, 30),
                        self, @selector (setOverride:));
      scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (0, 40, 675, 100)]);
      [scroll setHasVerticalScroller: YES];
      [scroll setBorderType: NSBezelBorder];
      _value = [[NSTextView alloc] initWithFrame: [scroll bounds]];
      [_value setDelegate: (id)self];
      [_value setRichText: NO];
      [_value setAllowsUndo: YES];
      [_value setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [scroll setDocumentView: _value];
      [_form addSubview: scroll];
      YCSettingsButton (_form, @"Remove Override",
                        NSMakeRect (690, 105, 170, 30), self,
                        @selector (removeOverride:));
      YCSettingsLabel (
          _form,
          @"Set Override adds the value to the draft. Remove Override restores inheritance. Use $(inherited) to extend a parent value.",
          NSMakeRect (0, 0, 860, 36));
      scroll
          = AUTORELEASE ([[NSScrollView alloc] initWithFrame: [_form frame]]);
      [scroll setHasVerticalScroller: YES];
      [scroll setHasHorizontalScroller: YES];
      [scroll setBorderType: NSBezelBorder];
      _source = [[NSTextView alloc] initWithFrame: [scroll bounds]];
      [_source setRichText: NO];
      [_source setAllowsUndo: YES];
      [_source setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [_source setDelegate: (id)self];
      [scroll setDocumentView: _source];
      [view addSubview: scroll];
      [scroll setHidden: YES];
      _status =
          [YCSettingsLabel (view, @"", NSMakeRect (20, 42, 860, 44)) retain];
      YCSettingsButton (view, @"Reload", NSMakeRect (20, 6, 100, 30), self,
                        @selector (reloadAction:));
      YCSettingsButton (view, @"Save Settings", NSMakeRect (710, 6, 170, 30),
                        self, @selector (saveAction:));
    }
  return self;
}

- (void) dealloc
{
  [_key setDelegate: nil];
  [_value setDelegate: nil];
  [_panel setDelegate: nil];
  [_table setDelegate: nil];
  [_table setDataSource: nil];
  [_source setDelegate: nil];
  RELEASE (_panel);
  RELEASE (_scope);
  RELEASE (_configuration);
  RELEASE (_mode);
  RELEASE (_arc);
  RELEASE (_valueType);
  RELEASE (_table);
  RELEASE (_form);
  RELEASE (_source);
  RELEASE (_value);
  RELEASE (_key);
  RELEASE (_status);
  RELEASE (_editingConfiguration);
  RELEASE (_draft);
  RELEASE (_original);
  RELEASE (_diskData);
  RELEASE (_models);
  RELEASE (_modelSnapshot);
  RELEASE (_keys);
  RELEASE (_path);
  [super dealloc];
}

- (BOOL) fail: (NSString *)message
{
  [_status setStringValue: message];
  return NO;
}

- (NSString *) sourceText
{
  return YCodeProjectSource (_draft);
}

- (NSDictionary *) objects
{
  return [_draft objectForKey: @"objects"];
}

- (NSDictionary *) selectedConfiguration
{
  return [[self objects]
      objectForKey: [[_configuration selectedItem] representedObject]];
}

- (NSMutableDictionary *) selectedSettings
{
  NSMutableDictionary *configuration = (id)[self selectedConfiguration];
  NSMutableDictionary *settings =
      [configuration objectForKey: @"buildSettings"];
  if (!settings && configuration)
    {
      settings = [NSMutableDictionary dictionary];
      [configuration setObject: settings forKey: @"buildSettings"];
    }
  return settings;
}

- (BOOL) reload
{
  if ([_project isDocumentEdited])
    return [self fail: @"Save the project before loading its build settings."];
  if ([[_project buildSystem] isBusy])
    return [self
        fail: @"Stop the active project operation before reloading settings."];
  NSString *path = [[_project projectPath]
      stringByAppendingPathComponent: @"project.pbxproj"];
  NSData *data = [NSData dataWithContentsOfFile: path];
  id raw = data ? YCSettingsParse (AUTORELEASE ([[NSString alloc]
                      initWithData: data
                          encoding: NSUTF8StringEncoding]))
                : nil;
  if (![raw isKindOfClass: [NSDictionary class]]
      || ![[raw objectForKey: @"objects"] isKindOfClass: [NSDictionary class]])
    return [self fail: @"Cannot read the Xcode project property list."];
  id rootID = [raw objectForKey: @"rootObject"];
  if (![rootID isKindOfClass: [NSString class]]
      || ![[[raw objectForKey: @"objects"] objectForKey: rootID]
          isKindOfClass: [NSDictionary class]])
    return [self fail: @"The project has no valid root object."];
  if (![_project readFromURL: [NSURL fileURLWithPath: [_project projectPath]]
                      ofType: @"YCodeXcodeProjectType"
                       error: NULL])
    return [self
        fail:
            @"Cannot reload the project model. Correct the project file before editing settings."];
  NSDictionary *rootObject = [[raw objectForKey: @"objects"]
      objectForKey: [raw objectForKey: @"rootObject"]];
  if (![[rootObject objectForKey: @"targets"] isKindOfClass: [NSArray class]] ||
      [[rootObject objectForKey: @"targets"] count] !=
          [[[_project project] targets] count])
    return [self fail: @"Unsupported target structure in this project."];
  ASSIGN (_modelSnapshot, [_project project]);
  ASSIGN (_path, path);
  ASSIGN (_diskData, data);
  ASSIGN (_draft, raw);
  ASSIGN (_original, YCSettingsCopy (raw));
  [_models removeAllObjects];
  [_scope removeAllItems];
  NSDictionary *objects = [self objects];
  NSDictionary *root =
      [objects objectForKey: [_draft objectForKey: @"rootObject"]];
  NSArray *targets = [root objectForKey: @"targets"];
  NSMutableArray *owners =
      [NSMutableArray arrayWithObject: [_draft objectForKey: @"rootObject"]];
  [owners addObjectsFromArray: targets];
  NSUInteger i;
  for (i = 0; i < [owners count]; i++)
    {
      NSString *identifier = [owners objectAtIndex: i];
      NSDictionary *owner = [objects objectForKey: identifier];
      id model = i == 0
                     ? (id)[_project project]
                     : (id)[[[_project project] targets] objectAtIndex: i - 1];
      [_scope addItemWithTitle: i == 0 ? @"Project"
                                      : [@"Target: "
                                            stringByAppendingString:
                                                [owner objectForKey: @"name"]
                                                    ?: identifier]];
      [[_scope lastItem] setRepresentedObject: identifier];
      NSArray *ids = [[objects
          objectForKey: [owner objectForKey: @"buildConfigurationList"]]
          objectForKey: @"buildConfigurations"];
      NSEnumerator *configs = [ids objectEnumerator];
      NSString *configID;
      while ((configID = [configs nextObject]))
        {
          NSString *name =
              [[objects objectForKey: configID] objectForKey: @"name"];
          XCBuildConfiguration *configuration =
              [[model buildConfigurationList] configurationWithName: name];
          if (configuration)
            [_models setObject: configuration forKey: configID];
        }
    }
  _dirty = _sourceDirty = _pendingOverride = NO;
  [_panel setDocumentEdited: NO];
  [_scope selectItemAtIndex: 0];
  [self scopeChanged: nil];
  [_source setString: [self sourceText]];
  [_status
      setStringValue:
          @"Edit build settings in Form or Advanced. Source edits may change buildSettings dictionaries only."];
  return YES;
}

- (void) show
{
  if (!_draft && ![self reload])
    {
      [_panel makeKeyAndOrderFront: nil];
      return;
    }
  [_panel makeKeyAndOrderFront: nil];
}

- (void) showTarget: (NSString *)identifier
{
  if (!_dirty)
    [self reload];
  [self show];
  if (_dirty || !_draft)
    return;
  NSInteger index = [_scope indexOfItemWithRepresentedObject: identifier];
  if (index >= 0)
    {
      [_scope selectItemAtIndex: index];
      [self scopeChanged: nil];
    }
}

- (void) scopeChanged: (id)sender
{
  if (![self commitPendingOverride])
    {
      [_scope selectItemAtIndex: _scopeIndex];
      return;
    }
  NSString *oldName = [[_configuration titleOfSelectedItem] copy];
  [_configuration removeAllItems];
  NSDictionary *owner =
      [[self objects] objectForKey: [[_scope selectedItem] representedObject]];
  NSArray *ids = [[[self objects]
      objectForKey: [owner objectForKey: @"buildConfigurationList"]]
      objectForKey: @"buildConfigurations"];
  NSEnumerator *configs = [ids objectEnumerator];
  NSString *identifier;
  while ((identifier = [configs nextObject]))
    {
      [_configuration
          addItemWithTitle: [[[self objects] objectForKey: identifier]
                               objectForKey: @"name"]];
      [[_configuration lastItem] setRepresentedObject: identifier];
    }
  if ([oldName length] && [_configuration itemWithTitle: oldName])
    [_configuration selectItemWithTitle: oldName];
  else if ([_configuration numberOfItems])
    [_configuration selectItemAtIndex: 0];
  RELEASE (oldName);
  [self refreshRows];
}

- (void) configurationChanged: (id)sender
{
  if (![self commitPendingOverride])
    {
      [_configuration selectItemAtIndex: _configurationIndex];
      return;
    }
  [self refreshRows];
}

- (NSDictionary *) parentSettings
{
  if ([_scope indexOfSelectedItem] <= 0)
    return nil;
  NSDictionary *root =
      [[self objects] objectForKey: [_draft objectForKey: @"rootObject"]];
  NSArray *ids = [[[self objects]
      objectForKey: [root objectForKey: @"buildConfigurationList"]]
      objectForKey: @"buildConfigurations"];
  NSEnumerator *en = [ids objectEnumerator];
  NSString *identifier;
  while ((identifier = [en nextObject]))
    {
      NSDictionary *config = [[self objects] objectForKey: identifier];
      if ([[config objectForKey: @"name"]
              isEqual: [_configuration titleOfSelectedItem]])
        return [config objectForKey: @"buildSettings"];
    }
  return nil;
}

- (void) refreshRows
{
  if (![self commitPendingOverride])
    return;
  ASSIGN (_editingConfiguration,
          [[_configuration selectedItem] representedObject]);
  _scopeIndex = [_scope indexOfSelectedItem];
  _configurationIndex = [_configuration indexOfSelectedItem];
  NSMutableSet *keys = [NSMutableSet
      setWithArray: [NSArray arrayWithObjects: @"CLANG_ENABLE_OBJC_ARC",
                                             @"PRODUCT_NAME",
                                             @"PRODUCT_BUNDLE_IDENTIFIER",
                                             @"MACH_O_TYPE", @"SDKROOT",
                                             @"ARCHS", @"HEADER_SEARCH_PATHS",
                                             @"LIBRARY_SEARCH_PATHS",
                                             @"FRAMEWORK_SEARCH_PATHS",
                                             @"OTHER_CFLAGS", @"OTHER_LDFLAGS",
                                             @"GCC_PREPROCESSOR_DEFINITIONS",
                                             @"GCC_OPTIMIZATION_LEVEL", nil]];
  if ([_mode indexOfSelectedItem] == 1)
    {
      [keys addObjectsFromArray: [[self selectedSettings] allKeys]
                                    ?: [NSArray array]];
      [keys addObjectsFromArray: [[self parentSettings] allKeys]
                                    ?: [NSArray array]];
    }
  ASSIGN (_keys,
          [[keys allObjects] sortedArrayUsingSelector: @selector (compare:)]);
  [_table reloadData];
  [_table deselectAll: nil];
  NSString *arc =
      [[self selectedSettings] objectForKey: @"CLANG_ENABLE_OBJC_ARC"];
  [_arc selectItemAtIndex: [arc isEqual: @"YES"]  ? 1
                          : [arc isEqual: @"NO"] ? 2
                          : arc                 ? 3
                                                : 0];
  [_key setStringValue: @""];
  [_value setString: @""];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)table
{
  return [_keys count];
}

- (id) tableView: (NSTableView *)table
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row
{
  NSString *key = [_keys objectAtIndex: row];
  NSUInteger index = [[table tableColumns] indexOfObjectIdenticalTo: column];
  if (!index)
    return key;
  id value = [(index == 1 ? [self selectedSettings] : [self parentSettings])
      objectForKey: key];
  return value        ? YCSettingsSource (value)
         : index == 1 ? @"(inherited / default)"
                      : @"—";
}

- (void) tableViewSelectionDidChange: (NSNotification *)notification
{
  if (![self commitPendingOverride])
    return;
  NSInteger row = [_table selectedRow];
  if (row < 0 || (NSUInteger)row >= [_keys count])
    return;
  NSString *key = [_keys objectAtIndex: row];
  id value = [[self selectedSettings] objectForKey: key];
  [_key setStringValue: key];
  BOOL array = [value isKindOfClass: [NSArray class]];
  [_valueType selectItemAtIndex: array ? 1 : 0];
  [_value setString: array ? [value componentsJoinedByString: @"\n"] : [value description] ?: @""];
}

- (void) markDirty
{
  _dirty = YES;
  [_panel setDocumentEdited: YES];
  [_status
      setStringValue:
          @"Draft changed. Save Settings applies changes to the project."];
}

- (BOOL) setSetting: (NSString *)key value: (id)value
{
  if (!_draft || ![self selectedConfiguration] || ![key length]
      || (value && !YCSettingValueValid (value)))
    return
        [self fail: @"Enter a setting name and a string or list of strings."];
  if (value)
    [[self selectedSettings] setObject: YCSettingsCopy (value) forKey: key];
  else
    [[self selectedSettings] removeObjectForKey: key];
  [self markDirty];
  [self refreshRows];
  return YES;
}

- (BOOL) commitPendingOverride
{
  if (!_pendingOverride)
    return YES;
  NSString *key = [_key stringValue];
  if (![key length])
    return [self fail: @"Enter a setting name before applying the value."];
  id value = [_value string];
  if ([_valueType indexOfSelectedItem] == 1)
    value = [value length] ? [value componentsSeparatedByString: @"\n"]
                           : [NSArray array];
  if (!_editingConfiguration)
    return [self fail: @"Select a configuration first."];
  NSMutableDictionary *configuration =
      [[self objects] objectForKey: _editingConfiguration];
  if (!configuration)
    return [self fail: @"Select a configuration before editing settings."];
  NSMutableDictionary *settings =
      [configuration objectForKey: @"buildSettings"];
  if (!settings)
    {
      settings = [NSMutableDictionary dictionary];
      [configuration setObject: settings forKey: @"buildSettings"];
    }
  [settings setObject: YCSettingsCopy (value) forKey: key];
  _pendingOverride = NO;
  [self markDirty];
  return YES;
}

- (void) setOverride: (id)sender
{
  _pendingOverride = YES;
  if ([self commitPendingOverride])
    [self refreshRows];
}

- (void) valueTypeChanged: (id)sender
{
  _pendingOverride = YES;
  [self markDirty];
}

- (void) controlTextDidChange: (NSNotification *)notification
{
  if ([notification object] == _key)
    {
      _pendingOverride = YES;
      [self markDirty];
    }
}

- (void) removeOverride: (id)sender
{
  _pendingOverride = NO;
  [self setSetting: [_key stringValue] value: nil];
}

- (void) arcChanged: (id)sender
{
  if (![self commitPendingOverride])
    return;
  NSInteger index = [_arc indexOfSelectedItem];
  if (index == 3)
    return;
  [self setSetting: @"CLANG_ENABLE_OBJC_ARC"
             value: index == 0   ? nil
                   : index == 1 ? @"YES"
                                : @"NO"];
}

- (BOOL) acceptSource: (NSString *)source
{
  id candidate = YCSettingsParse (source);
  if (![candidate isKindOfClass: [NSDictionary class]]
      || ![[candidate objectForKey: @"objects"]
          isKindOfClass: [NSDictionary class]])
    return [self
        fail:
            @"Invalid project property list. Source changes have been retained for correction."];
  NSMutableDictionary *structure = YCSettingsCopy (candidate);
  NSMutableDictionary *original = YCSettingsCopy (_original);
  NSEnumerator *ids = [_models keyEnumerator];
  NSString *identifier;
  while ((identifier = [ids nextObject]))
    {
      id config =
          [[structure objectForKey: @"objects"] objectForKey: identifier];
      if (![config isKindOfClass: [NSDictionary class]])
        return [self fail: @"Source cannot remove configuration objects."];
      id settings = [config objectForKey: @"buildSettings"];
      if (settings && ![settings isKindOfClass: [NSDictionary class]])
        return [self fail: @"buildSettings must be a dictionary."];
      NSEnumerator *keys = [settings keyEnumerator];
      NSString *key;
      while ((key = [keys nextObject]))
        if (!YCSettingValueValid ([settings objectForKey: key])
            && ![[settings objectForKey: key]
                isEqual: [[[[original objectForKey: @"objects"]
                            objectForKey: identifier]
                            objectForKey: @"buildSettings"] objectForKey: key]])
          return [self
              fail:
                  @"Build-setting values must be strings or lists of strings."];
      [config removeObjectForKey: @"buildSettings"];
      [[[original objectForKey: @"objects"] objectForKey: identifier]
          removeObjectForKey: @"buildSettings"];
    }
  if (![structure isEqual: original])
    return [self
        fail:
            @"Source may edit buildSettings only. Project objects, references and configuration names must be preserved."];
  ASSIGN (_draft, candidate);
  _sourceDirty = NO;
  [self markDirty];
  return YES;
}

- (void) modeChanged: (id)sender
{
  if (!_draft)
    {
      [_mode selectItemAtIndex: 0];
      return;
    }
  if (![self commitPendingOverride])
    {
      [_mode selectItemAtIndex: _modeIndex];
      return;
    }
  if (_sourceDirty && ![self acceptSource: [_source string]])
    {
      [_mode selectItemAtIndex: 2];
      return;
    }
  BOOL source = [_mode indexOfSelectedItem] == 2;
  _modeIndex = [_mode indexOfSelectedItem];
  if (source)
    [_source setString: [self sourceText]];
  [_form setHidden: source];
  [[_source enclosingScrollView] setHidden: !source];
  [_scope setEnabled: !source];
  [_configuration setEnabled: !source];
  [self refreshRows];
}

- (void) textDidChange: (NSNotification *)notification
{
  if ([notification object] == _value)
    {
      _pendingOverride = YES;
      [self markDirty];
    }
  if ([notification object] == _source)
    {
      _sourceDirty = YES;
      [self markDirty];
    }
}

- (BOOL) save
{
  if (!_draft || ![self commitPendingOverride])
    return NO;
  if (_sourceDirty && ![self acceptSource: [_source string]])
    return NO;
  if ([_project project] != _modelSnapshot)
    return [self
        fail:
            @"The open project model changed. Reload settings before saving."];
  NSEnumerator *editors =
      [[[_project editorController] openDocuments] objectEnumerator];
  YCodeEditorDocument *editor;
  while ((editor = [editors nextObject]))
    if ([editor isModified] &&
        [[[editor filePath] stringByStandardizingPath]
            isEqual: [_path stringByStandardizingPath]])
      return [self
          fail:
              @"Save or discard the separate project.pbxproj editor before saving settings."];
  if ([_project isDocumentEdited])
    return [self
        fail:
            @"The project has unsaved structural changes. Save it, then reload settings before applying this draft."];
  if ([[_project buildSystem] isBusy])
    return [self
        fail: @"Stop the active project operation before saving settings."];
  if (![[NSData dataWithContentsOfFile: _path] isEqual: _diskData])
    return [self
        fail:
            @"The project file changed outside this editor. Reload before saving; the draft has been kept."];
  NSString *source = [self sourceText];
  if (![self acceptSource: source])
    return NO;
  NSData *data = [source dataUsingEncoding: NSUTF8StringEncoding];
  if (![data writeToFile: _path atomically: YES])
    return [self
        fail: @"Could not write project.pbxproj. The draft has been kept."];
  NSEnumerator *ids = [_models keyEnumerator];
  NSString *identifier;
  while ((identifier = [ids nextObject]))
    {
      NSDictionary *settings = [[[self objects] objectForKey: identifier]
          objectForKey: @"buildSettings"];
      [[_models objectForKey: identifier]
          setBuildSettings: [NSMutableDictionary
                               dictionaryWithDictionary:
                                   settings ?: [NSDictionary dictionary]]];
    }
  ASSIGN (_diskData, data);
  ASSIGN (_original, YCSettingsParse (source));
  _dirty = _sourceDirty = _pendingOverride = NO;
  [_panel setDocumentEdited: NO];
  [_status setStringValue:
               @"Build settings saved. Changes apply to the next build."];
  return YES;
}

- (void) saveAction: (id)sender
{
  [self save];
}

- (BOOL) canClose
{
  if (!_dirty)
    return YES;
  NSAlert *alert = AUTORELEASE ([NSAlert new]);
  [alert setMessageText: @"Save project build settings?"];
  [alert setInformativeText:
             @"The Project Settings editor contains unsaved changes."];
  [alert addButtonWithTitle: @"Save"];
  [alert addButtonWithTitle: @"Discard"];
  [alert addButtonWithTitle: @"Cancel"];
  NSInteger result = [alert runModal];
  if (result == NSAlertFirstButtonReturn)
    return [self save];
  if (result != NSAlertSecondButtonReturn)
    return NO;
  _dirty = _sourceDirty = _pendingOverride = NO;
  DESTROY (_draft);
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

@end
