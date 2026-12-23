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

#ifndef _YCodeTestSupport_h_
#define _YCodeTestSupport_h_

#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#ifdef GNUSTEP
#import <GNUstepGUI/GSGormLoading.h>
#import <GNUstepGUI/GSNibLoading.h>
#endif
#import <XCode/PBXContainer.h>
#import <XCode/PBXProject.h>
#import <XCode/PBXGroup.h>
#import <XCode/PBXNativeTarget.h>
#import <XCode/PBXTargetDependency.h>
#import <XCode/PBXFileReference.h>
#import <XCode/PBXBuildFile.h>
#import <XCode/PBXBuildPhase.h>
#import <XCode/PBXSourcesBuildPhase.h>
#import <XCode/PBXResourcesBuildPhase.h>
#import <XCode/PBXHeadersBuildPhase.h>
#import <XCode/PBXFrameworksBuildPhase.h>
#import <XCode/XCBuildConfiguration.h>
#import <XCode/XCConfigurationList.h>
#import "YCodeBuildSystem.h"
#import "YCodeWindowController.h"
#import "YCodeGitController.h"
#import "YCodeProjectReplace.h"
#import "YCodeProject.h"
#import "YCodeDocumentController.h"
#import "YCodeProjectNavigatorController.h"
#import "YCodeProjectNavigatorItem.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeEditorRegistry.h"
#import "YCodeCompilerSettings.h"
#import "YCodeProjectSettings.h"
#import "YCodeDependencyEditor.h"
#import "YCodeGNUstep.h"
#import "YCodeWorkspace.h"
#import "YCodeSyntaxHighlighter.h"
#import "YCEditorView.h"
#import "YCInspectorView.h"
#import "YCodeTextView.h"
#import "YCodeLanguage.h"
#import "YCodeDebuggerVariables.h"
#import "YCodeDebuggerRegistry.h"
#import "../DebuggerBundles/GDB/YCodeGDBDebugger.h"
#import "YCodeVariablesView.h"
#import "AppController.h"
#import "YCodePreferences.h"
#import "YCSoundInspectorView.h"
#import "YCodeTerminalView.h"
#include <math.h>
#ifndef _WIN32
#include <signal.h>
#include <errno.h>
#endif

@interface YCodeLanguageServerProbe : NSObject <YCodeLanguageServerDelegate>
{
@public
  id result;
  NSString *error;
  BOOL completed;
  NSUInteger diagnosticUpdates;
}

@end
@interface YCodeProjectNavigatorItem (SoundIconTesting)
- (NSImage *) iconForFileExtension: (NSString *)extension;
@end

@interface NSTabViewItem (CloseButtonTesting)
- (NSButton *) closeButton;
@end

@interface YCodeGitController (GitHubTesting)
- (void) runArguments: (NSArray *)arguments operation: (NSString *)operation;
- (BOOL) beginGitHubPublishWithName: (NSString *)name
                            remote: (NSString *)remote
                           private: (BOOL)isPrivate;
@end

@interface YCodeBuildSystem (QuitTesting)
- (BOOL) runCommand: (NSString *)command withArguments: (NSArray *)arguments;
@end

void answerCloseAlert (NSInteger response);
void testAssert (BOOL condition, NSString *message);
BOOL colorMatches (NSColor *color, CGFloat red, CGFloat green, CGFloat blue);
void testApplicationStartup (void);
void testTerminal (NSString *temporaryDirectory);
void testTerminalPreferences (NSString *temporaryDirectory);
void testHelp (void);
void testRecentDocuments (YCodeProject *project, NSString *directory);
void testSaveActiveFile (YCodeProject *project, NSString *directory);
void testDesktopTrash (NSString *directory);
void testGroupRemoval (NSString *directory);
void testProjectFileMembership (YCodeProject *project, NSString *directory);
void testEditorColorPreferences (void);
void testSoundInspector (NSString *directory);
void testTabPreferences (NSString *directory);
void testFontAndSidebarPreferences (void);
void testProjectBuildSettings (NSString *directory);
void testCloseModifiedFiles (NSString *directory);
void testQuitRunningProjects (NSString *directory);
void testFindReplace (NSString *directory);
void testFileModificationTracking (NSString *directory);
void testTranscriptCopy (void);
void testBreakpointFileTypes (void);
void testDebugSessionGutter (NSString *directory);
void testHiddenRulersDebugGutter (void);
void testEditorColors (void);
void testSyntaxHighlighting (void);
void testAutomaticCompletion (void);
void testWordCompletion (void);
void waitForLanguageServer (YCodeLanguageServerProbe *probe);
void testLanguageServer (NSString *directory);
void testInitialCursorPosition (NSString *directory);
void testColumnGuide (void);
void testEditorEditing (NSString *directory);
NSEvent *modelMouseEvent (NSView *canvas, NSEventType type, NSPoint point);
void testModelViewer (NSString *directory);
void testEditorBundles (void);
void testBuildtoolEditor (NSString *directory);
void testEditorBundleFiles (NSString *directory);
void testEditorTabOverflow (void);
void testEditorFiles (NSString *directory);
void waitForBuild (YCodeBuildSystem *build, BOOL running);
void writeExecutable (NSString *path, NSString *contents);
void testDebuggerBundles (NSString *directory);
void testDebuggerInspection (void);
void testDebuggerVariables (void);
void testDebuggerRecords (void);
void waitForDebugger (YCodeBuildSystem *build);
void testResultNavigation (NSString *temporaryDirectory);
void testSearchAndTestNavigator (NSString *temporaryDirectory);
void testArchitectureSelection (NSString *temporaryDirectory);
void testNavigatorFolderOrder (void);
void testNavigatorContextMenu (YCodeProject *project);
void testMakefileOpening (NSString *temporaryDirectory);
void testSynchronizedNavigator (NSString *temporaryDirectory);
void testFileWatchingPreference (NSString *temporaryDirectory);
void testDirectoryWatching (NSString *temporaryDirectory);
void testLargeDirectoryWatching (NSString *temporaryDirectory);
void testMakeDirectory (NSString *temporaryDirectory);
void testBuildAndRun (NSString *temporaryDirectory);
void testBuildIssuesPane (NSString *temporaryDirectory);
void testGNUstepSettings (NSString *directory);
void testWorkspaceGraph (NSString *directory);
void testUMLDiagram (NSString *directory);
void testDependencyEditor (NSString *directory);
void testProjectCenterManagement (NSString *directory);
void testProjectCenterImport (NSString *directory);
void testProjectCenterExport (NSString *directory);
void testFrameworkDiscovery (NSString *directory);
void testGSWebProjectTemplates (NSString *directory);
void testUIKitProjectTemplates (NSString *directory);
void testAppKitResourceTypes (NSString *directory);
void testNewProjectTemplates (NSString *temporaryDirectory);
void testProjectCreationInSelectedDirectory (NSString *temporaryDirectory);
void testPanelVisibilityPersistence (void);
void testWindowFramePersistence (void);
void testApplicationIcons (NSString *temporaryDirectory);
void testWorkspaceFileOpening (NSString *temporaryDirectory);
void testExternalFileChanges (NSString *temporaryDirectory);
void testMatchingDelimiters (void);
void testLanguageEditingHooks (NSString *directory);
void testInstalledPluginSDK (NSString *workspace);
void testLanguageBundles (NSString *directory);
void testProjectDocumentOpening (NSString *directory);
void testWindowResizing (NSString *directory);
void testCodeUnderstanding (NSString *directory);
void testSemanticEdits (NSString *directory);
void testCompilationCapture (NSString *temporaryDirectory);
void testCompilerSettings (NSString *temporaryDirectory);
void testGitHistoryGraph (NSString *directory);
void testGitCollaboration (NSString *temporaryDirectory);
void testGitHubSharing (NSString *temporaryDirectory);
void testGitCommitAndPush (NSString *temporaryDirectory);
void testProjectWorkflows (NSString *temporaryDirectory);
void testPrinting (void);
void testGitOutputEscapes (void);
@interface YCodeProjectNavigatorController (Testing)
- (NSString *) resolvedPathForNavigatorItem: (YCodeProjectNavigatorItem *)item;
- (NSString *) resolvedFilePathForNavigatorItem:
    (YCodeProjectNavigatorItem *)item;
- (void) updateThumbnailForItem: (YCodeProjectNavigatorItem *)item;
@end
@interface YCodeProject (FrameworkDiscoveryTesting)
+ (BOOL) framework: (NSString *)name
    availableInDirectories: (NSArray *)directories;
+ (BOOL) uiKitAvailableWithHeaders: (NSArray *)headers
                        libraries: (NSArray *)libraries;
+ (NSString *) uiKitSimulatorSDKPath;
@end
extern NSUInteger failures;
#endif
