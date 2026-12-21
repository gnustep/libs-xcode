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

#import "YCodeMenuController.h"
#import "YCodeControlIcons.h"
#import "YCodeLanguage.h"
#import "YCodeDocumentController.h"

#include <float.h>

static NSMenuItem *
YCodeMenuItem (NSString *title, SEL action, NSString *keyEquivalent, id target)
{
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle: title
                                                action: action
                                         keyEquivalent: keyEquivalent];
  [item setTarget: target];
  return AUTORELEASE (item);
}

@implementation YCodeMenuController

+ (void) buildMainMenuForTarget: (AppController *)target
{
  NSString *applicationName =
      [[[NSBundle mainBundle] infoDictionary] objectForKey: @"ApplicationName"];
  NSMenu *mainMenu = nil;
  NSMenu *appMenu = nil;
  NSMenu *fileMenu = nil;
  NSMenu *editMenu = nil;
  NSMenu *viewMenu = nil;
  NSMenu *productMenu = nil;
  NSMenu *windowMenu = nil;
  NSMenu *helpMenu = nil;
  NSMenuItem *menuItem = nil;
#ifdef GNUSTEP
  NSString *projectMenuTitle = @"Project";
  NSString *windowMenuTitle = @"Windows";
#else
  NSString *projectMenuTitle = @"Product";
  NSString *windowMenuTitle = @"Window";
#endif

  /* Replace menus not built here, such as a default GNUstep menu. */
  if ([NSApp mainMenu] != nil
      && [[[[NSApp mainMenu] itemWithTitle: @"File"] submenu]
             itemWithTitle: @"Export ProjectCenter Project..."] != nil)
    {
      return;
    }

  if (applicationName == nil || [applicationName length] == 0)
    {
      applicationName = [[NSProcessInfo processInfo] processName];
    }

  mainMenu = [[NSMenu alloc] initWithTitle: applicationName];

#ifdef GNUSTEP
  appMenu = [[NSMenu alloc] initWithTitle: @"Info"];
#else
  appMenu = [[NSMenu alloc] initWithTitle: applicationName];
#endif
  [appMenu
      addItem: YCodeMenuItem (
                  [NSString stringWithFormat: @"About %@", applicationName],
                  @selector (orderFrontStandardAboutPanel:), @"", NSApp)];
  [appMenu addItem: [NSMenuItem separatorItem]];
  [appMenu addItem: YCodeMenuItem (@"Preferences...",
                                  @selector (showPrefPanel:), @",", target)];
#ifdef GNUSTEP
  [appMenu addItem: YCodeMenuItem (@"Development Environment…",
                                  @selector (showDevelopmentEnvironment:), @"",
                                  target)];
  [appMenu
      addItem: YCodeMenuItem (@"Help", @selector (showHelp:), @"?", target)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"Info"
                                        action: NULL
                                 keyEquivalent: @""];
#else
  [appMenu addItem: [NSMenuItem separatorItem]];
  [appMenu addItem: YCodeMenuItem (
                       [NSString stringWithFormat: @"Hide %@", applicationName],
                       @selector (hide:), @"h", NSApp)];
  [appMenu
      addItem: YCodeMenuItem (@"Hide Others",
                             @selector (hideOtherApplications:), @"h", NSApp)];
  [[appMenu itemAtIndex: [appMenu numberOfItems] - 1]
      setKeyEquivalentModifierMask: NSCommandKeyMask | NSAlternateKeyMask];
  [appMenu
      addItem: YCodeMenuItem (@"Show All", @selector (unhideAllApplications:),
                             @"", NSApp)];
  [appMenu addItem: [NSMenuItem separatorItem]];
  [appMenu addItem: YCodeMenuItem (
                       [NSString stringWithFormat: @"Quit %@", applicationName],
                       @selector (terminate:), @"q", NSApp)];
  menuItem = [[NSMenuItem alloc] initWithTitle: applicationName
                                        action: NULL
                                 keyEquivalent: @""];
#endif
  [menuItem setSubmenu: appMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (appMenu);

  fileMenu = [[NSMenu alloc] initWithTitle: @"File"];
  [fileMenu addItem: YCodeMenuItem (@"New Project...", @selector (newProject:),
                                   @"n", target)];
  [fileMenu addItem: YCodeMenuItem (@"New Workspace...",
                                   @selector (newWorkspace:), @"", target)];
  [fileMenu addItem: YCodeMenuItem (@"Open Project...",
                                   @selector (openProject:), @"o", target)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"Recent Documents"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: [(YCodeDocumentController *)
                               [NSDocumentController sharedDocumentController]
                           recentDocumentsMenu]];
  [fileMenu addItem: menuItem];
  RELEASE (menuItem);
  [fileMenu addItem: [NSMenuItem separatorItem]];
  [fileMenu
      addItem: YCodeMenuItem (@"New File", @selector (newFile:), @"", target)];
  [fileMenu
      addItem: YCodeMenuItem (@"Close File", @selector (closeCurrentFile:),
                             @"w", target)];
  [fileMenu addItem: [NSMenuItem separatorItem]];
  [fileMenu addItem: YCodeMenuItem (@"Save", @selector (saveDocument:), @"s",
                                   target)];
  [fileMenu addItem: YCodeMenuItem (@"Save As...", @selector (saveDocumentAs:),
                                   @"S", target)];
  [fileMenu addItem: YCodeMenuItem (@"Save All", @selector (saveAllDocuments:),
                                   @"", target)];
  [fileMenu addItem: YCodeMenuItem (@"Save Project", @selector (saveProject:),
                                   @"", target)];
  [fileMenu
      addItem: YCodeMenuItem (@"Create .ycode.plist",
                             @selector (createProjectSettings:), @"", target)];
  [fileMenu addItem: YCodeMenuItem (@"Create buildtool.plist",
                                   @selector (createBuildtoolConfiguration:),
                                   @"", target)];
  [fileMenu
      addItem: YCodeMenuItem (@"Export ProjectCenter Project...",
                             @selector (exportProjectCenter:), @"", target)];
  [fileMenu addItem: [NSMenuItem separatorItem]];
  [fileMenu addItem: YCodeMenuItem (@"Page Setup...",
                                   @selector (runPageLayout:), @"P", target)];
  [fileMenu addItem: YCodeMenuItem (@"Print...", @selector (printDocument:),
                                   @"p", target)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"File"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: fileMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (fileMenu);

  editMenu = [[NSMenu alloc] initWithTitle: @"Edit"];
  [editMenu addItem: YCodeMenuItem (@"Undo", @selector (undo:), @"z", nil)];
  [editMenu addItem: YCodeMenuItem (@"Redo", @selector (redo:), @"Z", nil)];
  [editMenu addItem: [NSMenuItem separatorItem]];
  [editMenu addItem: YCodeMenuItem (@"Cut", @selector (cut:), @"x", nil)];
  [editMenu addItem: YCodeMenuItem (@"Delete", @selector (delete:), @"", nil)];
  [editMenu addItem: YCodeMenuItem (@"Copy", @selector (copy:), @"c", nil)];
  [editMenu addItem: YCodeMenuItem (@"Paste", @selector (paste:), @"v", nil)];
  [editMenu addItem: YCodeMenuItem (@"Select All", @selector (selectAll:), @"a",
                                   nil)];
  [editMenu addItem: [NSMenuItem separatorItem]];
  [editMenu addItem: YCodeMenuItem (@"Find...", @selector (findInFile:), @"f",
                                   target)];
  [editMenu
      addItem: YCodeMenuItem (@"Format Document",
                             @selector (formatLanguageDocument:), @"", nil)];
  NSMenu *languageMenu = [[NSMenu alloc] initWithTitle: @"Language Commands"];
  NSEnumerator *languages =
      [[[YCodeLanguageRegistry sharedRegistry] languages] objectEnumerator];
  YCodeLanguage *language;
  while ((language = [languages nextObject]))
    {
      NSEnumerator *commands = [[language commands] objectEnumerator];
      NSDictionary *command;
      while ((command = [commands nextObject]))
        {
          NSMenuItem *item = YCodeMenuItem (
              [NSString stringWithFormat: @"%@: %@", [language identifier],
                                         [command objectForKey: @"Title"]],
              @selector (performLanguageCommand:),
              [command objectForKey: @"KeyEquivalent"] ?: @"", nil);
          [item setRepresentedObject: [NSDictionary
                                         dictionaryWithObjectsAndKeys:
                                             language, @"Language", command,
                                             @"Command", nil]];
          [languageMenu addItem: item];
        }
    }
  NSMenuItem *languageItem
      = YCodeMenuItem (@"Language Commands", NULL, @"", nil);
  [languageItem setSubmenu: languageMenu];
  [editMenu addItem: languageItem];
  [languageMenu release];
  [editMenu addItem: YCodeMenuItem (@"Complete Word", @selector (completeWord:),
                                   @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Go to Definition",
                                   @selector (goToDefinition:), @"", target)];
  [editMenu
      addItem: YCodeMenuItem (@"Show Type and Documentation",
                             @selector (showCodeInformation:), @"", target)];
  [editMenu
      addItem: YCodeMenuItem (@"Document Symbols",
                             @selector (showDocumentSymbols:), @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Find References",
                                   @selector (findReferences:), @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Complete Code", @selector (completeCode:),
                                   @"", target)];
  [editMenu
      addItem: YCodeMenuItem (@"Live Diagnostics",
                             @selector (showCodeDiagnostics:), @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Open File Quickly…",
                                   @selector (quickOpenFile:), @"O", target)];
  [editMenu
      addItem: YCodeMenuItem (@"Go Back", @selector (goBack:), @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Rename Symbol…",
                                   @selector (renameSymbol:), @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Code Intelligence Status…",
                                   @selector (showCodeIntelligenceStatus:),
                                   @"", target)];
  [editMenu addItem: YCodeMenuItem (@"Restart Code Intelligence",
                                   @selector (restartCodeIntelligence:), @"",
                                   target)];
  [editMenu addItem: YCodeMenuItem (@"Replace...", @selector (replaceInFile:),
                                   @"", target)];
  [editMenu
      addItem: YCodeMenuItem (@"Replace in Project...",
                             @selector (replaceInProject:), @"", target)];
  [editMenu addItem: [NSMenuItem separatorItem]];
  [editMenu addItem: YCodeMenuItem (@"Comment/Uncomment Lines",
                                   @selector (toggleLineComment:), @"", nil)];
  [editMenu
      addItem: YCodeMenuItem (@"Convert Tabs to Spaces",
                             @selector (convertTabsToSpaces:), @"", target)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"Edit"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: editMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (editMenu);

  viewMenu = [[NSMenu alloc] initWithTitle: @"View"];
  [viewMenu
      addItem: YCodeMenuItem (@"Show Navigator", @selector (toggleNavigator:),
                             @"0", target)];
  [viewMenu addItem: YCodeMenuItem (@"Show Inspector",
                                   @selector (toggleInspector:), @"", target)];
  [viewMenu
      addItem: YCodeMenuItem (@"Show Debug Area",
                             @selector (toggleBottomPanel:), @"", target)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"View"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: viewMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (viewMenu);

  productMenu = [[NSMenu alloc] initWithTitle: projectMenuTitle];
  [productMenu addItem: YCodeMenuItem (@"Build", @selector (buildProject:),
                                      @"b", target)];
  [productMenu addItem: YCodeMenuItem (@"Clean", @selector (cleanProject:),
                                      @"k", target)];
  [productMenu addItem: YCodeMenuItem (@"Debug", @selector (debugProject:), @"",
                                      target)];
  NSMenu *debugMenu = AUTORELEASE ([[NSMenu alloc] initWithTitle: @"Debugger"]);
  NSMenuItem *debugItem = YCodeMenuItem (@"Debugger", NULL, @"", nil);
  [debugItem setSubmenu: debugMenu];
  [debugItem setImage: YCodeControlIcon (@"debug", 16)];
  [productMenu addItem: debugItem];
  NSArray *debugLabels = [NSArray
      arrayWithObjects: @"Go", @"Pause", @"Continue", @"Restart", @"Next",
                       @"Step Into", @"Step Out", @"Up", @"Down", nil];
  NSArray *debugIcons = [NSArray
      arrayWithObjects: @"go", @"pause", @"continue", @"restart", @"next",
                       @"stepInto", @"stepOut", @"up", @"down", nil];
  NSUInteger i;
  for (i = 0; i < [debugLabels count]; i++)
    {
      NSMenuItem *item = YCodeMenuItem ([debugLabels objectAtIndex: i],
                                        @selector (debugAction:), @"", target);
      [item setTag: i];
      [item setImage: YCodeControlIcon ([debugIcons objectAtIndex: i], 16)];
      [debugMenu addItem: item];
    }
  [debugMenu
      addItem: YCodeMenuItem (@"Toggle Breakpoint at Selection",
                             @selector (toggleBreakpoint:), @"", target)];
  [productMenu
      addItem: YCodeMenuItem (@"Run", @selector (runProject:), @"r", target)];
  [productMenu
      addItem: YCodeMenuItem (@"Stop", @selector (stopProject:), @".", target)];
  [productMenu
      addItem: YCodeMenuItem (@"Dependencies…", @selector (showDependencies:),
                             @"", target)];
  [productMenu
      addItem: YCodeMenuItem (@"UML Diagram", @selector (showUMLDiagram:), @"",
                             target)];
  [productMenu addItem: YCodeMenuItem (@"Project Settings…",
                                      @selector (showProjectBuildSettings:),
                                      @"", target)];
  [productMenu addItem: YCodeMenuItem (@"Code Intelligence Settings…",
                                      @selector (showProjectCompilerSettings:),
                                      @"", target)];
  [productMenu addItem: [NSMenuItem separatorItem]];
  [productMenu
      addItem: YCodeMenuItem (@"Source Control...",
                             @selector (showSourceControl:), @"", target)];
  [productMenu addItem: YCodeMenuItem (@"Open Terminal",
                                      @selector (openTerminal:), @"", target)];
  NSArray *controlTitles = [NSArray
      arrayWithObjects: @"Build", @"Clean", @"Debug", @"Run", @"Stop", nil];
  {
    NSEnumerator *titleEnumerator = [controlTitles objectEnumerator];
    NSString *title;
    while ((title = [titleEnumerator nextObject]) != nil)
      [[productMenu itemWithTitle: title]
          setImage: YCodeControlIcon ([title lowercaseString], 16)];
  }
  [[debugMenu itemWithTitle: @"Toggle Breakpoint at Selection"]
      setImage: YCodeControlIcon (@"breakpoint", 16)];
  menuItem = [[NSMenuItem alloc] initWithTitle: projectMenuTitle
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: productMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (productMenu);

  windowMenu = [[NSMenu alloc] initWithTitle: windowMenuTitle];
  [windowMenu
      addItem: YCodeMenuItem (@"Minimize", @selector (performMiniaturize:),
                             @"m", nil)];
  [windowMenu
      addItem: YCodeMenuItem (@"Zoom", @selector (performZoom:), @"", nil)];
  [windowMenu
      addItem: YCodeMenuItem (@"Close", @selector (performClose:), @"W", nil)];
  [windowMenu addItem: [NSMenuItem separatorItem]];
  [windowMenu addItem: YCodeMenuItem (@"Bring All to Front",
                                     @selector (arrangeInFront:), @"", NSApp)];
  menuItem = [[NSMenuItem alloc] initWithTitle: windowMenuTitle
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: windowMenu];
  [mainMenu addItem: menuItem];
  [NSApp setWindowsMenu: windowMenu];
  RELEASE (menuItem);
  RELEASE (windowMenu);

#ifdef GNUSTEP
  helpMenu = [[NSMenu alloc] initWithTitle: @"Services"];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"Services"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: helpMenu];
  [mainMenu addItem: menuItem];
  [NSApp setServicesMenu: helpMenu];
  RELEASE (menuItem);
  RELEASE (helpMenu);
  [mainMenu addItem: YCodeMenuItem (@"Hide", @selector (hide:), @"h", NSApp)];
  [mainMenu
      addItem: YCodeMenuItem (@"Quit", @selector (terminate:), @"q", NSApp)];
#else
  helpMenu = [[NSMenu alloc] initWithTitle: @"Help"];
  [helpMenu addItem: YCodeMenuItem (@"Development Environment…",
                                   @selector (showDevelopmentEnvironment:),
                                   @"", target)];
  [helpMenu addItem: YCodeMenuItem (@"Ycode Help", @selector (showHelp:), @"?",
                                   target)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"Help"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: helpMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (helpMenu);
#endif

  [NSApp setMainMenu: mainMenu];
  RELEASE (mainMenu);
}

@end
