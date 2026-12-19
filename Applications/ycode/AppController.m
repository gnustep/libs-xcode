/* 
   Project: Ycode

   Author: Gregory John Casamento,,,

   Created: 2017-08-15 03:31:31 -0400 by heron
   
   Application Controller
*/

#import "YCodePreferences.h"
#import "YCodeLanguageServer.h"
#import "YCodeLanguage.h"
#import "YCodeControlIcons.h"
#import "YCodeSyntaxHighlighter.h"
#import "AppController.h"
#import "YCodeCompilerSettings.h"
#import "YCodeWindowController.h"
#import "YCodeDocumentController.h"
#import "YCodeProject.h"
#import "YCodeWorkspace.h"
#import "YCodeBuildSystem.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeTextView.h"
#include <float.h>

@interface AppController (Private)
- (void) updateApplicationMenuName;
- (void) updateApplicationNameItemsInMenu: (NSMenu *)menu
                                 appName: (NSString *)applicationName;
- (void) connectDocumentMenuActions;
- (void) connectDocumentMenuActionsInMenu: (NSMenu *)menu;
- (BOOL) saveActiveProjectShowingPanel: (BOOL)showPanel;
- (YCodeProject *) currentProject;
- (YCodeWindowController *) currentProjectWindowController;
- (YCodeEditorController *) currentEditorController;
- (NSView *) newProjectAccessoryView;
- (void) createNewProjectAtURL: (NSURL *)url
                       format: (NSString *)format
                  productType: (NSString *)productType;
@end

/* The Fonts panel routes actions to the main window when it becomes key. */
@interface YCodePreferencesPanel : NSPanel
@end

@implementation YCodePreferencesPanel
- (BOOL) canBecomeMainWindow
{
  return YES;
}

@end

/* Keep font-panel actions in the responder chain of the selected preference. */
@interface YCodePreferenceFontButton : NSButton
@end

@implementation YCodePreferenceFontButton
- (BOOL) acceptsFirstResponder
{
  return YES;
}

- (void) changeFont: (id)sender
{
  NSString *pane = [[YCodePreferences fontPanes] objectAtIndex: [self tag]];
  NSFont *font = [sender convertFont: [YCodePreferences fontForPane: pane]];
  if (font && [font pointSize] >= 6 && [font pointSize] <= 144)
    {
      [YCodePreferences setFont: font forPane: pane];
      [[NSFontManager sharedFontManager] setSelectedFont: font isMultiple: NO];
      [[self target] performSelector: @selector (refreshFontPreferences)];
    }
}

@end

@interface YCodeTerminalFontButton : NSButton
@end
@implementation YCodeTerminalFontButton
- (BOOL) acceptsFirstResponder
{
  return YES;
}

- (void) changeFont: (id)sender
{
  [YCodePreferences
      setTerminalFont: [sender convertFont: [YCodePreferences terminalFont]]];
  [[NSFontManager sharedFontManager]
      setSelectedFont: [YCodePreferences terminalFont]
           isMultiple: NO];
  [[self target] performSelector: @selector (refreshTerminalPreferences)];
}

@end

static NSMenuItem *
YCodeMenuItem (NSString *title, SEL action, NSString *keyEquivalent, id target)
{
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle: title
                                                action: action
                                         keyEquivalent: keyEquivalent];
  [item setTarget: target];
  return AUTORELEASE (item);
}

static NSURL *
YCodeFileURLFromPath (NSString *path)
{
  if (path == nil || [path length] == 0)
    {
      return nil;
    }

  return [NSURL fileURLWithPath: path];
}

@implementation AppController

+ (void) initialize
{
  NSMutableDictionary *defaults = [NSMutableDictionary dictionary];

  /*
   * Register your app's defaults here by adding objects to the
   * dictionary, eg
   *
   * [defaults setObject:anObject forKey:keyForThatObject];
   *
   */

  [[NSUserDefaults standardUserDefaults] registerDefaults: defaults];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

- (id) init
{
  if ((self = [super init]))
    {
    }
  return self;
}

- (void) dealloc
{
  [_environmentWindow close];
  [_environmentWindow release];
  RELEASE (_fontChoices);
  RELEASE (_compilerSettingsPanel);
  RELEASE (_editorColorWells);
  RELEASE (_preferencesPanel);
  RELEASE (_issueColorWells);
  [_helpWindow close];
  RELEASE (_helpWindow);
  [super dealloc];
}

- (void) awakeFromNib
{
  [self buildMainMenu];
  [self updateApplicationMenuName];
  [self connectDocumentMenuActions];
}

- (void) applicationDidFinishLaunching: (NSNotification *)aNotif
{
  [self buildMainMenu];
  [self updateApplicationMenuName];
  [self connectDocumentMenuActions];

#ifdef GNUSTEP
  /* Windows95 menus need a project window to expose File > Open. */
  if (NSInterfaceStyleForKey (@"NSMenuInterfaceStyle", nil)
          == NSWindows95InterfaceStyle
      &&
      [[[NSDocumentController sharedDocumentController] documents] count] == 0)
    {
      [self openProject: self];
    }
#endif
}

- (BOOL) applicationShouldOpenUntitledFile: (NSApplication *)application
{
  return NO;
}

- (void) buildMainMenu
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

  if ([NSApp mainMenu] != nil)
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
                                  @selector (showPrefPanel:), @",", self)];
#ifdef GNUSTEP
  [appMenu addItem: YCodeMenuItem (@"Development Environment…",
                                  @selector (showDevelopmentEnvironment:), @"",
                                  self)];
  [appMenu addItem: YCodeMenuItem (@"Help", @selector (showHelp:), @"?", self)];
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
                                   @"n", self)];
  [fileMenu addItem: YCodeMenuItem (@"New Workspace...",
                                   @selector (newWorkspace:), @"", self)];
  [fileMenu addItem: YCodeMenuItem (@"Open Project...",
                                   @selector (openProject:), @"o", self)];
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
      addItem: YCodeMenuItem (@"New File", @selector (newFile:), @"", self)];
  [fileMenu addItem: YCodeMenuItem (@"Close File",
                                   @selector (closeCurrentFile:), @"w", self)];
  [fileMenu addItem: [NSMenuItem separatorItem]];
  [fileMenu
      addItem: YCodeMenuItem (@"Save", @selector (saveDocument:), @"s", self)];
  [fileMenu addItem: YCodeMenuItem (@"Save As...", @selector (saveDocumentAs:),
                                   @"S", self)];
  [fileMenu addItem: YCodeMenuItem (@"Save All", @selector (saveAllDocuments:),
                                   @"", self)];
  [fileMenu addItem: YCodeMenuItem (@"Save Project", @selector (saveProject:),
                                   @"", self)];
  [fileMenu
      addItem: YCodeMenuItem (@"Create .ycode.plist",
                             @selector (createProjectSettings:), @"", self)];
  [fileMenu addItem: YCodeMenuItem (@"Create buildtool.plist",
                                   @selector (createBuildtoolConfiguration:),
                                   @"", self)];
  [fileMenu
      addItem: YCodeMenuItem (@"Export ProjectCenter Project...",
                             @selector (exportProjectCenter:), @"", self)];
  [fileMenu addItem: [NSMenuItem separatorItem]];
  [fileMenu addItem: YCodeMenuItem (@"Page Setup...",
                                   @selector (runPageLayout:), @"P", self)];
  [fileMenu addItem: YCodeMenuItem (@"Print...", @selector (printDocument:),
                                   @"p", self)];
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
  [editMenu
      addItem: YCodeMenuItem (@"Find...", @selector (findInFile:), @"f", self)];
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
                                   @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Go to Definition",
                                   @selector (goToDefinition:), @"", self)];
  [editMenu
      addItem: YCodeMenuItem (@"Show Type and Documentation",
                             @selector (showCodeInformation:), @"", self)];
  [editMenu
      addItem: YCodeMenuItem (@"Document Symbols",
                             @selector (showDocumentSymbols:), @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Find References",
                                   @selector (findReferences:), @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Complete Code", @selector (completeCode:),
                                   @"", self)];
  [editMenu
      addItem: YCodeMenuItem (@"Live Diagnostics",
                             @selector (showCodeDiagnostics:), @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Open File Quickly…",
                                   @selector (quickOpenFile:), @"O", self)];
  [editMenu
      addItem: YCodeMenuItem (@"Go Back", @selector (goBack:), @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Rename Symbol…",
                                   @selector (renameSymbol:), @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Code Intelligence Status…",
                                   @selector (showCodeIntelligenceStatus:),
                                   @"", self)];
  [editMenu
      addItem: YCodeMenuItem (@"Restart Code Intelligence",
                             @selector (restartCodeIntelligence:), @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Replace...", @selector (replaceInFile:),
                                   @"", self)];
  [editMenu addItem: YCodeMenuItem (@"Replace in Project...",
                                   @selector (replaceInProject:), @"", self)];
  [editMenu addItem: [NSMenuItem separatorItem]];
  [editMenu addItem: YCodeMenuItem (@"Comment/Uncomment Lines",
                                   @selector (toggleLineComment:), @"", nil)];
  [editMenu
      addItem: YCodeMenuItem (@"Convert Tabs to Spaces",
                             @selector (convertTabsToSpaces:), @"", self)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"Edit"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: editMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (editMenu);

  viewMenu = [[NSMenu alloc] initWithTitle: @"View"];
  [viewMenu addItem: YCodeMenuItem (@"Show Navigator",
                                   @selector (toggleNavigator:), @"0", self)];
  [viewMenu addItem: YCodeMenuItem (@"Show Inspector",
                                   @selector (toggleInspector:), @"", self)];
  [viewMenu addItem: YCodeMenuItem (@"Show Debug Area",
                                   @selector (toggleBottomPanel:), @"", self)];
  menuItem = [[NSMenuItem alloc] initWithTitle: @"View"
                                        action: NULL
                                 keyEquivalent: @""];
  [menuItem setSubmenu: viewMenu];
  [mainMenu addItem: menuItem];
  RELEASE (menuItem);
  RELEASE (viewMenu);

  productMenu = [[NSMenu alloc] initWithTitle: projectMenuTitle];
  [productMenu
      addItem: YCodeMenuItem (@"Build", @selector (buildProject:), @"b", self)];
  [productMenu
      addItem: YCodeMenuItem (@"Clean", @selector (cleanProject:), @"k", self)];
  [productMenu
      addItem: YCodeMenuItem (@"Debug", @selector (debugProject:), @"", self)];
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
                                        @selector (debugAction:), @"", self);
      [item setTag: i];
      [item setImage: YCodeControlIcon ([debugIcons objectAtIndex: i], 16)];
      [debugMenu addItem: item];
    }
  [debugMenu addItem: YCodeMenuItem (@"Toggle Breakpoint at Selection",
                                    @selector (toggleBreakpoint:), @"", self)];
  [productMenu
      addItem: YCodeMenuItem (@"Run", @selector (runProject:), @"r", self)];
  [productMenu
      addItem: YCodeMenuItem (@"Stop", @selector (stopProject:), @".", self)];
  [productMenu
      addItem: YCodeMenuItem (@"Dependencies…", @selector (showDependencies:),
                             @"", self)];
  [productMenu addItem: YCodeMenuItem (@"UML Diagram",
                                      @selector (showUMLDiagram:), @"", self)];
  [productMenu addItem: YCodeMenuItem (@"Project Settings…",
                                      @selector (showProjectBuildSettings:),
                                      @"", self)];
  [productMenu addItem: YCodeMenuItem (@"Code Intelligence Settings…",
                                      @selector (showProjectCompilerSettings:),
                                      @"", self)];
  [productMenu addItem: [NSMenuItem separatorItem]];
  [productMenu
      addItem: YCodeMenuItem (@"Source Control...",
                             @selector (showSourceControl:), @"", self)];
  [productMenu addItem: YCodeMenuItem (@"Open Terminal",
                                      @selector (openTerminal:), @"", self)];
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
                                   @"", self)];
  [helpMenu addItem: YCodeMenuItem (@"Ycode Help", @selector (showHelp:), @"?",
                                   self)];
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

- (NSApplicationTerminateReply) applicationShouldTerminate:
    (NSApplication *)sender
{
  NSEnumerator *documents = [[[NSDocumentController sharedDocumentController]
      documents] objectEnumerator];
  YCodeProject *project;
  while ((project = [documents nextObject]) != nil)
    if (![project canCloseDocument])
      return NSTerminateCancel;

  NSMutableArray *activeProjects = [NSMutableArray array];
  NSMutableArray *names = [NSMutableArray array];
  documents = [[[NSDocumentController sharedDocumentController] documents]
      objectEnumerator];
  while ((project = [documents nextObject]) != nil)
    if ([[project buildSystem] isBusy])
      {
        [activeProjects addObject: project];
        [names addObject: [project displayName]];
      }
  if ([activeProjects count])
    {
      NSAlert *alert = AUTORELEASE ([NSAlert new]);
      [alert setMessageText: @"Terminate running processes and quit?"];
      [alert
          setInformativeText:
              [NSString
                  stringWithFormat:
                      @"These projects still have an active program, debugger, build or test:\n\n%@\n\nTerminate them before quitting, or cancel to keep working.",
                      [names componentsJoinedByString: @"\n"]]];
      [alert addButtonWithTitle: @"Cancel"];
      [alert addButtonWithTitle: @"Terminate and Quit"];
      if ([alert runModal] != NSAlertSecondButtonReturn)
        return NSTerminateCancel;
      documents = [activeProjects objectEnumerator];
      while ((project = [documents nextObject]) != nil)
        [[project buildSystem] stop];
    }
  return NSTerminateNow;
}

- (void) applicationWillTerminate: (NSNotification *)aNotif
{
  // Clean up
  if (windowController)
    {
      [windowController closeProject];
    }
}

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

- (IBAction) newDocument: (id)sender
{
  [self newProject: sender];
}

- (IBAction) openDocument: (id)sender
{
  [self openProject: sender];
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
      NSURL *fileURL = YCodeFileURLFromPath ([newProject projectPath]);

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

- (IBAction) runPageLayout: (id)sender
{
  NSPrintInfo *info = [[NSPrintInfo sharedPrintInfo] copy];
  if ([[NSPageLayout pageLayout] runModalWithPrintInfo: info] == NSOKButton)
    [NSPrintInfo setSharedPrintInfo: info];
  RELEASE (info);
}

- (IBAction) printDocument: (id)sender
{
  YCodeEditorDocument *document =
      [[self currentEditorController] currentDocument];
  NSPrintOperation *operation =
      [document printOperationWithPrintInfo: [NSPrintInfo sharedPrintInfo]];
  if (operation != nil)
    [operation runOperation];
}

- (IBAction) saveDocument: (id)sender
{
  YCodeEditorController *editor = [self currentEditorController];
  if ([editor currentDocument])
    {
      if (![editor saveCurrentFile])
        {
          NSAlert *alert = [[NSAlert alloc] init];
          [alert setMessageText: @"Unable to save file"];
          [alert
              setInformativeText:
                  [NSString
                      stringWithFormat:
                          @"Could not save %@. Your changes remain open in the editor.",
                          [[editor currentDocument] filePath]]];
          [alert addButtonWithTitle: @"OK"];
          [alert runModal];
          RELEASE (alert);
        }
      return;
    }
  [self saveActiveProjectShowingPanel: NO];
}

- (IBAction) saveDocumentAs: (id)sender
{
  [self saveActiveProjectShowingPanel: YES];
}

- (IBAction) saveProject: (id)sender
{
  [self saveActiveProjectShowingPanel: NO];
}

- (IBAction) createProjectSettings: (id)sender
{
  YCodeProject *project = [self currentProject];
  if (![project canCreateSettingsFile])
    return;
  NSError *error = nil;
  if (![project createSettingsFile: &error])
    {
      [[NSAlert alertWithError: error] runModal];
      return;
    }
  [[project editorController]
      openFile: [[project projectDirectoryPath]
                   stringByAppendingPathComponent: @".ycode.plist"]];
}

- (IBAction) createBuildtoolConfiguration: (id)sender
{
  YCodeProject *project = [self currentProject];
  if (![[project projectPath] length])
    return;
  NSString *path = [[project projectDirectoryPath]
      stringByAppendingPathComponent: @"buildtool.plist"];
  if (![[NSFileManager defaultManager] fileExistsAtPath: path])
    {
      NSError *error = nil;
      if (![project createBuildtoolConfiguration: &error])
        {
          [[NSAlert alertWithError: error] runModal];
          return;
        }
    }
  [[project editorController] openFile: path];
}

- (IBAction) exportProjectCenter: (id)sender
{
  YCodeProject *project = [self currentProject];
  if (!project)
    return;
  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setTitle: @"Export ProjectCenter Project"];
  [panel setAllowedFileTypes: [NSArray arrayWithObject: @"pcproj"]];
  [panel
      setDirectoryURL: [NSURL fileURLWithPath: [project projectDirectoryPath]]];
  NSString *name = [[[project projectPath] lastPathComponent]
      stringByDeletingPathExtension];
  [panel
      setNameFieldStringValue: [name stringByAppendingPathExtension: @"pcproj"]];
  if ([panel runModal] != NSModalResponseOK)
    return;
  NSError *error = nil;
  if (![project exportProjectCenterToPath: [[panel URL] path] error: &error])
    {
      NSAlert *alert = [NSAlert alertWithError: error];
      [alert runModal];
    }
}

- (IBAction) saveDocumentTo: (id)sender
{
  [self saveActiveProjectShowingPanel: YES];
}

- (IBAction) saveAllDocuments: (id)sender
{
  [self saveActiveProjectShowingPanel: NO];
}

- (BOOL) saveActiveProjectShowingPanel: (BOOL)showPanel
{
  YCodeProject *project
      = (YCodeProject *)[[NSDocumentController sharedDocumentController]
          currentDocument];
  NSString *projectPath = nil;

  if (project == nil || ![project isKindOfClass: [YCodeProject class]])
    {
      NSBeep ();
      return NO;
    }

  projectPath = [project projectPath];

  BOOL importedProject = [project isProjectCenterProject];
  if (![project isDirectoryProject]
      && (showPanel || projectPath == nil || [projectPath length] == 0))
    {
      NSSavePanel *panel = [NSSavePanel savePanel];
      NSString *name = @"Project.xcodeproj";

      if (projectPath != nil && [projectPath length] > 0)
        {
          name = [projectPath lastPathComponent];
          if (importedProject)
            name = [[name stringByDeletingPathExtension]
                stringByAppendingPathExtension: @"xcodeproj"];
          [panel
              setDirectoryURL: [NSURL
                                  fileURLWithPath: [project
                                                      projectDirectoryPath]]];
        }

      [panel setTitle: @"Save Project"];
      [panel setNameFieldStringValue: name];
      [panel setAllowedFileTypes: [NSArray arrayWithObject: @"xcodeproj"]];

      if ([panel runModal] != NSModalResponseOK)
        {
          return NO;
        }

      projectPath = [[panel URL] path];
      if (projectPath == nil || [projectPath length] == 0)
        {
          return NO;
        }
    }

  NSError *error = nil;
  if (![project saveProjectToPath: projectPath error: &error])
    {
      NSAlert *alert = [[NSAlert alloc] init];
      [alert setMessageText: @"Unable to save project"];
      [alert
          setInformativeText:
              error
                  ? [error localizedDescription]
                  : @"The project could not be saved to the selected location."];
      [alert addButtonWithTitle: @"OK"];
      [alert runModal];
      RELEASE (alert);
      return NO;
    }

  [[project windowControllers] makeObjectsPerformSelector: @selector
                               (synchronizeWindowTitleWithDocumentName)];
  return YES;
}

- (BOOL) application: (NSApplication *)application openFile: (NSString *)fileName
{
  NSError *error = nil;
  BOOL opened = [(
      YCodeDocumentController *)[NSDocumentController sharedDocumentController]
      openWorkspaceFile: fileName
                  error: &error];
  if (!opened && error)
    [[NSDocumentController sharedDocumentController] presentError: error];
  return opened;
}

- (void) updateApplicationMenuName
{
#ifdef GNUSTEP
  // GNUstep uses the main menu itself as the application menu.
  return;
#else
  NSString *applicationName =
      [[[NSBundle mainBundle] infoDictionary] objectForKey: @"ApplicationName"];
  NSMenu *mainMenu = [NSApp mainMenu];
  NSMenuItem *applicationItem = nil;
  NSMenu *applicationMenu = nil;

  if (applicationName == nil || [applicationName length] == 0)
    {
      applicationName = [[NSProcessInfo processInfo] processName];
    }

  if (mainMenu == nil || [[mainMenu itemArray] count] == 0)
    {
      return;
    }

  applicationItem = [[mainMenu itemArray] objectAtIndex: 0];
  applicationMenu = [applicationItem submenu];

  [applicationItem setTitle: applicationName];
  if (applicationMenu != nil)
    {
      NSMenuItem *infoItem = nil;

      [applicationMenu setTitle: applicationName];
      if ([[applicationMenu itemArray] count] > 0)
        {
          infoItem = [[applicationMenu itemArray] objectAtIndex: 0];
          if ([[infoItem title] isEqualToString: @"Info"])
            {
              [infoItem setTitle: applicationName];
              [[infoItem submenu] setTitle: applicationName];
            }
        }

      [self updateApplicationNameItemsInMenu: applicationMenu
                                     appName: applicationName];
    }
#endif
}

- (void) updateApplicationNameItemsInMenu: (NSMenu *)menu
                                 appName: (NSString *)applicationName
{
  NSEnumerator *enumerator = nil;
  NSMenuItem *item = nil;

  if (menu == nil)
    {
      return;
    }

  enumerator = [[menu itemArray] objectEnumerator];
  while ((item = [enumerator nextObject]) != nil)
    {
      if ([[item title] isEqualToString: @"Hide"])
        {
          [item setTitle: [NSString
                             stringWithFormat: @"Hide %@", applicationName]];
        }
      else if ([[item title] isEqualToString: @"Quit"])
        {
          [item setTitle: [NSString
                             stringWithFormat: @"Quit %@", applicationName]];
        }

      [self updateApplicationNameItemsInMenu: [item submenu]
                                     appName: applicationName];
    }
}

- (void) connectDocumentMenuActions
{
  NSMenu *mainMenu = [NSApp mainMenu];
  NSEnumerator *enumerator = nil;
  NSMenuItem *item = nil;

  if (mainMenu == nil)
    {
      return;
    }

  enumerator = [[mainMenu itemArray] objectEnumerator];
  while ((item = [enumerator nextObject]) != nil)
    {
      [self connectDocumentMenuActionsInMenu: [item submenu]];
    }
}

- (void) connectDocumentMenuActionsInMenu: (NSMenu *)menu
{
  NSEnumerator *enumerator = nil;
  NSMenuItem *item = nil;

  if (menu == nil)
    {
      return;
    }

  enumerator = [[menu itemArray] objectEnumerator];
  while ((item = [enumerator nextObject]) != nil)
    {
      SEL action = [item action];

      if (action == @selector (newDocument:))
        {
          [item setTarget: self];
          [item setAction: @selector (newProject:)];
        }
      else if (action == @selector (openDocument:))
        {
          [item setTarget: self];
          [item setAction: @selector (openProject:)];
        }
      else if (action == @selector (showHelp:))
        {
          [item setTarget: self];
        }
      else if (action == @selector (saveDocument:)
               || action == @selector (saveDocumentAs:)
               || action == @selector (saveDocumentTo:)
               || action == @selector (saveAllDocuments:))
        {
          [item setTarget: self];
        }

      [self connectDocumentMenuActionsInMenu: [item submenu]];
    }
}

- (YCodeProject *) currentProject
{
  id document =
      [[NSDocumentController sharedDocumentController] currentDocument];

  if ([document isKindOfClass: [YCodeProject class]])
    {
      return document;
    }

  return nil;
}

- (YCodeWindowController *) currentProjectWindowController
{
  YCodeProject *project = [self currentProject];
  NSWindow *keyWindow = [NSApp keyWindow];
  NSEnumerator *enumerator = nil;
  YCodeWindowController *controller = nil;

  if (project == nil)
    {
      return nil;
    }

  enumerator = [[project windowControllers] objectEnumerator];
  while ((controller = [enumerator nextObject]) != nil)
    {
      if ([controller window] == keyWindow)
        {
          return controller;
        }
    }

  return [[project windowControllers] count] > 0
             ? [[project windowControllers] objectAtIndex: 0]
             : nil;
}

- (YCodeEditorController *) currentEditorController
{
  return [[self currentProject] editorController];
}

- (IBAction) newFile: (id)sender
{
  [[self currentEditorController] newFile: sender];
}

- (IBAction) closeCurrentFile: (id)sender
{
  [[self currentEditorController] closeCurrentFile: sender];
}

- (IBAction) findInFile: (id)sender
{
  [[self currentEditorController] findInFile: sender];
}

- (IBAction) replaceInFile: (id)sender
{
  [[self currentEditorController] replaceInFile: sender];
}

- (IBAction) goToDefinition: (id)sender
{
  [[self currentEditorController] goToDefinition: sender];
}

- (void) showCodeInformation: (id)sender
{
  [[self currentEditorController] showCodeInformation: sender];
}

- (void) showDocumentSymbols: (id)sender
{
  [[self currentEditorController] showDocumentSymbols: sender];
}

- (void) findReferences: (id)sender
{
  [[self currentEditorController] findReferences: sender];
}

- (void) completeCode: (id)sender
{
  [[self currentEditorController] completeCode: sender];
}

- (void) showCodeDiagnostics: (id)sender
{
  [[self currentEditorController] showCodeDiagnostics: sender];
}

- (void) quickOpenFile: (id)sender
{
  [[self currentEditorController] quickOpenFile: sender];
}

- (IBAction) goBack: (id)sender
{
  [[self currentEditorController] goBack: sender];
}

- (void) renameSymbol: (id)sender
{
  [[self currentEditorController] renameSymbol: sender];
}

- (void) showCodeIntelligenceStatus: (id)sender
{
  [[self currentEditorController] showCodeIntelligenceStatus: sender];
}

- (IBAction) restartCodeIntelligence: (id)sender
{
  [[self currentEditorController] restartCodeIntelligence: sender];
}

- (IBAction) completeWord: (id)sender
{
  [[[[self currentEditorController] currentDocument] textView]
      complete: sender];
}

- (IBAction) convertTabsToSpaces: (id)sender
{
  [(YCodeTextView *)[[[self currentEditorController] currentDocument] textView]
      convertTabsToSpaces: sender];
}

- (IBAction) replaceInProject: (id)sender
{
  [[self currentProjectWindowController] replaceInProject: sender];
}

- (IBAction) showUMLDiagram: (id)sender
{
  [[self currentProject] showUMLDiagram];
}

- (IBAction) showDependencies: (id)sender
{
  [[self currentProject] showDependencies];
}

- (IBAction) showProjectBuildSettings: (id)sender
{
  [[self currentProject] showBuildSettings];
}

- (IBAction) showSourceControl: (id)sender
{
  [[self currentProjectWindowController] showSourceControl: sender];
}

- (IBAction) buildProject: (id)sender
{
  YCodeWindowController *controller = [self currentProjectWindowController];

  if (controller != nil)
    {
      [controller buildProject: sender];
    }
  else
    {
      NSBeep ();
    }
}

- (IBAction) cleanProject: (id)sender
{
  YCodeProject *project = [self currentProject];

  if (project != nil)
    {
      [project cleanProject];
    }
  else
    {
      NSBeep ();
    }
}

- (BOOL) validateMenuItem: (NSMenuItem *)item
{
  SEL action = [item action];
  if (action == @selector (printDocument:))
    return [[[self currentEditorController] currentDocument] textView] != nil;
  if (action == @selector (replaceInProject:)
      || action == @selector (showSourceControl:))
    return [self currentProject] != nil;
  if (action == @selector (openTerminal:))
    {
      YCodeWindowController *controller =
          [self currentProjectWindowController];
      [item setTitle: [controller isTerminalVisible] ? @"Close Terminal"
                                                    : @"Open Terminal"];
      return controller != nil;
    }
  if (action == @selector (createBuildtoolConfiguration:))
    return [[[self currentProject] projectPath] length] > 0;
  if (action == @selector (createProjectSettings:))
    return [[self currentProject] canCreateSettingsFile];
  if (action == @selector (showUMLDiagram:))
    return [self currentProject] != nil;
  if (action == @selector (showDependencies:))
    return [[self currentProject] isWorkspace] ||
           [[self currentProject] isProjectCenterProject] ||
           [[[[self currentProject] projectPath] pathExtension]
               isEqual: @"xcodeproj"];
  if (action == @selector (showProjectBuildSettings:))
    return [[self currentProject] isProjectCenterProject] ||
           [[[[self currentProject] projectPath] pathExtension]
               isEqual: @"xcodeproj"];
  if (action == @selector (showProjectCompilerSettings:))
    return [[self currentProject] projectPath] != nil;
  if (action == @selector (showCodeIntelligenceStatus:))
    return [self currentEditorController] != nil;
  if (action == @selector (quickOpenFile:))
    return [self currentProject] != nil;
  if (action == @selector (completeCode:))
    return [[[self currentEditorController] currentDocument] textView] != nil;
  if (action == @selector (goToDefinition:)
      || action == @selector (showCodeInformation:)
      || action == @selector (showDocumentSymbols:)
      || action == @selector (findReferences:)
      || action == @selector (renameSymbol:)
      || action == @selector (showCodeDiagnostics:))
    return [[self currentEditorController] canGoToDefinition];
  if (action == @selector (goBack:))
    return [[self currentEditorController] canGoBack];
  if (action == @selector (restartCodeIntelligence:))
    return [self currentEditorController] != nil &&
           [YCodeLanguageServer executablePath] != nil;
  if (action == @selector (completeWord:))
    return [YCodePreferences wordCompletionEnabled] &&
           [[[[self currentEditorController] currentDocument] textView]
               isEditable];
  if (action == @selector (convertTabsToSpaces:))
    return [[[[self currentEditorController] currentDocument] textView]
        isEditable];
  if (action == @selector (findInFile:)
      || action == @selector (replaceInFile:))
    return [[[self currentEditorController] currentDocument] textView] != nil;
  if (action == @selector (exportProjectCenter:))
    return [self currentProject] != nil;
  if (action == @selector (debugProject:) || action == @selector (debugAction:)
      || action == @selector (toggleBreakpoint:))
    return [[self currentProjectWindowController]
        validateDebuggerAction: action
                           tag: [item tag]];
  return YES;
}

- (IBAction) debugProject: (id)sender
{
  [[self currentProjectWindowController] debugProject: sender];
}

- (IBAction) openTerminal: (id)sender
{
  YCodeWindowController *controller = [self currentProjectWindowController];
  [controller openTerminal: sender];
  if ([sender isKindOfClass: [NSMenuItem class]])
    [sender setTitle: [controller isTerminalVisible] ? @"Close Terminal"
                                                    : @"Open Terminal"];
}

- (IBAction) debugAction: (id)sender
{
  [[self currentProjectWindowController] debugAction: sender];
}

- (IBAction) toggleBreakpoint: (id)sender
{
  [[self currentProjectWindowController] toggleBreakpoint: sender];
}

- (IBAction) runProject: (id)sender
{
  YCodeWindowController *controller = [self currentProjectWindowController];

  if (controller != nil)
    {
      [controller runProject: sender];
    }
  else
    {
      NSBeep ();
    }
}

- (IBAction) stopProject: (id)sender
{
  YCodeWindowController *controller = [self currentProjectWindowController];

  if (controller != nil)
    {
      [controller stopProject: sender];
    }
  else
    {
      NSBeep ();
    }
}

- (IBAction) toggleNavigator: (id)sender
{
  [[self currentProjectWindowController] toggleNavigator: sender];
}

- (IBAction) toggleInspector: (id)sender
{
  [[self currentProjectWindowController] toggleInspector: sender];
}

- (IBAction) toggleBottomPanel: (id)sender
{
  [[self currentProjectWindowController] toggleBottomPanel: sender];
}

- (void) refreshEditorColorWells
{
  NSArray *keys = [YCodeSyntaxHighlighter colorPreferenceKeys];
  NSUInteger i;
  for (i = 0; i < [_editorColorWells count]; i++)
    [[_editorColorWells objectAtIndex: i]
        setColor: [YCodeSyntaxHighlighter
                     preferredColorForKey: [keys objectAtIndex: i]]];
}

- (void) changeEditorColor: (NSColorWell *)sender
{
  NSString *key = [[YCodeSyntaxHighlighter colorPreferenceKeys]
      objectAtIndex: [sender tag]];
  [YCodeSyntaxHighlighter setPreferredColor: [sender color] forKey: key];
  [self refreshEditorColorWells];
}

- (void) resetEditorColors: (id)sender
{
  [YCodeSyntaxHighlighter resetColorPreferences];
  [self refreshEditorColorWells];
}

- (void) changeFileWatching: (id)sender
{
  [YCodePreferences
      setFileWatchingEnabled: [_fileWatchingCheckbox state] == NSOnState];
}

- (void) changeTabPreferences: (id)sender
{
  [YCodePreferences
      setControlIndentWidth: [_controlIndentChoice indexOfSelectedItem] + 1];
  [YCodePreferences setTabWidth: [_tabWidthChoice indexOfSelectedItem] + 1
                      useSpaces: [_spacesForTabs state] == NSOnState
             useProjectSettings: [_projectIndentation state] == NSOnState];
}

- (void) setupTabPreferences
{
  _tabPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _tabPreferencesView];
  NSTextField *label = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 404, 190, 24)]);
  [label setStringValue: @"Tab / indent width (spaces):"];
  [label setEditable: NO];
  [label setSelectable: NO];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [_tabPreferencesView addSubview: label];
  _tabWidthChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (260, 401, 110, 28)
          pullsDown: NO]);
  NSUInteger width;
  for (width = 1; width <= 16; width++)
    [_tabWidthChoice
        addItemWithTitle: [NSString
                             stringWithFormat: @"%lu", (unsigned long)width]];
  [_tabWidthChoice setTarget: self];
  [_tabWidthChoice setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _tabWidthChoice];
  _spacesForTabs = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 360, 350, 28)]);
  [_spacesForTabs setButtonType: NSSwitchButton];
  [_spacesForTabs setTitle: @"Insert spaces instead of tab characters"];
  [_spacesForTabs setTarget: self];
  [_spacesForTabs setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _spacesForTabs];
  _projectIndentation = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 320, 350, 28)]);
  [_projectIndentation setButtonType: NSSwitchButton];
  [_projectIndentation setTitle: @"Honor project .clang-format settings"];
  [_projectIndentation setTarget: self];
  [_projectIndentation setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _projectIndentation];
  NSTextField *controlLabel = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 276, 230, 24)]);
  [controlLabel setStringValue: @"Auto indentation (spaces):"];
  [controlLabel setEditable: NO];
  [controlLabel setSelectable: NO];
  [controlLabel setBezeled: NO];
  [controlLabel setDrawsBackground: NO];
  [_tabPreferencesView addSubview: controlLabel];
  _controlIndentChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (260, 273, 110, 28)
          pullsDown: NO]);
  for (width = 1; width <= 16; width++)
    [_controlIndentChoice
        addItemWithTitle: [NSString
                             stringWithFormat: @"%lu", (unsigned long)width]];
  [_controlIndentChoice setTarget: self];
  [_controlIndentChoice setAction: @selector (changeTabPreferences:)];
  [_tabPreferencesView addSubview: _controlIndentChoice];
  NSTextField *hint = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 140, 350, 120)]);
  [hint
      setStringValue:
          @"Auto indentation adds spaces after control statements and opening braces, and removes the same amount after closing braces. It is independent of tab width and project settings. Changes apply immediately; existing whitespace is preserved."];
  [hint setEditable: NO];
  [hint setSelectable: NO];
  [hint setBezeled: NO];
  [hint setDrawsBackground: NO];
  [hint setFont: [NSFont systemFontOfSize: 12]];
  [_tabPreferencesView addSubview: hint];
}

- (void) refreshTerminalPreferences
{
  NSFont *font = [YCodePreferences terminalFont];
  [_terminalFontChoice
      setTitle: [NSString stringWithFormat: @"%@ — %g pt…", [font displayName],
                                          (double)[font pointSize]]];
  [_terminalCursorWell setColor: [YCodePreferences terminalCursorColor]];
  [_terminalCursorShapeChoice
      selectItemAtIndex: [YCodePreferences terminalCursorShape]];
  NSString *lines = [NSString
      stringWithFormat: @"%lu", (unsigned long)
                                   [YCodePreferences terminalScrollbackLines]];
  if ([_terminalScrollbackChoice indexOfItemWithTitle: lines] < 0)
    [_terminalScrollbackChoice addItemWithTitle: lines];
  [_terminalScrollbackChoice selectItemWithTitle: lines];
  [_terminalForegroundWell
      setColor: [YCodePreferences terminalForegroundColor]];
  [_terminalBackgroundWell
      setColor: [YCodePreferences terminalBackgroundColor]];
  [_terminalBellCheckbox setState: [YCodePreferences terminalAudibleBell]
                                      ? NSOnState
                                      : NSOffState];
  [_terminalBlinkCheckbox setState: [YCodePreferences terminalCursorBlink]
                                       ? NSOnState
                                       : NSOffState];
}

- (void) changeTerminalPreferences: (id)sender
{
  if (sender == _terminalCursorWell)
    [YCodePreferences setTerminalCursorColor: [_terminalCursorWell color]];
  else if (sender == _terminalCursorShapeChoice)
    [YCodePreferences setTerminalCursorShape: [_terminalCursorShapeChoice
                                                 indexOfSelectedItem]];
  else if (sender == _terminalForegroundWell
           || sender == _terminalBackgroundWell)
    [YCodePreferences
        setTerminalForegroundColor: [_terminalForegroundWell color]
                   backgroundColor: [_terminalBackgroundWell color]];
  else if (sender == _terminalScrollbackChoice)
    [YCodePreferences
        setTerminalScrollbackLines: [[_terminalScrollbackChoice
                                       titleOfSelectedItem] integerValue]];
  else if (sender == _terminalBellCheckbox)
    [YCodePreferences
        setTerminalAudibleBell: [_terminalBellCheckbox state] == NSOnState];
  else if (sender == _terminalBlinkCheckbox)
    [YCodePreferences
        setTerminalCursorBlink: [_terminalBlinkCheckbox state] == NSOnState];
  // Do not refresh active wells here: setColor: writes back to the shared
  // Color panel and can overwrite an in-progress color selection.
}

- (void) resetTerminalPreferences: (id)sender
{
  [_terminalForegroundWell deactivate];
  [_terminalBackgroundWell deactivate];
  [_terminalCursorWell deactivate];
  [YCodePreferences resetTerminalPreferences];
  [self refreshTerminalPreferences];
}

- (void) setupTerminalPreferences
{
  _terminalPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _terminalPreferencesView];
  NSArray *labels = [NSArray
      arrayWithObjects: @"Fixed-pitch font", @"Text color", @"Background color",
                       @"Cursor color", @"Cursor shape",
                       @"Scrollback lines (0 = none)", nil];
  CGFloat positions[] = { 410, 340, 300, 260, 220, 180 };
  NSUInteger i;
  for (i = 0; i < [labels count]; i++)
    {
      NSTextField *label = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (20, positions[i], 240, 22)]);
      [label setStringValue: [labels objectAtIndex: i]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_terminalPreferencesView addSubview: label];
    }
  _terminalFontChoice = AUTORELEASE ([[YCodeTerminalFontButton alloc]
      initWithFrame: NSMakeRect (20, 375, 350, 28)]);
  [_terminalFontChoice setBezelStyle: NSRoundedBezelStyle];
  [_terminalFontChoice
      setToolTip:
          @"Choose a fixed-pitch font, 6–72 points, in the Fonts panel."];
  _terminalCursorWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (300, 258, 70, 28)]);
  _terminalCursorShapeChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (195, 218, 175, 28)
          pullsDown: NO]);
  [_terminalCursorShapeChoice
      addItemsWithTitles: [NSArray arrayWithObjects: @"Program controlled",
                                                   @"Block", @"Outline",
                                                   @"Vertical line",
                                                   @"Underline", nil]];
  _terminalScrollbackChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (265, 178, 105, 28)
          pullsDown: NO]);
  [_terminalScrollbackChoice
      addItemsWithTitles: [NSArray arrayWithObjects: @"0", @"1000", @"5000",
                                                   @"10000", @"50000", nil]];
  _terminalForegroundWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (300, 338, 70, 28)]);
  _terminalBackgroundWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (300, 298, 70, 28)]);
  _terminalBellCheckbox = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 140, 350, 28)]);
  [_terminalBellCheckbox setButtonType: NSSwitchButton];
  [_terminalBellCheckbox setTitle: @"Audible terminal bell"];
  _terminalBlinkCheckbox = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 105, 350, 28)]);
  [_terminalBlinkCheckbox setButtonType: NSSwitchButton];
  [_terminalBlinkCheckbox setTitle: @"Allow programs to blink the cursor"];
  NSArray *controls = [NSArray
      arrayWithObjects: _terminalFontChoice, _terminalCursorWell,
                       _terminalCursorShapeChoice, _terminalScrollbackChoice,
                       _terminalForegroundWell, _terminalBackgroundWell,
                       _terminalBellCheckbox, _terminalBlinkCheckbox, nil];
  NSEnumerator *enumerator = [controls objectEnumerator];
  NSControl *control;
  while ((control = [enumerator nextObject]) != nil)
    {
      [control setTarget: self];
      [control setAction: @selector (changeTerminalPreferences:)];
      [_terminalPreferencesView addSubview: control];
    }
  [_terminalFontChoice setAction: @selector (chooseTerminalFont:)];
  [_terminalForegroundWell setContinuous: YES];
  [_terminalBackgroundWell setContinuous: YES];
  [_terminalCursorWell setContinuous: YES];
  NSTextField *hint = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (20, 58, 350, 42)]);
  [hint
      setStringValue:
          @"Changes apply immediately to all terminals.\nReducing scrollback discards the oldest lines."];
  [hint setFont: [NSFont systemFontOfSize: 12]];
  [hint setEditable: NO];
  [hint setBezeled: NO];
  [hint setDrawsBackground: NO];
  [_terminalPreferencesView addSubview: hint];
  NSButton *reset = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
  [reset setTitle: @"Restore Defaults"];
  [reset setBezelStyle: NSRoundedBezelStyle];
  [reset setTarget: self];
  [reset setAction: @selector (resetTerminalPreferences:)];
  [_terminalPreferencesView addSubview: reset];
}

- (void) refreshIssueColors
{
  NSArray *severities =
      [NSArray arrayWithObjects: @"error", @"warning", @"note", nil];
  NSUInteger index;
  for (index = 0; index < [_issueColorWells count]; index++)
    [[_issueColorWells objectAtIndex: index]
        setColor: [YCodePreferences
                     issueColorForSeverity: [severities objectAtIndex: index]]];
}

- (void) changeIssueColor: (id)sender
{
  NSArray *severities =
      [NSArray arrayWithObjects: @"error", @"warning", @"note", nil];
  NSUInteger index = [_issueColorWells indexOfObjectIdenticalTo: sender];
  if (index != NSNotFound)
    [YCodePreferences setIssueColor: [sender color]
                        forSeverity: [severities objectAtIndex: index]];
}

- (void) resetIssueColors: (id)sender
{
  [YCodePreferences resetIssueColors];
  [self refreshIssueColors];
}

- (void) setupIssuePreferences
{
  _issuePreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _issuePreferencesView];
  _issueColorWells = [NSMutableArray new];
  NSArray *labels =
      [NSArray arrayWithObjects: @"Errors", @"Warnings", @"Notes", nil];
  NSUInteger index;
  for (index = 0; index < [labels count]; index++)
    {
      CGFloat y = 405 - index * 40;
      NSTextField *label = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, y, 250, 24)]);
      [label setStringValue: [labels objectAtIndex: index]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_issuePreferencesView addSubview: label];
      NSColorWell *well = AUTORELEASE (
          [[NSColorWell alloc] initWithFrame: NSMakeRect (290, y, 80, 26)]);
      [well setContinuous: YES];
      [well setTarget: self];
      [well setAction: @selector (changeIssueColor:)];
      [_issueColorWells addObject: well];
      [_issuePreferencesView addSubview: well];
    }
  NSButton *reset = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
  [reset setTitle: @"Restore Defaults"];
  [reset setBezelStyle: NSRoundedBezelStyle];
  [reset setTarget: self];
  [reset setAction: @selector (resetIssueColors:)];
  [_issuePreferencesView addSubview: reset];
}

- (void) changeConnectionPreferences: (id)sender
{
  if (sender == _connectionColorWell)
    [YCodePreferences setConnectionLineColor: [_connectionColorWell color]];
  else
    [YCodePreferences
        setConnectionLineWidth: [_connectionWidthChoice indexOfSelectedItem]
                               + 1];
}

- (void) setupConnectionPreferences
{
  _connectionPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _connectionPreferencesView];
  NSArray *labels = [NSArray
      arrayWithObjects: @"Connection line color", @"Line width (points)",
                       @"Select a connection in the model viewer to",
                       @"show its path. Changes apply immediately.", nil];
  NSUInteger index;
  for (index = 0; index < [labels count]; index++)
    {
      NSTextField *label = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (20,
                                    index < 2 ? 405 - index * 40
                                              : 310 - (index - 2) * 22,
                                    350, 24)]);
      [label setStringValue: [labels objectAtIndex: index]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_connectionPreferencesView addSubview: label];
    }
  _connectionColorWell = AUTORELEASE (
      [[NSColorWell alloc] initWithFrame: NSMakeRect (290, 405, 80, 26)]);
  [_connectionColorWell setContinuous: YES];
  [_connectionColorWell setTarget: self];
  [_connectionColorWell setAction: @selector (changeConnectionPreferences:)];
  [_connectionPreferencesView addSubview: _connectionColorWell];
  _connectionWidthChoice = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (290, 365, 80, 26)
          pullsDown: NO]);
  for (index = 1; index <= 10; index++)
    [_connectionWidthChoice
        addItemWithTitle: [NSString
                             stringWithFormat: @"%lu", (unsigned long)index]];
  [_connectionWidthChoice setTarget: self];
  [_connectionWidthChoice setAction: @selector (changeConnectionPreferences:)];
  [_connectionPreferencesView addSubview: _connectionWidthChoice];
}

- (void) changeSystemBrowser: (id)sender
{
  [YCodePreferences
      setUseSystemBrowser: [_systemBrowserCheckbox state] == NSOnState];
}

- (void) selectPreferenceGroup: (id)sender
{
  if ([_fontChoices containsObject: [_preferencesPanel firstResponder]] ||
      [_preferencesPanel firstResponder] == _terminalFontChoice)
    [_preferencesPanel makeFirstResponder: _preferencesGroup];
  BOOL colors = [_preferencesGroup indexOfSelectedItem] == 0;
  [_colorPreferencesView setHidden: !colors];
  [_editorPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 1];
  [_fontPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 2];
  [_tabPreferencesView setHidden: [_preferencesGroup indexOfSelectedItem] != 3];
  [_terminalPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 4];
  [_connectionPreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 5];
  [_issuePreferencesView
      setHidden: [_preferencesGroup indexOfSelectedItem] != 6];
  [_runPreferencesView setHidden: [_preferencesGroup indexOfSelectedItem] != 7];
  if ([_editorPreferencesView isHidden])
    [_columnGuideColorWell deactivate];
  if ([_issuePreferencesView isHidden])
    [_issueColorWells makeObjectsPerformSelector: @selector (deactivate)];
  if ([_connectionPreferencesView isHidden])
    [_connectionColorWell deactivate];
  if ([_terminalPreferencesView isHidden])
    {
      [_terminalForegroundWell deactivate];
      [_terminalBackgroundWell deactivate];
      [_terminalCursorWell deactivate];
    }
  if (!colors)
    {
      NSEnumerator *enumerator = [_editorColorWells objectEnumerator];
      NSColorWell *well;
      while ((well = [enumerator nextObject]) != nil)
        [well deactivate];
    }
}

- (void) showProjectCompilerSettings: (id)sender
{
  if (![self currentProject])
    return;
  DESTROY (_compilerSettingsPanel);
  _compilerSettingsPanel =
      [[YCodeCompilerSettings alloc] initWithProject: [self currentProject]];
  [_compilerSettingsPanel show];
}

- (void) showCompilerDefaults: (id)sender
{
  DESTROY (_compilerSettingsPanel);
  _compilerSettingsPanel = [[YCodeCompilerSettings alloc] initWithProject: nil];
  [_compilerSettingsPanel show];
}

- (void) refreshLanguageServerPreferences
{
  NSArray *modes =
      [NSArray arrayWithObjects: @"automatic", @"disabled", @"custom", nil];
  [_languageServerMode
      selectItemAtIndex: [modes indexOfObject: [YCodePreferences
                                                 languageServerMode]]];
  [_languageServerPath setStringValue: [YCodePreferences languageServerPath]];
  [_languageServerPath
      setEnabled: [[YCodePreferences languageServerMode] isEqual: @"custom"]];
  NSString *path = [YCodeLanguageServer executablePath];
  NSString *status
      = path ? [NSString stringWithFormat: @"Available: %@", path]
        : [[YCodePreferences languageServerMode] isEqual: @"disabled"]
            ? @"Code intelligence is disabled."
            : @"clangd not found. Basic editing remains available.";
  [_languageServerStatus setStringValue: status];
  [_languageServerStatus setToolTip: status];
}

- (void) changeLanguageServerPreferences: (id)sender
{
  NSArray *modes =
      [NSArray arrayWithObjects: @"automatic", @"disabled", @"custom", nil];
  [YCodePreferences
      setLanguageServerMode: [modes objectAtIndex: [_languageServerMode
                                                     indexOfSelectedItem]]
                       path: [_languageServerPath stringValue]];
  [self refreshLanguageServerPreferences];
}

- (void) changeBuildtoolSource: (NSButton *)sender
{
  [YCodePreferences setBuildtoolSourceEnabled: [sender state] == NSOnState];
}

- (void) changeWordCompletion: (NSButton *)sender
{
  [YCodePreferences setWordCompletionEnabled: [sender state] == NSOnState];
}

- (void) changeMatchingDelimiters: (NSButton *)sender
{
  [YCodePreferences
      setHighlightMatchingDelimiters: [sender state] == NSOnState];
}

- (void) changeColumnGuideColor: (NSColorWell *)sender
{
  [YCodePreferences setColumnGuideColor: [sender color]];
}

- (void) changeColumnGuide: (id)sender
{
  [YCodePreferences setColumnGuideColumn: [_columnGuideField integerValue]];
  [_columnGuideField setIntegerValue: [YCodePreferences columnGuideColumn]];
  [YCodePreferences
      setColumnGuideEnabled: [_columnGuideCheckbox state] == NSOnState];
  [_columnGuideField setEnabled: [YCodePreferences columnGuideEnabled]];
}

- (void) changeEditorRulers: (NSButton *)sender
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  [defaults setBool: [sender state] != NSOnState
             forKey: @"YCodeHideEditorRulers"];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeEditorRulersDidChange"
                    object: nil];
}

- (void) refreshFontPreferences
{
  NSUInteger i;
  NSArray *panes = [YCodePreferences fontPanes];
  for (i = 0; i < [_fontChoices count]; i++)
    {
      NSFont *font = [YCodePreferences fontForPane: [panes objectAtIndex: i]];
      NSButton *choice = [_fontChoices objectAtIndex: i];
      NSString *name = [font displayName];
      if (![name length])
        name = [font fontName];
      [choice setTitle: [NSString stringWithFormat: @"%@ — %g pt", name,
                                                  (double)[font pointSize]]];
      /* Preview the chosen face while keeping the preference row readable. */
      [choice setFont: [[NSFontManager sharedFontManager]
                          convertFont: font
                               toSize: MIN (18, MAX (12, [font pointSize]))]];
      [choice setNeedsDisplay: YES];
    }
}

- (void) chooseTerminalFont: (NSButton *)sender
{
  [[sender window] makeKeyAndOrderFront: nil];
  [[sender window] makeMainWindow];
  [[sender window] makeFirstResponder: sender];
  NSFontManager *manager = [NSFontManager sharedFontManager];
  [manager setSelectedFont: [YCodePreferences terminalFont] isMultiple: NO];
  [manager orderFrontFontPanel: sender];
}

- (void) choosePreferenceFont: (NSButton *)sender
{
  [[sender window] makeKeyAndOrderFront: nil];
  [[sender window] makeMainWindow];
  [[sender window] makeFirstResponder: sender];
  NSFontManager *manager = [NSFontManager sharedFontManager];
  [manager setSelectedFont: [YCodePreferences
                               fontForPane: [[YCodePreferences fontPanes]
                                               objectAtIndex: [sender tag]]]
                isMultiple: NO];
  [manager orderFrontFontPanel: sender];
}

- (void) resetPreferenceFonts: (id)sender
{
  [YCodePreferences resetFonts];
  [_matchingDelimitersCheckbox
      setState: [YCodePreferences highlightMatchingDelimiters] ? NSOnState
                                                              : NSOffState];
  [self refreshFontPreferences];
  id responder = [_preferencesPanel firstResponder];
  if ([_fontChoices containsObject: responder])
    [[NSFontManager sharedFontManager]
        setSelectedFont: [YCodePreferences
                            fontForPane: [[YCodePreferences fontPanes]
                                            objectAtIndex: [responder tag]]]
             isMultiple: NO];
}

- (void) setupFontPreferences
{
  _fontPreferencesView = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
  [[_preferencesPanel contentView] addSubview: _fontPreferencesView];
  _fontChoices = [NSMutableArray new];
  NSArray *panes = [YCodePreferences fontPanes];
  NSUInteger i;
  for (i = 0; i < [panes count]; i++)
    {
      CGFloat y = 407 - i * 85;
      NSTextField *label = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, y, 350, 22)]);
      [label setStringValue: [panes objectAtIndex: i]];
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [_fontPreferencesView addSubview: label];
      NSButton *font = AUTORELEASE ([[YCodePreferenceFontButton alloc]
          initWithFrame: NSMakeRect (20, y - 34, 350, 30)]);
      [font setBezelStyle: NSRoundedBezelStyle];
      [font setTag: i];
      [font setToolTip: @"Choose the font and size in the Fonts panel"];
      [font setTarget: self];
      [font setAction: @selector (choosePreferenceFont:)];
      [_fontPreferencesView addSubview: font];
      [_fontChoices addObject: font];
    }
  NSButton *reset = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
  [reset setTitle: @"Restore Defaults"];
  [reset setBezelStyle: NSRoundedBezelStyle];
  [reset setTarget: self];
  [reset setAction: @selector (resetPreferenceFonts:)];
  [_fontPreferencesView addSubview: reset];
}

- (void) showPrefPanel: (id)sender
{
  if (!_preferencesPanel)
    {
      _preferencesPanel = [[YCodePreferencesPanel alloc]
          initWithContentRect: NSMakeRect (0, 0, 390, 540)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_preferencesPanel setTitle: @"Preferences"];
      [_preferencesPanel setReleasedWhenClosed: NO];
      [_preferencesPanel center];
      NSView *content = [_preferencesPanel contentView];
      _preferencesGroup = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (20, 498, 350, 28)
              pullsDown: NO]);
      [_preferencesGroup
          addItemsWithTitles: [NSArray
                                 arrayWithObjects: @"Editor Colors", @"Editor",
                                                  @"Fonts", @"Indentation",
                                                  @"Terminal",
                                                  @"Connection Line",
                                                  @"Issues", @"Run", nil]];
      [_preferencesGroup setTarget: self];
      [_preferencesGroup setAction: @selector (selectPreferenceGroup:)];
      [content addSubview: _preferencesGroup];
      _runPreferencesView = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 490)]);
      [content addSubview: _runPreferencesView];
      _systemBrowserCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 441, 350, 28)]);
      [_systemBrowserCheckbox setButtonType: NSSwitchButton];
      [_systemBrowserCheckbox setTitle: @"Use OS default browser for GSWeb"];
      [_systemBrowserCheckbox setTarget: self];
      [_systemBrowserCheckbox setAction: @selector (changeSystemBrowser:)];
      [_systemBrowserCheckbox
          setToolTip:
              @"Enabled by default. Turn off to prefer a registered GNUstep browser, with the OS default as fallback."];
      [_runPreferencesView addSubview: _systemBrowserCheckbox];
      _colorPreferencesView = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 450)]);
      [content addSubview: _colorPreferencesView];
      _editorPreferencesView = AUTORELEASE (
          [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 390, 490)]);
      [content addSubview: _editorPreferencesView];
      _buildtoolSourceCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 441, 350, 28)]);
      [_buildtoolSourceCheckbox setButtonType: NSSwitchButton];
      [_buildtoolSourceCheckbox setTitle: @"Open buildtool.plist as source"];
      [_buildtoolSourceCheckbox setTarget: self];
      [_buildtoolSourceCheckbox setAction: @selector (changeBuildtoolSource:)];
      [_buildtoolSourceCheckbox
          setToolTip:
              @"Applies when opening a buildtool.plist editor. Form remains available from its view selector."];
      [_editorPreferencesView addSubview: _buildtoolSourceCheckbox];
      _showEditorRulers = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 401, 350, 28)]);
      [_showEditorRulers setButtonType: NSSwitchButton];
      [_showEditorRulers setTitle: @"Show editor rulers (lines and columns)"];
      [_showEditorRulers setTarget: self];
      [_showEditorRulers setAction: @selector (changeEditorRulers:)];
      [_editorPreferencesView addSubview: _showEditorRulers];
      _matchingDelimitersCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 361, 350, 28)]);
      [_matchingDelimitersCheckbox setButtonType: NSSwitchButton];
      [_matchingDelimitersCheckbox setTitle: @"Highlight matching delimiters"];
      [_matchingDelimitersCheckbox setTarget: self];
      [_matchingDelimitersCheckbox
          setAction: @selector (changeMatchingDelimiters:)];
      [_editorPreferencesView addSubview: _matchingDelimitersCheckbox];
      _fileWatchingCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 321, 350, 28)]);
      [_fileWatchingCheckbox setButtonType: NSSwitchButton];
      [_fileWatchingCheckbox setTitle: @"Watch files for external changes"];
      [_fileWatchingCheckbox setTarget: self];
      [_fileWatchingCheckbox setAction: @selector (changeFileWatching:)];
      [_fileWatchingCheckbox
          setToolTip:
              @"Automatically update project folders and detect changes to open files."];
      [_editorPreferencesView addSubview: _fileWatchingCheckbox];
      _wordCompletionCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 281, 350, 28)]);
      [_wordCompletionCheckbox setButtonType: NSSwitchButton];
      [_wordCompletionCheckbox setTitle: @"Enable word and keyword completion"];
      [_wordCompletionCheckbox setTarget: self];
      [_wordCompletionCheckbox setAction: @selector (changeWordCompletion:)];
      [_wordCompletionCheckbox
          setToolTip:
              @"Suggest words and keywords after a short typing pause, or use Edit > Complete Word."];
      [_editorPreferencesView addSubview: _wordCompletionCheckbox];
      _columnGuideCheckbox = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (20, 241, 240, 28)]);
      [_columnGuideCheckbox setButtonType: NSSwitchButton];
      [_columnGuideCheckbox setTitle: @"Show column guide at column:"];
      [_columnGuideCheckbox setTarget: self];
      [_columnGuideCheckbox setAction: @selector (changeColumnGuide:)];
      [_editorPreferencesView addSubview: _columnGuideCheckbox];
      _columnGuideField = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (285, 243, 70, 24)]);
      [_columnGuideField setTarget: self];
      [_columnGuideField setAction: @selector (changeColumnGuide:)];
      [_columnGuideField
          setToolTip:
              @"Draw a guide after this many character columns. Enter a positive number (default 80)."];
      [_editorPreferencesView addSubview: _columnGuideField];
      NSTextField *guideColorLabel = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 201, 250, 24)]);
      [guideColorLabel setStringValue: @"Column guide color"];
      [guideColorLabel setEditable: NO];
      [guideColorLabel setSelectable: NO];
      [guideColorLabel setBezeled: NO];
      [guideColorLabel setDrawsBackground: NO];
      [_editorPreferencesView addSubview: guideColorLabel];
      _columnGuideColorWell = AUTORELEASE (
          [[NSColorWell alloc] initWithFrame: NSMakeRect (285, 201, 70, 26)]);
      [_columnGuideColorWell setContinuous: YES];
      [_columnGuideColorWell setTarget: self];
      [_columnGuideColorWell setAction: @selector (changeColumnGuideColor:)];
      [_editorPreferencesView addSubview: _columnGuideColorWell];
      NSTextField *serverLabel = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 154, 140, 24)]);
      [serverLabel setStringValue: @"Code intelligence"];
      [serverLabel setEditable: NO];
      [serverLabel setSelectable: NO];
      [serverLabel setBezeled: NO];
      [serverLabel setDrawsBackground: NO];
      [_editorPreferencesView addSubview: serverLabel];
      _languageServerMode = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (170, 152, 185, 28)
              pullsDown: NO]);
      [_languageServerMode
          addItemsWithTitles: [NSArray
                                 arrayWithObjects: @"Automatic", @"Disabled",
                                                  @"Custom executable", nil]];
      [_languageServerMode setTarget: self];
      [_languageServerMode
          setAction: @selector (changeLanguageServerPreferences:)];
      [_editorPreferencesView addSubview: _languageServerMode];
      NSTextField *pathLabel = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 119, 140, 24)]);
      [pathLabel setStringValue: @"clangd executable"];
      [pathLabel setEditable: NO];
      [pathLabel setSelectable: NO];
      [pathLabel setBezeled: NO];
      [pathLabel setDrawsBackground: NO];
      [_editorPreferencesView addSubview: pathLabel];
      _languageServerPath = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (170, 119, 185, 24)]);
      [_languageServerPath setTarget: self];
      [_languageServerPath
          setAction: @selector (changeLanguageServerPreferences:)];
      [_languageServerPath
          setToolTip:
              @"Overrides clangd only. Other servers use their language bundle settings. Press Return to apply."];
      [_editorPreferencesView addSubview: _languageServerPath];
      _languageServerStatus = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 53, 335, 54)]);
      [_languageServerStatus setEditable: NO];
      [_languageServerStatus setSelectable: YES];
      [_languageServerStatus setBezeled: NO];
      [_languageServerStatus setDrawsBackground: NO];
      [_languageServerStatus setFont: [NSFont systemFontOfSize: 11]];
      [_editorPreferencesView addSubview: _languageServerStatus];
      NSButton *compilerDefaults = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (170, 12, 185, 30)]);
      [compilerDefaults setTitle: @"Compiler defaults…"];
      [compilerDefaults setTarget: self];
      [compilerDefaults setAction: @selector (showCompilerDefaults:)];
      [_editorPreferencesView addSubview: compilerDefaults];
      [self setupFontPreferences];
      [self setupTabPreferences];
      [self setupTerminalPreferences];
      [self setupConnectionPreferences];
      [self setupIssuePreferences];
      _editorColorWells = [NSMutableArray new];
      NSArray *labels = [NSArray
          arrayWithObjects: @"Editor background", @"Plain text", @"Keywords",
                           @"Strings", @"Comments", @"Numbers",
                           @"Preprocessor directives", @"Types", @"Symbols",
                           @"Constants", @"Insertion cursor", nil];
      NSUInteger i;
      for (i = 0; i < [labels count]; i++)
        {
          CGFloat y = 405 - i * 30;
          NSTextField *label = AUTORELEASE (
              [[NSTextField alloc] initWithFrame: NSMakeRect (20, y, 250, 24)]);
          [label setStringValue: [labels objectAtIndex: i]];
          [label setEditable: NO];
          [label setSelectable: NO];
          [label setBezeled: NO];
          [label setDrawsBackground: NO];
          [_colorPreferencesView addSubview: label];
          NSColorWell *well = AUTORELEASE (
              [[NSColorWell alloc] initWithFrame: NSMakeRect (290, y, 80, 26)]);
          [well setTag: i];
          [well setTarget: self];
          [well setAction: @selector (changeEditorColor:)];
          [well setContinuous: YES];
          [_colorPreferencesView addSubview: well];
          [_editorColorWells addObject: well];
        }
      NSTextField *hint = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (20, 58, 350, 22)]);
      [hint setStringValue: @"Changes are saved and applied immediately."];
      [hint setEditable: NO];
      [hint setBezeled: NO];
      [hint setDrawsBackground: NO];
      [hint setFont: [NSFont systemFontOfSize: 12]];
      [_colorPreferencesView addSubview: hint];
      NSButton *reset = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (215, 16, 155, 30)]);
      [reset setTitle: @"Restore Defaults"];
      [reset setBezelStyle: NSRoundedBezelStyle];
      [reset setTarget: self];
      [reset setAction: @selector (resetEditorColors:)];
      [_colorPreferencesView addSubview: reset];
    }
  [self refreshEditorColorWells];
  [_buildtoolSourceCheckbox setState: [YCodePreferences buildtoolSourceEnabled]
                                         ? NSOnState
                                         : NSOffState];
  [_wordCompletionCheckbox setState: [YCodePreferences wordCompletionEnabled]
                                        ? NSOnState
                                        : NSOffState];
  [_matchingDelimitersCheckbox
      setState: [YCodePreferences highlightMatchingDelimiters] ? NSOnState
                                                              : NSOffState];
  [self refreshFontPreferences];
  [self refreshTerminalPreferences];
  [self refreshIssueColors];
  [_systemBrowserCheckbox
      setState: [YCodePreferences useSystemBrowser] ? NSOnState : NSOffState];
  [_fileWatchingCheckbox setState: [YCodePreferences fileWatchingEnabled]
                                      ? NSOnState
                                      : NSOffState];
  [_connectionColorWell setColor: [YCodePreferences connectionLineColor]];
  [_connectionWidthChoice
      selectItemAtIndex: [YCodePreferences connectionLineWidth] - 1];
  [_tabWidthChoice selectItemAtIndex: [YCodePreferences tabWidth] - 1];
  [_controlIndentChoice
      selectItemAtIndex: [YCodePreferences controlIndentWidth] - 1];
  [_spacesForTabs
      setState: [YCodePreferences useSpacesForTabs] ? NSOnState : NSOffState];
  [_projectIndentation setState: [YCodePreferences useProjectIndentation]
                                    ? NSOnState
                                    : NSOffState];
  [self refreshLanguageServerPreferences];
  [_columnGuideColorWell
      setColor: [YCodePreferences columnGuideColor]
                   ?: [[YCodeSyntaxHighlighter preferredColorForKey: @"text"]
                          colorWithAlphaComponent: 0.25]];
  [_columnGuideCheckbox
      setState: [YCodePreferences columnGuideEnabled] ? NSOnState : NSOffState];
  [_columnGuideField setIntegerValue: [YCodePreferences columnGuideColumn]];
  [_columnGuideField setEnabled: [YCodePreferences columnGuideEnabled]];
  [_showEditorRulers setState: [[NSUserDefaults standardUserDefaults]
                                  boolForKey: @"YCodeHideEditorRulers"]
                                  ? NSOffState
                                  : NSOnState];
  [self selectPreferenceGroup: nil];
  [_preferencesPanel makeKeyAndOrderFront: sender];
}

+ (NSString *) developmentEnvironmentSummary
{
  NSMutableString *summary = [NSMutableString
      stringWithFormat:
          @"Application: %@\nExecutable: %@\nclangd: %@\nDebugger: %@\nPATH: %@\n",
          [[NSBundle mainBundle] bundlePath],
          [[NSBundle mainBundle] executablePath],
          [YCodeLanguageServer executablePath] ?: @"Unavailable or disabled",
          [[NSUserDefaults standardUserDefaults] stringForKey: @"DebuggerPath"]
              ?: @"gdb (PATH)",
          [[[NSProcessInfo processInfo] environment] objectForKey: @"PATH"]
              ?: @""];
#ifdef __linux__
  NSString *maps = [NSString stringWithContentsOfFile: @"/proc/self/maps"
                                             encoding: NSUTF8StringEncoding
                                                error: NULL];
  NSMutableSet *libraries = [NSMutableSet set], *base = [NSMutableSet set];
  NSEnumerator *e =
      [[maps componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]))
    {
      NSRange start = [line rangeOfString: @"/"];
      if (start.location == NSNotFound)
        continue;
      NSString *path = [line substringFromIndex: start.location];
      if ([path rangeOfString: @"libgnustep-"].location != NSNotFound ||
          [path rangeOfString: @"libobjc.so"].location != NSNotFound ||
          [path rangeOfString: @"libXCode.so"].location != NSNotFound)
        [libraries addObject: path];
      if ([[path lastPathComponent] hasPrefix: @"libgnustep-base.so."])
        [base addObject: path];
    }
  [summary appendFormat: @"\nLoaded libraries:\n%@\n",
                        [[[libraries allObjects]
                            sortedArrayUsingSelector: @selector (compare:)]
                            componentsJoinedByString: @"\n"]];
  if ([base count] > 1)
    [summary
        appendString:
            @"\nCONFLICT: Multiple GNUstep Base libraries are loaded. Rebuild GNUstep GUI and its backend against the same Base version, then rebuild Ycode.\n"];
#else
  [summary
      appendFormat: @"\nFoundation: %@\nAppKit: %@\n",
                   [[NSBundle bundleForClass: [NSObject class]] bundlePath],
                   [[NSBundle bundleForClass: [NSView class]] bundlePath]];
#endif
  return summary;
}

- (void) showDevelopmentEnvironment: (id)sender
{
  if (!_environmentWindow)
    {
      _environmentWindow = [[NSWindow alloc]
          initWithContentRect: NSMakeRect (160, 160, 760, 480)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                              | NSResizableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_environmentWindow setTitle: @"Development Environment"];
      [_environmentWindow setReleasedWhenClosed: NO];
      NSScrollView *scroll = [[[NSScrollView alloc]
          initWithFrame: [[_environmentWindow contentView] bounds]]
          autorelease];
      [scroll setHasVerticalScroller: YES];
      [scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      NSTextView *text =
          [[[NSTextView alloc] initWithFrame: [scroll bounds]] autorelease];
      [text setEditable: NO];
      [text setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [text setAutoresizingMask: NSViewWidthSizable];
      [scroll setDocumentView: text];
      [_environmentWindow setContentView: scroll];
    }
  [(NSTextView *)[(NSScrollView *)[_environmentWindow contentView]
      documentView] setString: [[self class] developmentEnvironmentSummary]];
  [_environmentWindow makeKeyAndOrderFront: nil];
}

- (IBAction) showHelp: (id)sender
{
  if (_helpWindow == nil)
    {
      NSString *path = [[NSBundle mainBundle] pathForResource: @"YcodeHelp"
                                                       ofType: @"txt"];
      NSString *text
          = path ? [NSString stringWithContentsOfFile: path
                                             encoding: NSUTF8StringEncoding
                                                error: NULL]
                 : nil;
      if (text == nil)
        {
          NSRunAlertPanel (
              @"Ycode Help",
              @"The bundled user guide could not be loaded. Rebuild or reinstall Ycode to restore its help resources.",
              @"OK", nil, nil);
          return;
        }
      _helpWindow = [[NSWindow alloc]
          initWithContentRect: NSMakeRect (0, 0, 720, 600)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                              | NSMiniaturizableWindowMask
                              | NSResizableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_helpWindow setReleasedWhenClosed: NO];
      [_helpWindow setTitle: @"Ycode Help"];
      [_helpWindow setMinSize: NSMakeSize (400, 300)];
      NSScrollView *scroll = [[NSScrollView alloc]
          initWithFrame: [[_helpWindow contentView] bounds]];
      [scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [scroll setHasVerticalScroller: YES];
      NSTextView *view = [[NSTextView alloc]
          initWithFrame: NSMakeRect (0, 0, [scroll contentSize].width,
                                    [scroll contentSize].height)];
      [view setVerticallyResizable: YES];
      [view setHorizontallyResizable: NO];
      [view setAutoresizingMask: NSViewWidthSizable];
      [view setMaxSize: NSMakeSize (FLT_MAX, FLT_MAX)];
      [[view textContainer] setWidthTracksTextView: YES];
      [[view textContainer]
          setContainerSize: NSMakeSize ([scroll contentSize].width, FLT_MAX)];
      [view setTextContainerInset: NSMakeSize (18, 18)];
      [view setFont: [NSFont systemFontOfSize: 14]];
      [view setString: text];
      [view setEditable: NO];
      [view setSelectable: YES];
      [scroll setDocumentView: view];
      [[_helpWindow contentView] addSubview: scroll];
      [_helpWindow setInitialFirstResponder: view];
      RELEASE (view);
      RELEASE (scroll);
      [_helpWindow center];
    }
  [_helpWindow makeKeyAndOrderFront: sender];
}

- (IBAction) newWorkspace: (id)sender
{
  NSOpenPanel *choose = [NSOpenPanel openPanel];
  [choose setCanChooseFiles: YES];
  [choose setCanChooseDirectories: YES];
  [choose setTreatsFilePackagesAsDirectories: NO];
  [choose setAllowsMultipleSelection: YES];
  [choose setAllowedFileTypes: nil];
  [choose
      setMessage:
          @"Select the .pcproj, .xcodeproj, PC.project or makefiles to build together."];
  if ([choose runModal] != NSModalResponseOK)
    return;
  NSArray *paths = [[choose URLs] valueForKey: @"path"];
  NSSavePanel *save = [NSSavePanel savePanel];
  [save setAllowedFileTypes: [NSArray arrayWithObject: @"xcworkspace"]];
  [save setNameFieldStringValue: @"Workspace.xcworkspace"];
  [save setTitle: @"New Workspace"];
  if ([save runModal] != NSModalResponseOK)
    return;
  NSError *error = nil;
  if ([YCodeProject createWorkspace: [[save URL] path]
                           projects: paths
                              error: &error])
    {
      YCodeProject *workspace =
          [[NSDocumentController sharedDocumentController]
              openDocumentWithContentsOfURL: [save URL]
                                    display: YES
                                      error: &error];
      if (workspace)
        {
          [workspace showDependencies];
          return;
        }
    }
  NSRunAlertPanel (
      @"Cannot create workspace", @"%@", @"OK", nil, nil,
      [error localizedDescription]
          ?: @"Select project packages or makefiles and choose a new workspace name.");
}

- (IBAction) openProject: (id)sender
{
  NSOpenPanel *openPanel = [NSOpenPanel openPanel];
  NSError *error = nil;
  [openPanel setCanChooseFiles: YES];
  [openPanel setCanChooseDirectories: YES];
  [openPanel setAllowsMultipleSelection: NO];
  [openPanel setTreatsFilePackagesAsDirectories: NO];
  [openPanel setAllowedFileTypes: nil];
  [openPanel
      setMessage:
          @"Choose a project, GNUmakefile, makefile, Makefile, or project folder"];

  if ([openPanel runModal] == NSModalResponseOK)
    {
      NSString *projectPath = [[openPanel URL] path];
      NSURL *projectURL = YCodeFileURLFromPath (projectPath);

      if (projectURL == nil)
        {
          NSBeep ();
          return;
        }

      [[NSDocumentController sharedDocumentController]
          openDocumentWithContentsOfURL: projectURL
                                display: YES
                                  error: &error];

      if (error != nil)
        {
          NSAlert *alert = [[NSAlert alloc] init];
          [alert setMessageText: @"Unable to open project"];
          [alert setInformativeText: [error localizedDescription]];
          [alert addButtonWithTitle: @"OK"];
          [alert runModal];
          RELEASE (alert);
        }
    }
}

@end
