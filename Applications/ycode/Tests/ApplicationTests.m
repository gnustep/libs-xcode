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

#import "TestSupport.h"

@interface YCodeStartupTestController : AppController
{
@public
  BOOL requestedProject;
}

@end

@implementation YCodeStartupTestController
- (IBAction) openProject: (id)sender
{
  requestedProject = YES;
}

@end

void
testApplicationStartup (void)
{
  YCodeStartupTestController *delegate =
      [[YCodeStartupTestController alloc] init];
  [NSApp setDelegate: delegate];
  [delegate buildMainMenu];
  [NSApp finishLaunching];
  [delegate applicationDidFinishLaunching: nil];
  testAssert (
      [[[NSDocumentController sharedDocumentController] documents] count] == 0,
      @"Launching does not open an untitled project");
  testAssert (![delegate applicationShouldOpenUntitledFile: NSApp],
              @"Suppress automatic untitled documents");
#ifdef GNUSTEP
  BOOL windows95 = NSInterfaceStyleForKey (@"NSMenuInterfaceStyle", nil)
                   == NSWindows95InterfaceStyle;
  testAssert (delegate->requestedProject == windows95,
              @"Only Windows95 menus prompt for a project at startup");
  NSMenu *mainMenu = [NSApp mainMenu];
  /* GNUstep groups application commands under the first horizontal menu. */
  NSMenu *menu = windows95 ? [[mainMenu itemAtIndex: 0] submenu] : mainMenu;
  testAssert ([[[menu itemAtIndex: 0] title] isEqualToString: @"Info"],
              @"GNUstep application menu starts with Info after launch");
  testAssert (
      [[[menu itemWithTitle: @"Info"] submenu] itemWithTitle: @"Preferences..."]
          != nil,
      @"Preferences belong to Info");
  testAssert ([[[menu itemWithTitle: @"Info"] submenu] itemWithTitle: @"Help"]
                  != nil,
              @"Help belongs to Info");
  testAssert ([[menu itemWithTitle: @"Services"] submenu] ==
                  [NSApp servicesMenu],
              @"Services submenu is registered with the application");
  testAssert ([[mainMenu itemWithTitle: @"Windows"] submenu] ==
                      [NSApp windowsMenu]
                  && [mainMenu itemWithTitle: @"Project"] != nil,
              @"GNUstep Project and Windows menus are available");
  testAssert (
      sel_isEqual ([[menu itemAtIndex: [menu numberOfItems] - 1] action],
                   @selector (terminate:))
          && sel_isEqual ([[menu itemAtIndex: [menu numberOfItems] - 2] action],
                          @selector (hide:)),
      @"Hide and Quit are at the end of the application menu");
#endif
  NSMenu *editMenu = [[[NSApp mainMenu] itemWithTitle: @"Edit"] submenu];
#ifdef GNUSTEP
  NSMenu *productMenu = [[[NSApp mainMenu] itemWithTitle: @"Project"] submenu];
#else
  NSMenu *productMenu = [[[NSApp mainMenu] itemWithTitle: @"Product"] submenu];
#endif
  testAssert (sel_isEqual ([[productMenu itemWithTitle: @"UML Diagram"] action],
                           @selector (showUMLDiagram:)),
              @"The project menu offers UML Diagram");
  testAssert (
      sel_isEqual ([[editMenu itemWithTitle: @"Replace in Project..."] action],
                   @selector (replaceInProject:))
          && sel_isEqual (
              [[productMenu itemWithTitle: @"Source Control..."] action],
              @selector (showSourceControl:)),
      @"Project replacement and source control are reachable from the application menus");
  NSMenu *fileMenu = [[[NSApp mainMenu] itemWithTitle: @"File"] submenu];
  NSMenuItem *exportItem =
      [fileMenu itemWithTitle: @"Export ProjectCenter Project..."];
  NSMenuItem *openItem = [fileMenu itemWithTitle: @"Open Project..."];
  NSMenuItem *debugItem = [productMenu itemWithTitle: @"Debug"];
  testAssert (
      exportItem != nil && [exportItem target] == delegate
          && sel_isEqual ([exportItem action],
                          @selector (exportProjectCenter:))
          && ![delegate validateMenuItem: exportItem] && debugItem != nil
          && ![delegate validateMenuItem: debugItem] && openItem != nil &&
          [delegate validateMenuItem: openItem],
      @"Project actions are disabled without a project while Open remains available");
  [NSApp setDelegate: nil];
  [delegate autorelease];
}
