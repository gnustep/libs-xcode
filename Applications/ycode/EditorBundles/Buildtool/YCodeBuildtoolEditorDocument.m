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

#import "YCodeEditorDocument.h"
#import "YCodeEditorController.h"
#import "YCodeProject.h"
#import "YCodePreferences.h"
#import "YCodeBuildtoolConfiguration.h"
#import <XCode/XCode.h>

static NSTextField *
YCBuildtoolLabel (NSView *parent, NSString *text, NSRect frame)
{
  NSTextField *label = AUTORELEASE ([[NSTextField alloc] initWithFrame: frame]);
  [label setStringValue: text];
  [label setEditable: NO];
  [label setSelectable: YES];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [parent addSubview: label];
  return label;
}

static NSButton *
YCBuildtoolButton (NSView *parent, NSString *title, NSRect frame, id target,
                   SEL action)
{
  NSButton *button = AUTORELEASE ([[NSButton alloc] initWithFrame: frame]);
  [button setTitle: title];
  [button setBezelStyle: NSRoundedBezelStyle];
  [button setTarget: target];
  [button setAction: action];
  [parent addSubview: button];
  return button;
}

static NSTableView *
YCBuildtoolTable (NSView *parent, NSRect frame, NSArray *titles, id owner)
{
  NSScrollView *scroll
      = AUTORELEASE ([[NSScrollView alloc] initWithFrame: frame]);
  [scroll setHasVerticalScroller: YES];
  [scroll setHasHorizontalScroller: YES];
  [scroll setBorderType: NSBezelBorder];
  NSTableView *table
      = AUTORELEASE ([[NSTableView alloc] initWithFrame: [scroll bounds]]);
  NSUInteger i;
  for (i = 0; i < [titles count]; i++)
    {
      NSTableColumn *column = AUTORELEASE ([[NSTableColumn alloc]
          initWithIdentifier: i == 0 ? @"key" : @"value"]);
      [[column headerCell] setStringValue: [titles objectAtIndex: i]];
      [column setWidth: (frame.size.width - 22) / [titles count]];
      [table addTableColumn: column];
    }
  [table setDataSource: owner];
  [table setDelegate: owner];
  [scroll setDocumentView: table];
  [parent addSubview: scroll];
  return table;
}

/* A flipped document view keeps the form at the top of the viewport,
   including when the editor is taller than the fixed-size form. */
@interface YCodeBuildtoolCanvas : NSView
@end

@implementation YCodeBuildtoolCanvas
- (BOOL) isFlipped
{
  return YES;
}

@end

@interface YCodeBuildtoolEditorDocument
    : YCodeEditorDocument <NSTextFieldDelegate>
{
  NSScrollView *_root;
  NSView *_canvas;
  NSView *_form;
  NSScrollView *_sourceScroll;
  NSTextView *_source;
  NSPopUpButton *_mode;
  NSComboBox *_scopeField;
  NSPopUpButton *_category;
  NSTextField *_search;
  NSTableView *_settingsTable;
  NSTextField *_title;
  NSTextField *_help;
  NSTextField *_origin;
  NSTextField *_status;
  NSComboBox *_field;
  NSPopUpButton *_choices;
  NSTableView *_valuesTable;
  NSView *_valuesScroll;
  NSButton *_add;
  NSButton *_remove;
  NSButton *_browse;
  NSButton *_reset;
  NSMutableDictionary *_configuration;
  NSArray *_settings;
  NSMutableArray *_visibleSettings;
  NSMutableArray *_rows;
  NSDictionary *_selected;
  NSString *_scope;
  NSData *_diskData;
  NSPropertyListFormat _format;
  BOOL _updating;
  BOOL _draftDirty;
  BOOL _sourceMode;
  BOOL _sourceDirty;
}

- (void) changeMode: (id)sender;
- (void) refreshSettings;
- (void) showSetting;
- (BOOL) commitDraft;
- (BOOL) commitSource;
- (void) updateScopeSuggestions;
- (BOOL) setBuildtoolValue: (id)value
                   forKey: (NSString *)key
                    scope: (NSString *)scope
                    error: (NSString **)error;
@end

@implementation YCodeBuildtoolEditorDocument
+ (NSString *) editorIdentifier
{
  return @"buildtool";
}

+ (NSString *) editorKind
{
  return @"buildtool";
}

+ (NSInteger) editorPriority
{
  return 400;
}

+ (BOOL) canOpenFilePath: (NSString *)path
{
  return [[path lastPathComponent] isEqualToString: @"buildtool.plist"];
}

- (BOOL) isEditable
{
  return YES;
}

- (NSView *) editorView
{
  return _root;
}

- (id) initWithFilePath: (NSString *)path
{
  self = [super initWithFilePath: path];
  if (self)
    {
      _settings = [[YCodeBuildtoolConfiguration settings] retain];
      _visibleSettings = [NSMutableArray new];
      _rows = [NSMutableArray new];
      _configuration = [NSMutableDictionary new];
      _scope = [@"" copy];
      _format = NSPropertyListOpenStepFormat;
      _root = [[NSScrollView alloc] initWithFrame: NSMakeRect (0, 0, 900, 650)];
      [_root setHasVerticalScroller: YES];
      [_root setHasHorizontalScroller: YES];
      [_root setAutohidesScrollers: YES];
      [_root setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      _canvas = AUTORELEASE ([[YCodeBuildtoolCanvas alloc]
          initWithFrame: NSMakeRect (0, 0, 880, 630)]);
      [_root setDocumentView: _canvas];
      YCBuildtoolLabel (_canvas, @"Buildtool Configuration",
                        NSMakeRect (12, 11, 320, 24));
      _mode = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (700, 10, 165, 30)
              pullsDown: NO]);
      [_mode addItemsWithTitles: [NSArray
                                    arrayWithObjects: @"Form", @"Source", nil]];
      [_mode setTarget: self];
      [_mode setAction: @selector (changeMode:)];
      [_canvas addSubview: _mode];
      YCBuildtoolLabel (
          _canvas, @"Target (blank = project):", NSMakeRect (12, 48, 195, 24));
      _scopeField = AUTORELEASE (
          [[NSComboBox alloc] initWithFrame: NSMakeRect (210, 45, 325, 28)]);
      [_canvas addSubview: _scopeField];
      YCBuildtoolButton (_canvas, @"Use scope", NSMakeRect (545, 45, 115, 30),
                         self, @selector (changeScope:));
      _form = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 80, 880, 480)]);
      [_canvas addSubview: _form];
      _category = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (12, 440, 240, 30)
              pullsDown: NO]);
      [_category
          addItemsWithTitles: [NSArray
                                 arrayWithObjects: @"All Settings", @"General",
                                                  @"Search Paths", @"Linking",
                                                  @"Source Files", @"Compiler",
                                                  @"Scripts", @"Advanced",
                                                  nil]];
      [_category setTarget: self];
      [_category setAction: @selector (filterSettings:)];
      [_form addSubview: _category];
      _search = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (12, 402, 240, 26)]);
      [[_search cell] setPlaceholderString: @"Search settings (Return)"];
      [_search setTarget: self];
      [_search setAction: @selector (filterSettings:)];
      [_form addSubview: _search];
      _settingsTable
          = YCBuildtoolTable (_form, NSMakeRect (12, 12, 240, 380),
                              [NSArray arrayWithObject: @"Setting"], self);
      [[[_settingsTable tableColumns] objectAtIndex: 0] setEditable: NO];
      _title = YCBuildtoolLabel (_form, @"", NSMakeRect (270, 438, 595, 30));
      [_title setFont: [NSFont boldSystemFontOfSize: 16]];
      _help = YCBuildtoolLabel (_form, @"", NSMakeRect (270, 333, 595, 100));
      _origin = YCBuildtoolLabel (_form, @"", NSMakeRect (270, 290, 595, 40));
      _field = AUTORELEASE (
          [[NSComboBox alloc] initWithFrame: NSMakeRect (270, 250, 595, 28)]);
      [_field setDelegate: self];
      [_field setTarget: self];
      [_field setAction: @selector (applyEntry:)];
      [_form addSubview: _field];
      _choices = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (270, 250, 350, 30)
              pullsDown: NO]);
      [_choices setTarget: self];
      [_choices setAction: @selector (choiceChanged:)];
      [_form addSubview: _choices];
      _valuesTable = YCBuildtoolTable (
          _form, NSMakeRect (270, 65, 595, 215),
          [NSArray arrayWithObjects: @"Entry / Original", @"Replacement", nil],
          self);
      _valuesScroll = [_valuesTable enclosingScrollView];
      _add = YCBuildtoolButton (_form, @"Add", NSMakeRect (270, 22, 70, 30),
                                self, @selector (addRow:));
      _remove
          = YCBuildtoolButton (_form, @"Remove", NSMakeRect (345, 22, 90, 30),
                               self, @selector (removeRow:));
      _browse = YCBuildtoolButton (_form, @"Choose…",
                                   NSMakeRect (440, 22, 100, 30), self,
                                   @selector (browse:));
      _reset = YCBuildtoolButton (_form, @"Use default",
                                  NSMakeRect (670, 22, 195, 30), self,
                                  @selector (resetEntry:));
      _sourceScroll
          = AUTORELEASE ([[NSScrollView alloc] initWithFrame: [_form frame]]);
      [_sourceScroll setHasVerticalScroller: YES];
      [_sourceScroll setBorderType: NSBezelBorder];
      _source = AUTORELEASE (
          [[NSTextView alloc] initWithFrame: NSMakeRect (0, 0, 850, 480)]);
      [_source setRichText: NO];
      [_source setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [_source setDelegate: self];
      [_source setVerticallyResizable: YES];
      [_source setMaxSize: NSMakeSize (850, 1e7)];
      [[_source textContainer] setWidthTracksTextView: YES];
      [_sourceScroll setDocumentView: _source];
      [_canvas addSubview: _sourceScroll];
      [_sourceScroll setHidden: YES];
      _status = YCBuildtoolLabel (_canvas, @"", NSMakeRect (12, 567, 600, 55));
      [_status setTextColor: [NSColor redColor]];
      YCBuildtoolButton (_canvas, @"Revert", NSMakeRect (655, 576, 100, 32),
                         self, @selector (revert:));
      YCBuildtoolButton (_canvas, @"Save", NSMakeRect (765, 576, 100, 32),
                         self, @selector (save:));
      [self refreshSettings];
      if ([YCodePreferences buildtoolSourceEnabled])
        {
          [_mode selectItemAtIndex: 1];
          [self changeMode: _mode];
        }
    }
  return self;
}

- (void) dealloc
{
  [_source setDelegate: nil];
  [_field setDelegate: nil];
  [_settingsTable setDelegate: nil];
  [_settingsTable setDataSource: nil];
  [_valuesTable setDelegate: nil];
  [_valuesTable setDataSource: nil];
  RELEASE (_root);
  RELEASE (_configuration);
  RELEASE (_settings);
  RELEASE (_visibleSettings);
  RELEASE (_rows);
  RELEASE (_selected);
  RELEASE (_scope);
  RELEASE (_diskData);
  [super dealloc];
}

- (void) setEditorController: (YCodeEditorController *)controller
{
  [super setEditorController: controller];
  [self updateScopeSuggestions];
}

- (void) updateScopeSuggestions
{
  NSMutableSet *names = [NSMutableSet set];
  NSEnumerator *en = [_configuration keyEnumerator];
  NSString *key;
  while ((key = [en nextObject]))
    if (![YCodeBuildtoolConfiguration settingForKey: key] &&
        [[_configuration objectForKey: key] isKindOfClass: [NSDictionary class]])
      [names addObject: key];
  en = [[[[_editorController project] project] targets] objectEnumerator];
  id target;
  while ((target = [en nextObject]))
    if ([target name])
      [names addObject: [target name]];
  id currentScope = [_configuration objectForKey: _scope];
  if ([_scope length] && currentScope
      && ![currentScope isKindOfClass: [NSDictionary class]])
    ASSIGNCOPY (_scope, @"");
  [_scopeField removeAllItems];
  [_scopeField addItemsWithObjectValues: [[names allObjects]
                                            sortedArrayUsingSelector: @selector
                                            (compare:)]];
  [_scopeField setStringValue: _scope];
}

- (NSDictionary *) scopeDictionary
{
  id dictionary =
      [_scope length] ? [_configuration objectForKey: _scope] : _configuration;
  return [dictionary isKindOfClass: [NSDictionary class]] ? dictionary : nil;
}

- (BOOL) setBuildtoolValue: (id)value
                   forKey: (NSString *)key
                    scope: (NSString *)scope
                    error: (NSString **)error
{
  NSDictionary *setting = [YCodeBuildtoolConfiguration settingForKey: key];
  NSString *message =
      [YCodeBuildtoolConfiguration validationErrorForValue: value
                                                   setting: setting];
  if ([scope length] && ![[setting objectForKey: @"scope"] boolValue])
    message
        = @"This setting is only read at project scope. Use Source to preserve legacy overrides.";
  id oldScope = [_configuration objectForKey: scope];
  if ([scope length]
      && ([YCodeBuildtoolConfiguration settingForKey: scope]
          || (oldScope && ![oldScope isKindOfClass: [NSDictionary class]])))
    message = @"That target name conflicts with an existing project entry.";
  if (message)
    {
      if (error)
        *error = message;
      return NO;
    }
  NSMutableDictionary *destination = _configuration;
  if ([scope length])
    {
      destination = oldScope ? [[oldScope mutableCopy] autorelease]
                             : [NSMutableDictionary dictionary];
      [_configuration setObject: destination forKey: scope];
    }
  if (value)
    [destination setObject: value forKey: key];
  else
    [destination removeObjectForKey: key];
  [self setModified: YES];
  return YES;
}

- (void) refreshSettings
{
  _updating = YES;
  [_visibleSettings removeAllObjects];
  NSString *category = [_category titleOfSelectedItem];
  NSString *search = [_search stringValue];
  NSEnumerator *en = [_settings objectEnumerator];
  NSDictionary *setting;
  while ((setting = [en nextObject]))
    {
      if ([_scope length] && ![[setting objectForKey: @"scope"] boolValue])
        continue;
      if (![category isEqual: @"All Settings"]
          && ![[setting objectForKey: @"category"] isEqual: category])
        continue;
      NSString *text = [NSString
          stringWithFormat: @"%@ %@ %@", [setting objectForKey: @"key"],
                           [setting objectForKey: @"label"],
                           [setting objectForKey: @"help"]];
      if ([search length] &&
          [text rangeOfString: search options: NSCaseInsensitiveSearch].location
              == NSNotFound)
        continue;
      [_visibleSettings addObject: setting];
    }
  [_settingsTable reloadData];
  NSInteger row
      = _selected ? [_visibleSettings indexOfObject: _selected] : NSNotFound;
  if (row == NSNotFound)
    row = [_visibleSettings count] ? 0 : -1;
  if (row >= 0)
    [_settingsTable selectRowIndexes: [NSIndexSet indexSetWithIndex: row]
                byExtendingSelection: NO];
  else
    [_settingsTable deselectAll: nil];
  ASSIGN (_selected, row >= 0 ? [_visibleSettings objectAtIndex: row] : nil);
  _updating = NO;
  [self showSetting];
}

- (void) showSetting
{
  _updating = YES;
  _draftDirty = NO;
  NSString *key = [_selected objectForKey: @"key"];
  NSString *kind = [_selected objectForKey: @"kind"];
  id local = key ? [[self scopeDictionary] objectForKey: key] : nil;
  id value = local;
  if (key && !value && [_scope length])
    value = [_configuration objectForKey: key];
  BOOL list = [kind isEqual: @"list"];
  BOOL map = [kind isEqual: @"map"];
  BOOL choice = [kind isEqual: @"choice"];
  BOOL editable = _selected && ![kind isEqual: @"unsupported"];
  [_title setStringValue: [_selected objectForKey: @"label"]
                             ?: @"No matching settings"];
  [_help
      setStringValue:
          _selected
              ? [NSString stringWithFormat: @"Key: %@\n%@", key,
                                           [_selected objectForKey: @"help"]]
              : @"Unknown entries and custom dictionaries remain available in Source."];
  [_origin
      setStringValue:
          local
              ? ([_scope length]
                     ? @"Target override. Lists and mappings replace the project value."
                     : @"Explicit project value.")
              : ([_scope length]
                     ? @"Using project value. Editing creates a target override."
                     : @"Unset: using buildtool defaults.")];
  [_field setHidden: !editable || map || choice];
  [_valuesScroll setFrame: NSMakeRect (270, 65, 595, list ? 175 : 215)];
  [_choices setHidden: !choice];
  [_valuesScroll setHidden: !(list || map)];
  [_add setHidden: !(list || map)];
  [_remove setHidden: !(list || map)];
  [_browse setHidden: ![_selected objectForKey: @"browse"]];
  [_reset setEnabled: editable];
  [_reset setTitle: [_scope length] ? @"Use project value" : @"Use default"];
  [_field removeAllItems];
  [_field addItemsWithObjectValues: [_selected objectForKey: @"suggestions"]
                                       ?: [NSArray array]];
  [_field setStringValue: !list && value ? [value description] : @""];
  [[_field cell]
      setPlaceholderString: list ? @"New entry (Add or Save)" : @"Enter value"];
  if (list && [[_selected objectForKey: @"suggest"] isEqual: @"targets"])
    {
      NSEnumerator *en =
          [[[[_editorController project] project] targets] objectEnumerator];
      id target;
      while ((target = [en nextObject]))
        if ([target name])
          [_field addItemWithObjectValue: [target name]];
    }
  if ([key isEqual: @"skippedSource"])
    {
      NSEnumerator *en =
          [[[_editorController project] projectFileEntries] objectEnumerator];
      NSDictionary *entry;
      while ((entry = [en nextObject]))
        if ([entry objectForKey: @"path"])
          [_field addItemWithObjectValue: [entry objectForKey: @"path"]];
    }
  [_choices removeAllItems];
  [_choices addItemsWithTitles: [_selected objectForKey: @"choices"]
                                   ?: [NSArray array]];
  if (choice)
    [_choices selectItemWithTitle: value ?: @"linear"];
  [_rows removeAllObjects];
  if (list && [value isKindOfClass: [NSArray class]])
    {
      NSEnumerator *en = [value objectEnumerator];
      id item;
      while ((item = [en nextObject]))
        [_rows addObject: [NSMutableDictionary
                             dictionaryWithObject: [item description]
                                           forKey: @"key"]];
    }
  if (map && [value isKindOfClass: [NSDictionary class]])
    {
      NSEnumerator *en = [[[value allKeys]
          sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
      NSString *name;
      while ((name = [en nextObject]))
        [_rows
            addObject: [NSMutableDictionary
                          dictionaryWithObjectsAndKeys: name, @"key",
                                                       [[value
                                                           objectForKey: name]
                                                           description],
                                                       @"value", nil]];
    }
  NSTableColumn *replacement = [[_valuesTable tableColumns] objectAtIndex: 1];
  [replacement setHidden: !map];
  [[[_valuesTable tableColumns] objectAtIndex: 0] setWidth: map ? 280 : 565];
  [_valuesTable reloadData];
  NSString *error =
      [YCodeBuildtoolConfiguration validationErrorForValue: value
                                                   setting: _selected];
  [_status setStringValue: error ?: @""];
  _updating = NO;
}

- (BOOL) commitDraft
{
  // End an active table cell edit before reading the draft rows.
  [[_root window] makeFirstResponder: _root];
  if (!_draftDirty || !_selected)
    return YES;
  NSString *kind = [_selected objectForKey: @"kind"];
  id value = [_field stringValue];
  if ([kind isEqual: @"choice"])
    value = [_choices titleOfSelectedItem];
  if ([kind isEqual: @"list"] || [kind isEqual: @"map"])
    {
      if ([kind isEqual: @"list"] && [[_field stringValue] length])
        {
          [_rows addObject: [NSMutableDictionary
                               dictionaryWithObject: [_field stringValue]
                                             forKey: @"key"]];
          [_field setStringValue: @""];
          [_valuesTable reloadData];
        }
      NSMutableArray *array = [NSMutableArray array];
      NSMutableDictionary *map = [NSMutableDictionary dictionary];
      NSEnumerator *en = [_rows objectEnumerator];
      NSDictionary *row;
      while ((row = [en nextObject]))
        {
          NSString *key = [row objectForKey: @"key"];
          if ([kind isEqual: @"map"])
            {
              if ([map objectForKey: key])
                {
                  [_status
                      setStringValue:
                          @"Mapping keys must be unique. Change or remove the duplicate row."];
                  return NO;
                }
              [map setObject: [row objectForKey: @"value"] ?: @"" forKey: key];
            }
          [array addObject: key];
        }
      value = [kind isEqual: @"map"] ? (id)map : (id)array;
    }
  NSString *error = nil;
  if (![self setBuildtoolValue: value
                        forKey: [_selected objectForKey: @"key"]
                         scope: _scope
                         error: &error])
    {
      [_status setStringValue: error];
      return NO;
    }
  _draftDirty = NO;
  [_status setStringValue: @""];
  [_origin setStringValue: [_scope length] ? @"Explicit target override."
                                          : @"Explicit project value."];
  return YES;
}

- (void) filterSettings: (id)sender
{
  if ([self commitDraft])
    [self refreshSettings];
}

- (void) changeScope: (id)sender
{
  if (_sourceMode)
    {
      [_status
          setStringValue:
              @"Source edits the whole file. Switch to Form to select a target scope."];
      return;
    }
  if (![self commitDraft])
    return;
  NSString *scope = [_scopeField stringValue];
  id value = [_configuration objectForKey: scope];
  if ([scope length]
      && ([YCodeBuildtoolConfiguration settingForKey: scope]
          || (value && ![value isKindOfClass: [NSDictionary class]])))
    {
      [_status
          setStringValue:
              @"That target name conflicts with a project entry. Choose another name."];
      return;
    }
  ASSIGNCOPY (_scope, scope);
  [_category selectItemAtIndex: 0];
  [self refreshSettings];
}

- (void) applyEntry: (id)sender
{
  [self commitDraft];
}

- (void) choiceChanged: (id)sender
{
  _draftDirty = YES;
  [self setModified: YES];
  [self commitDraft];
}

- (void) controlTextDidChange: (NSNotification *)notification
{
  if (!_updating
      && ([notification object] == _field ||
          [notification object] == _valuesTable))
    {
      _draftDirty = YES;
      [self setModified: YES];
    }
}

- (void) comboBoxSelectionDidChange: (NSNotification *)notification
{
  if (!_updating && [notification object] == _field)
    {
      _draftDirty = YES;
      [self setModified: YES];
    }
}

- (void) textDidChange: (NSNotification *)notification
{
  if (!_updating && [notification object] == _source)
    {
      _sourceDirty = YES;
      [self setModified: YES];
    }
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)table
{
  return table == _settingsTable ? [_visibleSettings count] : [_rows count];
}

- (id) tableView: (NSTableView *)table
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row
{
  if (table == _settingsTable)
    return [[_visibleSettings objectAtIndex: row] objectForKey: @"label"];
  return [[_rows objectAtIndex: row] objectForKey: [column identifier]] ?: @"";
}

- (void) tableView: (NSTableView *)table
    setObjectValue: (id)value
    forTableColumn: (NSTableColumn *)column
               row: (NSInteger)row
{
  if (table != _valuesTable)
    return;
  [[_rows objectAtIndex: row] setObject: value ?: @""
                                forKey: [column identifier]];
  _draftDirty = YES;
  [self setModified: YES];
}

- (BOOL) selectionShouldChangeInTableView: (NSTableView *)table
{
  return _updating || table != _settingsTable || [self commitDraft];
}

- (void) tableViewSelectionDidChange: (NSNotification *)notification
{
  if (_updating || [notification object] != _settingsTable)
    return;
  NSInteger row = [_settingsTable selectedRow];
  ASSIGN (_selected, row >= 0 ? [_visibleSettings objectAtIndex: row] : nil);
  [self showSetting];
}

- (void) addRow: (id)sender
{
  [[_root window] makeFirstResponder: _root];
  [_rows
      addObject: [NSMutableDictionary
                    dictionaryWithObjectsAndKeys: ([[_selected
                                                      objectForKey: @"kind"]
                                                      isEqual: @"list"]
                                                      ? [_field stringValue]
                                                      : @""),
                                                 @"key", @"", @"value", nil]];
  [_field setStringValue: @""];
  _draftDirty = YES;
  [self setModified: YES];
  [_valuesTable reloadData];
  [_valuesTable
          selectRowIndexes: [NSIndexSet indexSetWithIndex: [_rows count] - 1]
      byExtendingSelection: NO];
  [_valuesTable editColumn: 0 row: [_rows count] - 1 withEvent: nil select: YES];
}

- (void) removeRow: (id)sender
{
  [[_root window] makeFirstResponder: _root];
  NSInteger row = [_valuesTable selectedRow];
  if (row >= 0)
    {
      [_rows removeObjectAtIndex: row];
      _draftDirty = YES;
      [self setModified: YES];
      [_valuesTable reloadData];
    }
}

- (void) resetEntry: (id)sender
{
  [[_root window] makeFirstResponder: _root];
  [self setBuildtoolValue: nil
                   forKey: [_selected objectForKey: @"key"]
                    scope: _scope
                    error: NULL];
  [self showSetting];
}

- (void) browse: (id)sender
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  BOOL directory = [[_selected objectForKey: @"browse"] isEqual: @"directory"];
  [panel setCanChooseDirectories: directory];
  [panel setCanChooseFiles: !directory];
  [panel setAllowsMultipleSelection: NO];
  if ([panel runModal] != NSOKButton)
    return;
  NSString *path = [[panel URL] path];
  if ([[_selected objectForKey: @"kind"] isEqual: @"list"])
    {
      [_rows addObject: [NSMutableDictionary dictionaryWithObject: path
                                                          forKey: @"key"]];
      [_valuesTable reloadData];
    }
  else
    [_field setStringValue: path];
  _draftDirty = YES;
  [self setModified: YES];
}

- (NSString *) sourceForConfiguration
{
  // XML can represent unknown dates, data and booleans without losing types.
  NSData *data = [NSPropertyListSerialization
      dataWithPropertyList: _configuration
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: NULL];
  return data ? AUTORELEASE ([[NSString alloc]
                    initWithData: data
                        encoding: NSUTF8StringEncoding])
              : @"";
}

- (BOOL) commitSource
{
  if (!_sourceDirty)
    return YES;
  NSString *error = nil;
  NSPropertyListFormat format;
  NSMutableDictionary *dictionary = [YCodeBuildtoolConfiguration
      dictionaryFromData: [[_source string]
                             dataUsingEncoding: NSUTF8StringEncoding]
                  format: &format
                   error: &error];
  if (dictionary)
    error =
        [YCodeBuildtoolConfiguration validationErrorForDictionary: dictionary];
  if (error || !dictionary)
    {
      [_status setStringValue: error ?: @"Invalid property list."];
      return NO;
    }
  ASSIGN (_configuration, dictionary);
  _format = format;
  _sourceDirty = NO;
  return YES;
}

- (void) changeMode: (id)sender
{
  BOOL source = [_mode indexOfSelectedItem] == 1;
  if (source == _sourceMode)
    return;
  if (source ? ![self commitDraft] : ![self commitSource])
    {
      [_mode selectItemAtIndex: _sourceMode ? 1 : 0];
      return;
    }
  _sourceMode = source;
  _updating = YES;
  if (source)
    [_source setString: [self sourceForConfiguration]];
  _updating = NO;
  [_sourceScroll setHidden: !source];
  [_form setHidden: source];
  [_scopeField setEnabled: !source];
  if (!source)
    {
      [self updateScopeSuggestions];
      [self refreshSettings];
    }
  else
    [_status
        setStringValue:
            @"Source shows the entire file, including unknown and unsupported entries."];
}

- (NSString *) content
{
  return _sourceMode ? [_source string] : [self sourceForConfiguration];
}

- (void) setContent: (NSString *)content
{
  _updating = YES;
  [_source setString: content ?: @""];
  _updating = NO;
  _sourceDirty = YES;
  _sourceMode = YES;
  [_mode selectItemAtIndex: 1];
  [_form setHidden: YES];
  [_sourceScroll setHidden: NO];
  [_scopeField setEnabled: NO];
  [self setModified: YES];
}

- (BOOL) loadFromFile
{
  NSData *data = [NSData dataWithContentsOfFile: _filePath];
  if (!data)
    return NO;
  NSString *error = nil;
  NSPropertyListFormat format = NSPropertyListOpenStepFormat;
  NSMutableDictionary *dictionary =
      [YCodeBuildtoolConfiguration dictionaryFromData: data
                                               format: &format
                                                error: &error];
  if (!dictionary)
    {
      NSString *text
          = AUTORELEASE ([[NSString alloc] initWithData: data
                                               encoding: NSUTF8StringEncoding]);
      if (!text)
        return NO;
      [self setContent: text];
      [_status setStringValue: error];
    }
  else
    {
      ASSIGN (_configuration, dictionary);
      _format = format;
      _draftDirty = NO;
      _sourceDirty = NO;
      if (_sourceMode)
        {
          _updating = YES;
          [_source setString: [self sourceForConfiguration]];
          _updating = NO;
        }
      [self updateScopeSuggestions];
      [self refreshSettings];
      [_status setStringValue: [YCodeBuildtoolConfiguration
                                  validationErrorForDictionary: dictionary]
                                  ?: @""];
    }
  ASSIGN (_diskData, data);
  ASSIGN (_lastModified,
          [[[NSFileManager defaultManager] attributesOfItemAtPath: _filePath
                                                            error: NULL]
              fileModificationDate]);
  [self setModified: NO];
  return YES;
}

- (void) checkForExternalChanges
{
  NSData *data = [NSData dataWithContentsOfFile: _filePath];
  BOOL changed = _diskData && ![_diskData isEqual: data];
  if (changed != _externalChange)
    {
      _externalChange = changed;
      [[NSNotificationCenter defaultCenter]
          postNotificationName: @"YCodeFileModificationDidChange"
                        object: _editorController];
    }
}

- (BOOL) writeContentsToFile
{
  if (_sourceMode ? ![self commitSource] : ![self commitDraft])
    return NO;
  NSString *error = [YCodeBuildtoolConfiguration
      validationErrorForDictionary: _configuration];
  if (error)
    {
      [_status setStringValue: error];
      return NO;
    }
  NSError *serializationError = nil;
  NSData *data =
      [NSPropertyListSerialization dataWithPropertyList: _configuration
                                                 format: _format
                                                options: 0
                                                  error: &serializationError];
  if (!data || ![data writeToFile: _filePath atomically: YES])
    {
      [_status
          setStringValue:
              [serializationError localizedDescription]
                  ?: @"Could not save the property list. Check the file permissions."];
      return NO;
    }
  ASSIGN (_diskData, data);
  [_status setStringValue: @"Saved."];
  return YES;
}

- (void) save: (id)sender
{
  [self saveToFile];
}

- (void) revert: (id)sender
{
  [self reloadFromFile];
}

@end
