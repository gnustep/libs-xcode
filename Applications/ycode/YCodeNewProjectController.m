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

#import "YCodeNewProjectController.h"
#import "YCodeProject.h"

#include <float.h>

@implementation YCodeNewProjectController

- (NSView *) newProjectAccessoryView
{
  NSView *view = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 360, 110)]);
  NSUInteger index;
  for (index = 0; index < 3; index++)
    {
      CGFloat y = 76 - 34 * index;
      NSTextField *label = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (12, y, 104, 24)]);
      [label setStringValue: index == 0   ? @"Project type:"
                            : index == 1 ? @"Format:"
                                         : @"App framework:"];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [view addSubview: label];
      NSPopUpButton *popup = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (120, y, 228, 26)
              pullsDown: NO]);
      [popup setTag: 100 + index];
      NSArray *values
          = index == 0 ? [YCodeProject newProjectTypes]
            : index == 1
                ? [NSArray arrayWithObjects: @"Xcode", @"ProjectCenter",
                                            @"GNUmakefile", nil]
                : [NSArray arrayWithObjects: @"AppKit", @"UIKit", @"GSWeb",
                                            @"GSWebWO", nil];
      NSEnumerator *enumerator = [values objectEnumerator];
      NSString *value;
      while ((value = [enumerator nextObject]) != nil)
        {
          NSString *title =
              [value isEqual: @"GSWebWO"] ? @"GSWeb (WebObjects compatibility)"
              : [value isEqual: @"ResourceSet"]   ? @"Resource Set"
              : [value isEqual: @"Library"]       ? @"Dynamic Library"
              : [value isEqual: @"StaticLibrary"] ? @"Static Library"
                                                 : value;
          [popup addItemWithTitle: title];
          [[popup lastItem] setRepresentedObject: value];
        }
      [popup setTarget: self];
      [popup setAction: @selector (newProjectTypeChanged:)];
      if (index == 2)
        {
          [popup setAutoenablesItems: NO];
          [[popup itemAtIndex: 1]
              setEnabled: [YCodeProject supportsUIKitApplications]];
          [popup
              setToolTip:
                  @"UIKit uses GNUstep development libraries or the active Xcode iOS Simulator SDK. Apple UIKit requires Xcode format. GSWeb uses GNUmakefile format and requires installed GSWeb development libraries."];
        }
      [view addSubview: popup];
    }
  return view;
}

- (void) newProjectTypeChanged: (NSPopUpButton *)sender
{
  NSView *view = [sender superview];
  NSPopUpButton *framework = (NSPopUpButton *)[view viewWithTag: 102];
  NSPopUpButton *type = (NSPopUpButton *)[view viewWithTag: 100];
  NSPopUpButton *format = (NSPopUpButton *)[view viewWithTag: 101];
  BOOL application =
      [[[type selectedItem] representedObject] isEqual: @"Application"];
  NSString *frameworkName = [[framework selectedItem] representedObject];
  BOOL gsWeb = application
               && ([frameworkName isEqual: @"GSWeb"] ||
                   [frameworkName isEqual: @"GSWebWO"]);
  if (gsWeb)
    [format selectItemWithTitle: @"GNUmakefile"];
  NSString *kind = [[type selectedItem] representedObject];
  BOOL makeOnly = [kind isEqual: @"Aggregate"] || [kind isEqual: @"ResourceSet"];
  if (makeOnly)
    [format selectItemWithTitle: @"ProjectCenter"];
  [format setEnabled: !gsWeb && !makeOnly];
  BOOL uiKit =
      [YCodeProject supportsUIKitApplicationsInFormat: [[format selectedItem]
                                                          representedObject]];
  [framework setEnabled: application];
  [[framework itemAtIndex: 1] setEnabled: uiKit];
  if (!application
      || (!gsWeb && !uiKit &&
          [[[framework selectedItem] representedObject] isEqual: @"UIKit"]))
    [framework selectItemAtIndex: 0];
}

- (IBAction) newProject: (id)sender
{
  // A save panel accepts a new folder name; an open panel requires an
  // existing item and disables its confirmation button for a new name.
  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setCanCreateDirectories: YES];
  [panel setAllowedFileTypes: nil];
  [panel setNameFieldStringValue: @"MyProject"];
  [panel setTitle: @"Create New Project"];
  [panel setPrompt: @"Create"];
  [panel setNameFieldLabel: @"Project name:"];
  [panel setMessage: @"Choose a location and name for the new project folder."];

  NSView *accessory = [self newProjectAccessoryView];
  [panel setAccessoryView: accessory];
#ifdef GNUSTEP
  // GNUstep's runModal uses the previous filename, not nameFieldStringValue.
  NSInteger result = [panel runModalForDirectory: [panel directory]
                                            file: @"MyProject"];
#else
  NSInteger result = [panel runModal];
#endif
  NSString *productType = [[(NSPopUpButton *)[accessory viewWithTag: 100]
      selectedItem] representedObject];
  NSString *format = [[(NSPopUpButton *)[accessory viewWithTag: 101]
      selectedItem] representedObject];
  NSString *applicationFramework =
      [[(NSPopUpButton *)[accessory viewWithTag: 102] selectedItem]
          representedObject];
  [panel setAccessoryView: nil];
  if (result == NSModalResponseOK)
    {
      NSURL *selectedURL = [panel URL];
      if (selectedURL)
        {
          [self createNewProjectAtURL: selectedURL
                               format: format
                          productType: productType
                 applicationFramework: applicationFramework];
        }
    }
}

- (void) createNewProjectAtURL: (NSURL *)projectURL
{
  [self createNewProjectAtURL: projectURL
                       format: @"Xcode"
                  productType: @"Application"];
}

- (void) createNewProjectAtURL: (NSURL *)projectURL
                       format: (NSString *)format
                  productType: (NSString *)productType
{
  [self createNewProjectAtURL: projectURL
                       format: format
                  productType: productType
         applicationFramework: @"AppKit"];
}

- (void) createNewProjectAtURL: (NSURL *)projectURL
                       format: (NSString *)format
                  productType: (NSString *)productType
         applicationFramework: (NSString *)applicationFramework
{
  NSString *projectPath = [[projectURL path] stringByStandardizingPath];
  NSString *projectName = [projectPath lastPathComponent];

  // Create the project
  YCodeProject *newProject =
      [YCodeProject createNewProjectAtPath: projectPath
                                      name: projectName
                                      type: format
                               productType: productType
                      applicationFramework: applicationFramework];

  if (newProject)
    {
      NSURL *fileURL = [NSURL fileURLWithPath: [newProject projectPath]];

      if (fileURL != nil)
        {
          [newProject setFileURL: fileURL];
        }

      [[NSDocumentController sharedDocumentController] addDocument: newProject];
      [newProject makeWindowControllers];
      [newProject showWindows];
    }
  else
    {
      NSAlert *errorAlert = [[NSAlert alloc] init];
      [errorAlert setMessageText: @"Project Creation Failed"];
      [errorAlert
          setInformativeText:
              @"Could not create the project. Choose an empty, writable folder and try again."];
      [errorAlert addButtonWithTitle: @"OK"];
      [errorAlert runModal];
      RELEASE (errorAlert);
    }
}

@end
