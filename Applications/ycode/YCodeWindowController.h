/*
   Project: Ycode

   Copyright (C) 2023 Free Software Foundation

   Author: Gregory John Casamento,,,

   Created: 2023-11-01 11:42:13 -0400 by heron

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

#ifndef _YCODEWINDOWCONTROLLER_H_
#define _YCODEWINDOWCONTROLLER_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "YCodeBuildSystem.h"

@class YCodeProject;
@class YCodeProjectNavigatorController;
@class YCodeEditorController;
@class YCTreeView;
@class YCEditorView;
@class YCInspectorView;
@class YCodeVariablesView;
@class YCodeTerminalView;
@class YCodeGitController;
@class YCodeProjectReplace;

/**
 * Coordinates one project window, its editor and navigator, build output,
 * debugger, terminal, and source-control panels.
 */
@interface YCodeWindowController
    : NSWindowController <YCodeBuildSystemDelegate>
{
  YCodeProject *_project;
  YCodeGitController *_gitController;
  YCodeProjectReplace *_projectReplace;
  NSTimer *_buildStatusTimer;
  NSTimeInterval _buildStartedAt;
  NSTimeInterval _buildDuration;
  BOOL _hasBuildDuration;

  // Main interface elements
  IBOutlet NSToolbar *_toolbar;
  IBOutlet NSSplitView *_mainSplitView;
  IBOutlet NSSplitView *_contentSplitView;

  // Navigator area
  NSSearchField *_projectSearchField;
  NSTableView *_searchResultsTable;
  NSTableView *_testResultsTable;
  NSTextField *_searchStatus;
  NSTextField *_testStatus;
  NSMutableArray *_searchResults;
  NSMutableArray *_testResults;
  NSMutableString *_testOutput;
  NSMutableString *_testErrors;
  BOOL _collectingTests;
  IBOutlet NSView *_navigatorView;
  IBOutlet NSTabView *_navigatorTabView;
  IBOutlet YCTreeView *_treeView;
  IBOutlet NSOutlineView *_navigatorOutlineView;

  // Editor area
  IBOutlet NSView *_editorView;
  NSSplitView *_editorSplitView;
  CGFloat _buildPanelHeight;
  BOOL _restoringBottomPanel;
  IBOutlet NSTabView *_editorTabView;
  IBOutlet YCEditorView *_editorTextView;

  // Inspector area
  IBOutlet NSView *_inspectorView;
  IBOutlet NSTabView *_inspectorTabView;
  IBOutlet YCInspectorView *_inspectorContentView;

  // Build results pane (console and navigable diagnostics)
  IBOutlet NSView *_bottomView;
  IBOutlet NSTabView *_bottomTabView;
  IBOutlet NSTextView *_consoleTextView;
  YCodeTerminalView *_terminalView;
  NSTextView *_debuggerTextView;
  NSTextField *_debuggerCommandField;
  NSString *_lastDebuggerActivity;
  NSView *_debuggerControls;
  YCodeVariablesView *_debuggerVariablesView;
  NSOutlineView *_issuesOutlineView;
  NSMutableArray *_issueGroups;
  NSMutableDictionary *_issueGroupsByPath;
  BOOL _updatingIssueOutline;
  NSMutableArray *_buildIssues;
  NSMutableString *_diagnosticOutput;
  NSMutableString *_diagnosticErrors;
  NSMutableArray *_buildDirectories;
  NSRegularExpression *_diagnosticPattern;
  NSMutableDictionary *_ansiDecoders;
  NSRegularExpression *_toolDiagnosticPattern;
  NSRegularExpression *_directoryPattern;
  BOOL _collectingBuildIssues;

  // Controllers
  YCodeProjectNavigatorController *_navigatorController;
  YCodeEditorController *_editorController;

  // State
  CGFloat _navigatorWidth;
  CGFloat _inspectorWidth;
  BOOL _restoringSidebars;
  BOOL _navigatorVisible;
  BOOL _inspectorVisible;
  BOOL _bottomPanelVisible;
}

/* Project management */
/**
 * Returns the project associated with this controller.
 */
- (YCodeProject *) project;

/**
 * Sets the project associated with this controller.
 */
- (void) setProject: (YCodeProject *)project;

/**
 * Loads a project from the supplied project path.
 */
- (void) openProject: (NSString *)projectPath;

/** Toggle terminal visibility while preserving the shell session. */
- (IBAction) openTerminal: (id)sender;

/**
 * Returns whether the terminal tab is currently visible.
 */
- (BOOL) isTerminalVisible;

/**
 * Closes the current project and its associated editor state.
 */
- (void) closeProject;

/* Interface layout */
/**
 * Constructs and connects the project window's main interface.
 */
- (void) setupInterface;

/**
 * Creates the project and debugger toolbar controls.
 */
- (void) setupToolbar;

/**
 * Creates the project navigator and its result tabs.
 */
- (void) setupNavigatorArea;

/**
 * Creates the editor area and its tab view.
 */
- (void) setupEditorArea;

/**
 * Creates the inspector tabs and registers built-in inspectors.
 */
- (void) setupInspectorArea;

/**
 * Creates the console, issues, debugger, and terminal panes.
 */
- (void) setupBottomPanel;

/* Panel visibility */
/**
 * Returns whether the navigator pane is visible.
 */
- (BOOL) isNavigatorVisible;

/**
 * Sets whether the navigator pane is visible.
 */
- (void) setNavigatorVisible: (BOOL)visible;

/**
 * Returns whether the inspector pane is visible.
 */
- (BOOL) isInspectorVisible;

/**
 * Sets whether the inspector pane is visible.
 */
- (void) setInspectorVisible: (BOOL)visible;

/**
 * Returns whether the output pane is visible.
 */
- (BOOL) isBottomPanelVisible;

/**
 * Sets whether the output pane is visible.
 */
- (void) setBottomPanelVisible: (BOOL)visible;

/* Actions */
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

/** Register an inspector once per identifier; subsequent calls are ignored. */
- (void) registerInspectorView: (YCInspectorView *)inspector;

/**
 * Builds and runs the active project's selected target.
 */
- (IBAction) runProject: (id)sender;

/**
 * Returns whether the debugger command identified by selector and tag is
 * currently available.
 */
- (BOOL) validateDebuggerAction: (SEL)action tag: (NSInteger)tag;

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
 * Sends the entered debugger command to the active debugger session.
 */
- (IBAction) debugConsoleCommand: (id)sender;

/**
 * Searches the project's files and displays navigable matches.
 */
- (IBAction) searchProject: (id)sender;

/** All searchable project files, including referenced external files. */
- (NSArray *) projectSearchPaths;

/**
 * Shows the project-wide replacement preview panel.
 */
- (IBAction) replaceInProject: (id)sender;

/**
 * Opens the Git panel for the active project.
 */
- (IBAction) showSourceControl: (id)sender;

/**
 * Builds and runs tests for the selected project target.
 */
- (IBAction) testProject: (id)sender;

/**
 * Starts a build for the active project.
 */
- (IBAction) buildProject: (id)sender;

/**
 * Starts cleaning the active project's build products.
 */
- (IBAction) cleanProject: (id)sender;

/**
 * Stops the active build, test, run, or debugger operation.
 */
- (IBAction) stopProject: (id)sender;

/* Controllers */
/**
 * Returns the controller managing the project navigator.
 */
- (YCodeProjectNavigatorController *) navigatorController;

/**
 * Returns the controller managing this document's editor tabs.
 */
- (YCodeEditorController *) editorController;

@end

#endif // _YCODEWINDOWCONTROLLER_H_
