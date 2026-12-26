/* 
   Project: Ycode

   Author: Gregory John Casamento,,,

   Created: 2017-08-15 03:31:31 -0400 by heron
   
   Application Controller
*/

#import <objc/runtime.h>
#import "YCodePreferences.h"
#import "YCodeLanguageServer.h"
#import "YCodeLanguage.h"
#import "YCodeControlIcons.h"
#import "YCodeSyntaxHighlighter.h"
#import "AppController.h"
#import "YCodeMenuController.h"
#import "YCodeCompilerSettings.h"
#import "YCodeWindowController.h"
#import "YCodeDocumentController.h"
#import "YCodeProject.h"
#import "YCodeWorkspace.h"
#import "YCodeBuildSystem.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeTextView.h"
#import "YCodePreferencesController.h"
#import "YCodeNewProjectController.h"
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
      _newProjectController = [YCodeNewProjectController new];
      _preferencesController =
          [[YCodePreferencesController alloc] initWithOwner: self];
    }
  return self;
}

- (void) dealloc
{
  [_environmentWindow close];
  [_environmentWindow release];
  [_helpWindow close];
  RELEASE (_helpWindow);
  RELEASE (_preferencesController);
  RELEASE (_newProjectController);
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
  [YCodeMenuController buildMainMenuForTarget: self];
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
  return [_newProjectController newProjectAccessoryView];
}

- (void) newProjectTypeChanged: (NSPopUpButton *)sender
{
  [_newProjectController newProjectTypeChanged: sender];
}

- (IBAction) newProject: (id)sender
{
  [_newProjectController newProject: sender];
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
  [_newProjectController createNewProjectAtURL: projectURL];
}

- (void) createNewProjectAtURL: (NSURL *)projectURL
                       format: (NSString *)format
                  productType: (NSString *)productType
{
  [_newProjectController createNewProjectAtURL: projectURL
                                        format: format
                                   productType: productType];
}

- (void) createNewProjectAtURL: (NSURL *)projectURL
                       format: (NSString *)format
                  productType: (NSString *)productType
         applicationFramework: (NSString *)applicationFramework
{
  [_newProjectController createNewProjectAtURL: projectURL
                                        format: format
                                   productType: productType
                          applicationFramework: applicationFramework];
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

      if (sel_isEqual (action, @selector (newDocument:)))
        {
          [item setTarget: self];
          [item setAction: @selector (newProject:)];
        }
      else if (sel_isEqual (action, @selector (openDocument:)))
        {
          [item setTarget: self];
          [item setAction: @selector (openProject:)];
        }
      else if (sel_isEqual (action, @selector (showHelp:)))
        {
          [item setTarget: self];
        }
      else if (sel_isEqual (action, @selector (saveDocument:))
               || sel_isEqual (action, @selector (saveDocumentAs:))
               || sel_isEqual (action, @selector (saveDocumentTo:))
               || sel_isEqual (action, @selector (saveAllDocuments:)))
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
  if (sel_isEqual (action, @selector (printDocument:)))
    return [[[self currentEditorController] currentDocument] textView] != nil;
  if (sel_isEqual (action, @selector (replaceInProject:))
      || sel_isEqual (action, @selector (showSourceControl:)))
    return [self currentProject] != nil;
  if (sel_isEqual (action, @selector (openTerminal:)))
    {
      YCodeWindowController *controller =
          [self currentProjectWindowController];
      [item setTitle: [controller isTerminalVisible] ? @"Close Terminal"
                                                    : @"Open Terminal"];
      return controller != nil;
    }
  if (sel_isEqual (action, @selector (createBuildtoolConfiguration:)))
    return [[[self currentProject] projectPath] length] > 0;
  if (sel_isEqual (action, @selector (createProjectSettings:)))
    return [[self currentProject] canCreateSettingsFile];
  if (sel_isEqual (action, @selector (showUMLDiagram:)))
    return [self currentProject] != nil;
  if (sel_isEqual (action, @selector (showDependencies:)))
    return [[self currentProject] isWorkspace] ||
           [[self currentProject] isProjectCenterProject] ||
           [[[[self currentProject] projectPath] pathExtension]
               isEqual: @"xcodeproj"];
  if (sel_isEqual (action, @selector (showProjectBuildSettings:)))
    return [[self currentProject] isProjectCenterProject] ||
           [[[[self currentProject] projectPath] pathExtension]
               isEqual: @"xcodeproj"];
  if (sel_isEqual (action, @selector (showProjectCompilerSettings:)))
    return [[self currentProject] projectPath] != nil;
  if (sel_isEqual (action, @selector (showCodeIntelligenceStatus:)))
    return [self currentEditorController] != nil;
  if (sel_isEqual (action, @selector (quickOpenFile:)))
    return [self currentProject] != nil;
  if (sel_isEqual (action, @selector (completeCode:)))
    return [[[self currentEditorController] currentDocument] textView] != nil;
  if (sel_isEqual (action, @selector (goToDefinition:))
      || sel_isEqual (action, @selector (showCodeInformation:))
      || sel_isEqual (action, @selector (showDocumentSymbols:))
      || sel_isEqual (action, @selector (findReferences:))
      || sel_isEqual (action, @selector (renameSymbol:))
      || sel_isEqual (action, @selector (showCodeDiagnostics:)))
    return [[self currentEditorController] canGoToDefinition];
  if (sel_isEqual (action, @selector (goBack:)))
    return [[self currentEditorController] canGoBack];
  if (sel_isEqual (action, @selector (restartCodeIntelligence:)))
    return [self currentEditorController] != nil &&
           [YCodeLanguageServer executablePath] != nil;
  if (sel_isEqual (action, @selector (completeWord:)))
    return [YCodePreferences wordCompletionEnabled] &&
           [[[[self currentEditorController] currentDocument] textView]
               isEditable];
  if (sel_isEqual (action, @selector (convertTabsToSpaces:)))
    return [[[[self currentEditorController] currentDocument] textView]
        isEditable];
  if (sel_isEqual (action, @selector (findInFile:))
      || sel_isEqual (action, @selector (replaceInFile:)))
    return [[[self currentEditorController] currentDocument] textView] != nil;
  if (sel_isEqual (action, @selector (exportProjectCenter:)))
    return [self currentProject] != nil;
  if (sel_isEqual (action, @selector (debugProject:))
      || sel_isEqual (action, @selector (debugAction:))
      || sel_isEqual (action, @selector (toggleBreakpoint:)))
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

- (void) showProjectCompilerSettings: (id)sender
{
  [_preferencesController showProjectCompilerSettings: sender];
}

- (void) showCompilerDefaults: (id)sender
{
  [_preferencesController showCompilerDefaults: sender];
}

- (void) showPrefPanel: (id)sender
{
  [_preferencesController showPrefPanel: sender];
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
          @"Choose a source file, project, makefile, or project folder"];

  if ([openPanel runModal] == NSModalResponseOK)
    {
      NSString *path = [[openPanel URL] path];
      YCodeDocumentController *controller = (YCodeDocumentController *)
          [NSDocumentController sharedDocumentController];
      BOOL opened;

      // Selecting a makefile explicitly opens its directory as a project.
      if ([[NSArray
              arrayWithObjects: @"GNUmakefile", @"makefile", @"Makefile", nil]
              containsObject: [path lastPathComponent]])
        opened = [controller openDocumentWithContentsOfURL: [openPanel URL]
                                                   display: YES
                                                     error: &error]
                 != nil;
      else
        opened = [controller openWorkspaceFile: path error: &error];

      if (!opened)
        {
          NSAlert *alert = [[NSAlert alloc] init];
          [alert setMessageText: @"Unable to open file or project"];
          [alert
              setInformativeText: error ? [error localizedDescription] : path];
          [alert addButtonWithTitle: @"OK"];
          [alert runModal];
          RELEASE (alert);
        }
    }
}

@end
