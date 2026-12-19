/* 
   Project: Ycode

   Author: Gregory John Casamento,,,

   Created: 2017-08-15 03:31:31 -0400 by heron
   
   Application Controller
*/

#ifndef _PCAPPPROJ_APPCONTROLLER_H
#define _PCAPPPROJ_APPCONTROLLER_H

#import <AppKit/AppKit.h>

@class YCodeWindowController;
@class YCodeProject;
@class YCodeCompilerSettings;

/**
 * Application delegate coordinating project creation, application menus,
 * preferences, and help windows.
 */
@interface AppController : NSObject
{
  YCodeWindowController *windowController;
  NSPanel *_preferencesPanel;
  YCodeCompilerSettings *_compilerSettingsPanel;
  NSWindow *_helpWindow;
  NSWindow *_environmentWindow;
  NSMutableArray *_editorColorWells;
  NSPopUpButton *_preferencesGroup;
  NSView *_colorPreferencesView;
  NSView *_editorPreferencesView;
  NSButton *_showEditorRulers;
  NSButton *_columnGuideCheckbox;
  NSTextField *_columnGuideField;
  NSColorWell *_columnGuideColorWell;
  NSButton *_matchingDelimitersCheckbox;
  NSButton *_wordCompletionCheckbox;
  NSButton *_buildtoolSourceCheckbox;
  NSPopUpButton *_languageServerMode;
  NSTextField *_languageServerPath;
  NSTextField *_languageServerStatus;
  NSButton *_fileWatchingCheckbox;
  NSView *_fontPreferencesView;
  NSView *_tabPreferencesView;
  NSView *_terminalPreferencesView;
  NSView *_connectionPreferencesView;
  NSView *_issuePreferencesView;
  NSView *_runPreferencesView;
  NSButton *_systemBrowserCheckbox;
  NSMutableArray *_issueColorWells;
  NSColorWell *_connectionColorWell;
  NSPopUpButton *_connectionWidthChoice;
  NSButton *_terminalFontChoice;
  NSPopUpButton *_terminalCursorShapeChoice;
  NSColorWell *_terminalCursorWell;
  NSPopUpButton *_terminalScrollbackChoice;
  NSColorWell *_terminalForegroundWell;
  NSColorWell *_terminalBackgroundWell;
  NSButton *_terminalBellCheckbox;
  NSButton *_terminalBlinkCheckbox;
  NSPopUpButton *_tabWidthChoice;
  NSPopUpButton *_controlIndentChoice;
  NSButton *_spacesForTabs;
  NSButton *_projectIndentation;
  NSMutableArray *_fontChoices;
}

/**
 * Initializes the class.
 */
+ (void) initialize;

/**
 * Returns a diagnostic summary of the executable, toolchain, and GNUstep
 * environment.
 */
+ (NSString *) developmentEnvironmentSummary;

/**
 * Shows the development environment diagnostic window.
 */
- (void) showDevelopmentEnvironment: (id)sender;

/**
 * Initializes the controller.
 */
- (id) init;

/**
 * Deallocates the controller.
 */
- (void) dealloc;

/**
 * Called when the controller awakes from nib.
 */
- (void) awakeFromNib;

/**
 * Builds the application main menu without loading gorm resources.
 */
- (void) buildMainMenu;

/**
 * Called when the application finishes launching.
 */
- (void) applicationDidFinishLaunching: (NSNotification *)aNotif;

/**
 * Returns NO so application startup does not create an empty project.
 */
- (BOOL) applicationShouldOpenUntitledFile: (NSApplication *)application;

/**
 * Creates a new project.
 */
- (IBAction) newProject: (id)sender;

/**
 * Creates a new project in the specified directory, using its name.
 */
- (void) createNewProjectAtURL: (NSURL *)projectURL;

/**
 * Creates a project at <var>projectURL</var> using the selected project
 * format, target type, and application framework.
 */
- (void) createNewProjectAtURL: (NSURL *)projectURL
                       format: (NSString *)format
                  productType: (NSString *)productType
         applicationFramework: (NSString *)applicationFramework;

/** Prints the active text editor, including unsaved changes. */
- (IBAction) printDocument: (id)sender;

/** Configures paper size, orientation, and margins for subsequent printing. */
- (IBAction) runPageLayout: (id)sender;

/**
 * Saves the active source file, or the project when no source file is open.
 */
- (IBAction) saveDocument: (id)sender;

/**
 * Shows the Save Project panel and saves the active project structure to the
 * selected path.
 */
- (IBAction) saveDocumentAs: (id)sender;

/**
 * Uses the Save Project panel to save the active project structure to a
 * selected path, following the same workflow as -saveDocumentAs:.
 */
- (IBAction) saveDocumentTo: (id)sender;

/**
 * Saves the active project structure through the project-save workflow. This
 * entry point does not iterate over source-editor documents.
 */
- (IBAction) saveAllDocuments: (id)sender;

/** Saves project structure while keeping source-file Save independent. */
- (IBAction) saveProject: (id)sender;

/**
 * Creates a settings file for the active directory project.
 */
- (IBAction) createProjectSettings: (id)sender;

/** Opens the active Xcode project build-settings editor. */
- (IBAction) showUMLDiagram: (id)sender;
- (IBAction) showProjectBuildSettings: (id)sender;

/**
 * Creates and opens a buildtool configuration for the active project.
 */
- (IBAction) createBuildtoolConfiguration: (id)sender;

/**
 * Prompts for a destination and exports the active project in ProjectCenter
 * format.
 */
- (IBAction) exportProjectCenter: (id)sender;

/**
 * Determines whether the application should terminate.
 */
- (NSApplicationTerminateReply) applicationShouldTerminate:
    (NSApplication *)sender;

/**
 * Called when the application will terminate.
 */
- (void) applicationWillTerminate: (NSNotification *)aNotif;

/**
 * Called when the application should open a file.
 */
- (BOOL) application: (NSApplication *)application openFile: (NSString *)fileName;

/**
 * Shows the preferences panel.
 */
- (void) showPrefPanel: (id)sender;

/** Shows the bundled Ycode user guide without requiring an open project. */
- (IBAction) showHelp: (id)sender;

/**
 * Opens a project.
 */
- (IBAction) openProject: (id)sender;

/**
 * Standard document menu entry points.
 */
- (IBAction) newDocument: (id)sender;

/**
 * Shows the project-opening panel.
 */
- (IBAction) openDocument: (id)sender;

/**
 * Project and view menu entry points.
 */
- (IBAction) buildProject: (id)sender;

/**
 * Shows the project-wide replacement preview panel.
 */
- (IBAction) replaceInProject: (id)sender;

/**
 * Opens the Git panel for the active project.
 */
- (IBAction) showSourceControl: (id)sender;

/**
 * Toggles the active project's terminal pane while preserving its session.
 */
- (IBAction) openTerminal: (id)sender;

/**
 * Starts cleaning the active project's build products.
 */
- (IBAction) cleanProject: (id)sender;

/**
 * Builds and runs the active project's selected target.
 */
- (IBAction) runProject: (id)sender;

/**
 * Builds the selected target and starts a debugger session.
 */
- (IBAction) debugProject: (id)sender;

/**
 * Dispatches the debugger action identified by the sender's tag.
 */
- (IBAction) debugAction: (id)sender;

/**
 * Toggles a breakpoint at the current source location.
 */
- (IBAction) toggleBreakpoint: (id)sender;

/**
 * Stops the active build, test, run, or debugger operation.
 */
- (IBAction) stopProject: (id)sender;

/**
 * Toggles visibility of the project navigator.
 */
- (IBAction) toggleNavigator: (id)sender;

/**
 * Toggles visibility of the inspector pane.
 */
- (IBAction) toggleInspector: (id)sender;

/**
 * Toggles visibility of the output pane.
 */
- (IBAction) toggleBottomPanel: (id)sender;

@end

#endif
