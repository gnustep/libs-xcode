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
#import "YCodeToolbarController.h"
#import <XCode/XCScheme.h>
#import "YCodeWindowControllerPrivate.h"
#import "YCodeProject.h"
#import "YCodeSyntaxHighlighter.h"
#import "YCodeControlIcons.h"

/* AppKit no longer inserts separator items; use a fixed space instead. */
#ifdef GNUSTEP
#define YCodeToolbarSeparatorItemIdentifier NSToolbarSeparatorItemIdentifier
#else
#define YCodeToolbarSeparatorItemIdentifier NSToolbarSpaceItemIdentifier
#endif

/* Custom toolbar views need their enabled state refreshed during validation,
   including after cancellation has finished draining the task's output. */
@interface YCodeTargetToolbarItem : NSToolbarItem
@end
@implementation YCodeTargetToolbarItem
- (void) validate
{
  [super validate];
  [(NSPopUpButton *)[self view]
      setEnabled: [[self target] validateToolbarItem: self]];
}

@end

@implementation YCodeToolbarController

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
  [_toolbar setDelegate: nil];
  RELEASE (_toolbar);
  [super dealloc];
}

- (void) setupToolbar
{
  if (!_toolbar)
    {
      _toolbar = [[NSToolbar alloc] initWithIdentifier: @"YCodeMainToolbar"];
      [_toolbar setDelegate: self];
      [_toolbar setAllowsUserCustomization: YES];
      [_toolbar setAutosavesConfiguration: YES];
      [[_owner window] setToolbar: _toolbar];
      if (![[NSUserDefaults standardUserDefaults]
              boolForKey: @"YCodeTargetToolbarItemAdded"])
        {
          BOOL found = NO;
          NSEnumerator *enumerator = [[_toolbar items] objectEnumerator];
          NSToolbarItem *item;
          while ((item = [enumerator nextObject]) != nil)
            if ([[item itemIdentifier] isEqual: @"scheme"])
              found = YES;
          if (!found)
            [_toolbar insertItemWithItemIdentifier: @"scheme"
                                           atIndex: MIN (3, [[_toolbar items]
                                                               count])];
          [[NSUserDefaults standardUserDefaults]
              setBool: YES
               forKey: @"YCodeTargetToolbarItemAdded"];
        }
      // Migrate the target selector's position once, preserving other custom items.
      if (![[NSUserDefaults standardUserDefaults]
              boolForKey: @"YCodeTargetToolbarAfterSeparator"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          NSUInteger targetIndex = [identifiers indexOfObject: @"scheme"];
          if (targetIndex != NSNotFound)
            [_toolbar removeItemAtIndex: targetIndex];
          identifiers = [[_toolbar items] valueForKey: @"itemIdentifier"];
          NSUInteger separatorIndex =
              [identifiers indexOfObject: YCodeToolbarSeparatorItemIdentifier];
          if (separatorIndex == NSNotFound)
            {
              separatorIndex = [identifiers count];
              [_toolbar insertItemWithItemIdentifier:
                            YCodeToolbarSeparatorItemIdentifier
                                             atIndex: separatorIndex];
            }
          [_toolbar insertItemWithItemIdentifier: @"scheme"
                                         atIndex: separatorIndex + 1];
#ifdef GNUSTEP
          // GNUstep saves removals but not programmatic insertions.
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [[NSUserDefaults standardUserDefaults]
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [[NSUserDefaults standardUserDefaults]
              setObject: configuration
                 forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [[NSUserDefaults standardUserDefaults]
              setBool: YES
               forKey: @"YCodeTargetToolbarAfterSeparator"];
          [[NSUserDefaults standardUserDefaults] synchronize];
        }
      // Add Build to older saved layouts once; subsequent customization is respected.
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      if (![defaults boolForKey: @"YCodeBuildToolbarItemAdded"])
        {
          NSArray *items = [_toolbar items];
          NSUInteger index, insertionIndex = 0;
          BOOL hasBuild = NO;
          for (index = 0; index < [items count]; index++)
            {
              NSString *identifier =
                  [[items objectAtIndex: index] itemIdentifier];
              if ([identifier isEqualToString: @"build"])
                hasBuild = YES;
              if ([identifier isEqualToString: @"run"])
                insertionIndex = index;
            }
          if (!hasBuild)
            [_toolbar insertItemWithItemIdentifier: @"build"
                                           atIndex: insertionIndex];
          [defaults setBool: YES forKey: @"YCodeBuildToolbarItemAdded"];
        }
      if (![defaults boolForKey: @"YCodeCleanAndStepToolbarItemsAdded"])
        {
          NSArray *newItems = [NSArray
              arrayWithObjects: @"clean", @"stepInto", @"stepOut", nil];
          NSArray *anchors =
              [NSArray arrayWithObjects: @"build", @"next", @"stepInto", nil];
          NSUInteger i;
          for (i = 0; i < [newItems count]; i++)
            {
              NSArray *identifiers =
                  [[_toolbar items] valueForKey: @"itemIdentifier"];
              if ([identifiers containsObject: [newItems objectAtIndex: i]])
                continue;
              NSUInteger index =
                  [identifiers indexOfObject: [anchors objectAtIndex: i]];
              if (index == NSNotFound)
                index = [identifiers
                    indexOfObject: YCodeToolbarSeparatorItemIdentifier];
              else if (i > 0)
                index++;
              if (index == NSNotFound)
                index = [identifiers count];
              [_toolbar insertItemWithItemIdentifier: [newItems objectAtIndex: i]
                                             atIndex: index];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeCleanAndStepToolbarItemsAdded"];
          [defaults synchronize];
        }
      if (![defaults boolForKey: @"YCodeArchitectureToolbarItemAdded"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          if (![identifiers containsObject: @"architecture"])
            {
              NSUInteger index = [identifiers indexOfObject: @"scheme"];
              [_toolbar insertItemWithItemIdentifier: @"architecture"
                                             atIndex: index == NSNotFound
                                                         ? [identifiers count]
                                                         : index + 1];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeArchitectureToolbarItemAdded"];
          [defaults synchronize];
        }
      if (![defaults boolForKey: @"YCodeBuildStatusToolbarItemAdded"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          if (![identifiers containsObject: @"buildStatus"])
            {
              NSUInteger index = [identifiers indexOfObject: @"architecture"];
              index = index == NSNotFound ? [identifiers count] : index + 1;
              [_toolbar insertItemWithItemIdentifier: @"buildStatus"
                                             atIndex: index];
              [_toolbar insertItemWithItemIdentifier:
                            YCodeToolbarSeparatorItemIdentifier
                                             atIndex: index + 1];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeBuildStatusToolbarItemAdded"];
          [defaults synchronize];
        }
      // Add the bottom-pane control to existing layouts once.
      if (![defaults boolForKey: @"YCodeBottomToolbarItemAdded"])
        {
          NSArray *identifiers =
              [[_toolbar items] valueForKey: @"itemIdentifier"];
          if (![identifiers containsObject: @"bottom"])
            {
              NSUInteger index = [identifiers indexOfObject: @"inspector"];
              if (index == NSNotFound)
                {
                  index = [identifiers indexOfObject: @"navigator"];
                  index
                      = index == NSNotFound ? [identifiers count] : index + 1;
                }
              [_toolbar insertItemWithItemIdentifier: @"bottom" atIndex: index];
            }
#ifdef GNUSTEP
          NSMutableDictionary *configuration = [NSMutableDictionary
              dictionaryWithDictionary:
                  [defaults
                      dictionaryForKey: @"NSToolbar Config YCodeMainToolbar"]
                      ?: [NSDictionary dictionary]];
          [configuration
              setObject: [[_toolbar items] valueForKey: @"itemIdentifier"]
                 forKey: @"items"];
          [defaults setObject: configuration
                       forKey: @"NSToolbar Config YCodeMainToolbar"];
#endif
          [defaults setBool: YES forKey: @"YCodeBottomToolbarItemAdded"];
          [defaults synchronize];
        }
    }
}

- (void) populateTargetSelector: (NSPopUpButton *)selector
{
  [selector removeAllItems];
  [selector addItemWithTitle: @"Automatic"];
  NSEnumerator *enumerator =
      [[[_owner project] buildTargetNames] objectEnumerator];
  NSString *target;
  YCodeBuildSystem *build = [[_owner project] buildSystem];
  NSString *selection = [build targetName];
  while ((target = [enumerator nextObject]) != nil)
    {
      // Insert individual items so a target named Automatic remains distinct.
      NSMenuItem *entry = AUTORELEASE ([[NSMenuItem alloc] initWithTitle: target
                                                                  action: NULL
                                                           keyEquivalent: @""]);
      [entry setRepresentedObject: target];
      [[selector menu] addItem: entry];
      if ([target isEqual: selection])
        [selector selectItem: entry];
    }
  NSArray *schemes = [build availableSchemes];
  if ([schemes count])
    [[selector menu] addItem: [NSMenuItem separatorItem]];
  enumerator = [schemes objectEnumerator];
  XCScheme *scheme;
  while ((scheme = [enumerator nextObject]) != nil)
    {
      NSString *title =
          [NSString stringWithFormat: @"Scheme — %@", [scheme name]];
      NSMenuItem *entry = AUTORELEASE ([[NSMenuItem alloc] initWithTitle: title
                                                                  action: NULL
                                                           keyEquivalent: @""]);
      [entry setRepresentedObject: scheme];
      [[selector menu] addItem: entry];
      if ([[scheme name] isEqual: [build scheme]])
        [selector selectItem: entry];
    }
  [selector setEnabled: [selector numberOfItems] > 1 && ![build isBusy]];
}

- (void) populateArchitectureSelector: (NSPopUpButton *)selector
{
  [selector removeAllItems];
  [selector
      addItemWithTitle: [NSString stringWithFormat: @"Native (%@)",
                                                  [YCodeBuildSystem
                                                      hostArchitecture]]];
  NSEnumerator *names = [[[[_owner project] buildSystem]
      availableArchitectures] objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      [selector addItemWithTitle: name];
      [[selector lastItem] setRepresentedObject: name];
      if ([name isEqual: [[[_owner project] buildSystem] architecture]])
        [selector selectItem: [selector lastItem]];
    }
  [selector setEnabled: [_owner project] != nil
                       && ![[[_owner project] buildSystem] isBusy]];
}

- (void) selectArchitecture: (NSPopUpButton *)sender
{
  if ([_owner project] && ![[[_owner project] buildSystem] isBusy])
    [[[_owner project] buildSystem]
        setArchitecture: [[sender selectedItem] representedObject]];
  [self refreshTargetSelectors];
}

- (void) refreshTargetSelectors
{
  [_owner updateBuildStatus: nil];
  NSEnumerator *enumerator = [[_toolbar items] objectEnumerator];
  NSToolbarItem *item;
  while ((item = [enumerator nextObject]) != nil)
    {
      if ([[item itemIdentifier] isEqual: @"scheme"] &&
          [[item view] isKindOfClass: [NSPopUpButton class]])
        [self populateTargetSelector: (NSPopUpButton *)[item view]];
      if ([[item itemIdentifier] isEqual: @"architecture"] &&
          [[item view] isKindOfClass: [NSPopUpButton class]])
        [self populateArchitectureSelector: (NSPopUpButton *)[item view]];
    }
}

- (void) selectBuildTarget: (NSPopUpButton *)sender
{
  if (![_owner project] || [[[_owner project] buildSystem] isBusy])
    {
      [self refreshTargetSelectors];
      return;
    }
  YCodeBuildSystem *build = [[_owner project] buildSystem];
  id choice = [[sender selectedItem] representedObject];
  BOOL isScheme = [choice isKindOfClass: [XCScheme class]];
  [build setTargetName: isScheme ? nil : choice];
  [build setScheme: isScheme ? [choice name] : nil];
  [self refreshTargetSelectors];
}

- (BOOL) validateToolbarItem: (NSToolbarItem *)item
{
  if (sel_isEqual ([item action], @selector (selectArchitecture:)))
    return [_owner project] != nil && ![[[_owner project] buildSystem] isBusy];
  if (sel_isEqual ([item action], @selector (selectBuildTarget:)))
    return [(NSPopUpButton *)[item view] numberOfItems] > 1
           && ![[[_owner project] buildSystem] isBusy];
  if (sel_isEqual ([item action], @selector (debugProject:))
      || sel_isEqual ([item action], @selector (debugAction:)))
    return [_owner validateDebuggerAction: [item action] tag: [item tag]];
  if (sel_isEqual ([item action], @selector (stopProject:)))
    return [[[_owner project] buildSystem] isBusy];
  if (sel_isEqual ([item action], @selector (runProject:))
      || sel_isEqual ([item action], @selector (buildProject:))
      || sel_isEqual ([item action], @selector (cleanProject:)))
    return [_owner project] != nil && ![[[_owner project] buildSystem] isBusy];
  return YES;
}

- (void) displayStatus: (NSString *)text
{
  NSEnumerator *enumerator = [[_toolbar items] objectEnumerator];
  NSToolbarItem *item;
  while ((item = [enumerator nextObject]) != nil)
    {
      if ([[item itemIdentifier] isEqual: @"buildStatus"])
        {
          NSTextField *field = (NSTextField *)[item view];
          [field setTextColor:
                     [YCodeSyntaxHighlighter
                         plainTextColorForBackground: [field backgroundColor]]];
          [field setStringValue: text];
          [[item view] setToolTip: text];
        }
    }
}

- (NSArray *) toolbarAllowedItemIdentifiers: (NSToolbar *)toolbar
{
  return
      [NSArray arrayWithObjects: @"clean", @"build", @"run", @"debug", @"stop",
                                @"pause", @"continue", @"next", @"stepInto",
                                @"stepOut", @"restart", @"go", @"up", @"down",
                                YCodeToolbarSeparatorItemIdentifier, @"scheme",
                                @"architecture", @"buildStatus", @"navigator",
                                @"bottom", @"inspector",
                                NSToolbarFlexibleSpaceItemIdentifier, nil];
}

- (NSArray *) toolbarDefaultItemIdentifiers: (NSToolbar *)toolbar
{
  return [NSArray arrayWithObjects: @"clean", @"build", @"run", @"debug",
                                   @"stop", @"pause", @"continue", @"next",
                                   @"stepInto", @"stepOut",
                                   YCodeToolbarSeparatorItemIdentifier,
                                   @"scheme", @"architecture", @"buildStatus",
                                   YCodeToolbarSeparatorItemIdentifier,
                                   NSToolbarFlexibleSpaceItemIdentifier,
                                   @"navigator", @"bottom", @"inspector", nil];
}

- (NSToolbarItem *) toolbar: (NSToolbar *)toolbar
        itemForItemIdentifier: (NSString *)itemIdentifier
    willBeInsertedIntoToolbar: (BOOL)flag
{
  Class itemClass = ([itemIdentifier isEqual: @"scheme"] ||
                     [itemIdentifier isEqual: @"architecture"])
                        ? [YCodeTargetToolbarItem class]
                        : [NSToolbarItem class];
  NSToolbarItem *item =
      [[itemClass alloc] initWithItemIdentifier: itemIdentifier];

  NSArray *debugIdentifiers = [NSArray
      arrayWithObjects: @"go", @"pause", @"continue", @"restart", @"next",
                       @"stepInto", @"stepOut", @"up", @"down", nil];
  NSUInteger debugIndex = [debugIdentifiers indexOfObject: itemIdentifier];
  if ([itemIdentifier isEqualToString: @"buildStatus"])
    {
      NSTextField *field = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (0, 0, 400, 26)]);
      [field setEditable: NO];
      [field setSelectable: NO];
      [field setFont: [NSFont systemFontOfSize: 12]];
      [field
          setTextColor: [YCodeSyntaxHighlighter
                           plainTextColorForBackground: [field
                                                           backgroundColor]]];
      [field setStringValue: [_owner buildStatusText]];
      [field setToolTip: [_owner buildStatusText]];
      [item setLabel: @"Status"];
      [item setPaletteLabel: @"Project Status"];
      [item setView: field];
      [item setMinSize: NSMakeSize (320, 26)];
      [item setMaxSize: NSMakeSize (540, 26)];
      [item setVisibilityPriority: NSToolbarItemVisibilityPriorityHigh];
    }
  else if ([itemIdentifier isEqualToString: @"architecture"])
    {
      NSPopUpButton *selector = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (0, 0, 155, 26)
              pullsDown: NO]);
      [selector setTarget: _owner];
      [selector setAction: @selector (selectArchitecture:)];
      [selector
          setToolTip:
              @"Build architecture; cross-builds require a configured toolchain"];
      [self populateArchitectureSelector: selector];
      [item setTarget: _owner];
      [item setAction: @selector (selectArchitecture:)];
      [item setLabel: @"Architecture"];
      [item setPaletteLabel: @"Architecture"];
      [item setView: selector];
      [item setMinSize: NSMakeSize (130, 26)];
      [item setMaxSize: NSMakeSize (190, 26)];
    }
  else if ([itemIdentifier isEqualToString: @"scheme"])
    {
      NSPopUpButton *selector = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (0, 0, 190, 26)
              pullsDown: NO]);
      [selector setTarget: _owner];
      [selector setAction: @selector (selectBuildTarget:)];
      [selector setToolTip: @"Choose a build target or scheme"];
      [self populateTargetSelector: selector];
      [item setTarget: _owner];
      [item setAction: @selector (selectBuildTarget:)];
      [item setLabel: @"Target or Scheme"];
      [item setPaletteLabel: @"Target or Scheme"];
      [item setView: selector];
      [item setMinSize: NSMakeSize (140, 26)];
      [item setMaxSize: NSMakeSize (260, 26)];
    }
  else if (debugIndex != NSNotFound)
    {
      NSArray *labels = [NSArray
          arrayWithObjects: @"Go", @"Pause", @"Continue", @"Restart", @"Next",
                           @"Step Into", @"Step Out", @"Up", @"Down", nil];
      [item setLabel: [labels objectAtIndex: debugIndex]];
      [item setPaletteLabel: [labels objectAtIndex: debugIndex]];
      [item setToolTip: [@"Debugger: " stringByAppendingString:
                                          [labels objectAtIndex: debugIndex]]];
      [item setTarget: _owner];
      [item setAction: @selector (debugAction:)];
      [item setTag: debugIndex];
      [item setImage: YCodeControlIcon (itemIdentifier, 24)];
    }
  else if ([itemIdentifier isEqualToString: @"debug"])
    {
      [item setLabel: @"Debug"];
      [item setPaletteLabel: @"Debug"];
      [item setToolTip: @"Build and open the debugger"];
      [item setTarget: _owner];
      [item setAction: @selector (debugProject:)];
      [item setImage: YCodeControlIcon (@"debug", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"clean"])
    {
      [item setLabel: @"Clean"];
      [item setPaletteLabel: @"Clean"];
      [item setToolTip: @"Clean the current project's build products"];
      [item setTarget: _owner];
      [item setAction: @selector (cleanProject:)];
      [item setImage: YCodeControlIcon (@"clean", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"build"])
    {
      [item setLabel: @"Build"];
      [item setPaletteLabel: @"Build"];
      [item setToolTip: @"Build the current project without running it"];
      [item setTarget: _owner];
      [item setAction: @selector (buildProject:)];
      [item setImage: YCodeControlIcon (@"build", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"run"])
    {
      [item setLabel: @"Run"];
      [item setPaletteLabel: @"Run"];
      [item setToolTip: @"Build and run the current project"];
      [item setTarget: _owner];
      [item setAction: @selector (runProject:)];
      [item setImage: YCodeControlIcon (@"run", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"stop"])
    {
      [item setLabel: @"Stop"];
      [item setPaletteLabel: @"Stop"];
      [item setToolTip: @"Stop the running project"];
      [item setTarget: _owner];
      [item setAction: @selector (stopProject:)];
      [item setImage: YCodeControlIcon (@"stop", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"navigator"])
    {
      [item setLabel: @"Navigator"];
      [item setPaletteLabel: @"Navigator"];
      [item setToolTip: @"Toggle navigator visibility"];
      [item setTarget: _owner];
      [item setAction: @selector (toggleNavigator:)];
      [item setImage: YCodeControlIcon (@"navigator", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"bottom"])
    {
      [item setLabel: @"Bottom Pane"];
      [item setPaletteLabel: @"Bottom Pane"];
      [item setToolTip: @"Show or hide the console, issues, and debugger pane"];
      [item setTarget: _owner];
      [item setAction: @selector (toggleBottomPanel:)];
      [item setImage: YCodeControlIcon (@"bottom", 24)];
    }
  else if ([itemIdentifier isEqualToString: @"inspector"])
    {
      [item setLabel: @"Inspector"];
      [item setPaletteLabel: @"Inspector"];
      [item setToolTip: @"Toggle inspector visibility"];
      [item setTarget: _owner];
      [item setAction: @selector (toggleInspector:)];
      [item setImage: YCodeControlIcon (@"inspector", 24)];
    }

  return AUTORELEASE (item);
}

@end
