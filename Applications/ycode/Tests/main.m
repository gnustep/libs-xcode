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

static NSData *
navigatorIconPixels (NSImage *icon)
{
  NSRect bounds = NSMakeRect (0, 0, 16, 16);
  NSImage *canvas = [[NSImage alloc] initWithSize: bounds.size];
  [canvas lockFocus];
  [icon drawInRect: bounds
          fromRect: NSZeroRect
         operation: NSCompositeCopy
          fraction: 1.0];
  NSBitmapImageRep *bitmap =
      [[NSBitmapImageRep alloc] initWithFocusedViewRect: bounds];
  [canvas unlockFocus];
  NSData *data = [bitmap TIFFRepresentation];
  [bitmap release];
  [canvas release];
  return data;
}

static void
checkNavigatorIcon (NSImage *icon, NSString *name)
{
  NSString *path =
      [[NSBundle mainBundle] pathForResource: name
                                      ofType: @"tiff"
                                 inDirectory: @"ProjectCenterIcons"];
  NSImage *expected = [[NSImage alloc] initWithContentsOfFile: path];
  /* GNUstep premultiplies alpha when drawing. Compare both images as
     displayed, since the navigator may already have drawn a cached icon. */
  testAssert (
      [expected isValid] && [icon isValid] &&
          [navigatorIconPixels (icon) isEqual: navigatorIconPixels (expected)],
      [NSString stringWithFormat: @"Uses bundled %@", name]);
  [expected release];
}

int
main (void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *temporaryDirectory = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[NSProcessInfo processInfo]
                                         globallyUniqueString]];
  NSString *package = [temporaryDirectory
      stringByAppendingPathComponent: @"Sample Project.xcodeproj"];
  NSError *error = nil;
  YCodeDocumentController *controller =
      [YCodeDocumentController sharedDocumentController];
  YCodeProject *document;
  NSURL *url;

  [NSApplication sharedApplication];
  NSArray *arguments = [[NSProcessInfo processInfo] arguments];
  if ([arguments containsObject: @"--check-startup"])
    {
      testApplicationStartup ();
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-uml"])
    {
      testUMLDiagram (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode UML checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-dependencies"])
    {
      testDependencyEditor (temporaryDirectory);
      testWorkspaceGraph (temporaryDirectory);
      testGNUstepSettings (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode dependency checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-projectcenter"])
    {
      [manager createDirectoryAtPath: temporaryDirectory
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
      AppController *app = AUTORELEASE ([AppController new]);
      [app buildMainMenu];
      testNewProjectTemplates (temporaryDirectory);
      testProjectCenterManagement (temporaryDirectory);
      testProjectCenterImport (temporaryDirectory);
      testProjectCenterExport (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode ProjectCenter checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-group-removal"])
    {
      testDesktopTrash (temporaryDirectory);
      testGroupRemoval (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode group removal checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-printing"])
    {
      testPrinting ();
      NSLog (@"Ycode printing checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-ide-workflows"])
    {
      testDebugSessionGutter (temporaryDirectory);
      testHiddenRulersDebugGutter ();
      testDebuggerInspection ();
      testSemanticEdits (temporaryDirectory);
      testModelViewer (temporaryDirectory);
      testAssert ([[AppController developmentEnvironmentSummary]
                      rangeOfString: @"Executable:"]
                          .location
                      != NSNotFound,
                  @"Environment diagnostics identify the running executable");
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode IDE workflow checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-git-output"])
    {
      testGitOutputEscapes ();
      NSLog (@"Ycode Git output checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-github-sharing"])
    {
      testGitHubSharing (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode GitHub sharing checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-git-graph"])
    {
      testGitHistoryGraph (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode Git graph checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-git-commit-push"])
    {
      testGitOutputEscapes ();
      testGitCommitAndPush (temporaryDirectory);
      testGitHubSharing (temporaryDirectory);
      testGitCollaboration (temporaryDirectory);
      testGitHistoryGraph (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode Git commit and push checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-project-workflows"])
    {
      [NSApp finishLaunching];
      testApplicationStartup ();
      testGitOutputEscapes ();
      testGitCommitAndPush (temporaryDirectory);
      testGitHubSharing (temporaryDirectory);
      testGitCollaboration (temporaryDirectory);
      testGitHistoryGraph (temporaryDirectory);
      testProjectWorkflows (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode project workflow checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-project-documents"])
    {
      testProjectDocumentOpening (temporaryDirectory);
      if ([arguments count] == 3)
        {
          NSError *error = nil;
          YCodeProject *opened =
              [[YCodeDocumentController sharedDocumentController]
                  openDocumentWithContentsOfURL:
                      [NSURL fileURLWithPath: [arguments objectAtIndex: 2]]
                                        display: NO
                                          error: &error];
          testAssert (
              opened != nil && [opened project] != nil && error == nil,
              @"Open the supplied Xcode project through the document controller");
          [opened close];
        }
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode project document checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-window-resize"])
    {
      testWindowResizing (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode resize checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-buildtool-editor"])
    {
      testBuildtoolEditor (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode buildtool editor checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-editor-bundles"])
    {
      testEditorBundles ();
      testEditorBundleFiles (temporaryDirectory);
      testBuildtoolEditor (temporaryDirectory);
      testModelViewer (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode editor bundle checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-compiler-settings"])
    {
      testCompilerSettings (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode compiler settings checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-code-understanding"])
    {
      testLanguageServer (temporaryDirectory);
      testCodeUnderstanding (temporaryDirectory);
      testSemanticEdits (temporaryDirectory);
      testCompilationCapture (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode code understanding checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-language-server"])
    {
      testLanguageServer (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode language server checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-initial-cursor"])
    {
      testInitialCursorPosition (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode initial cursor checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-column-guide"])
    {
      testColumnGuide ();
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode column guide checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-terminal-preferences"])
    {
      testTerminalPreferences (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode terminal preference checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-terminal"])
    {
      testTerminal (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode terminal checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-help"])
    {
      testHelp ();
      NSLog (@"Ycode help checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-debugger-bundles"])
    {
      testDebuggerBundles (temporaryDirectory);
      testDebuggerRecords ();
      testDebuggerVariables ();
      testDebuggerInspection ();
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode debugger bundle checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-plugin-sdk"])
    {
      NSUInteger option = [arguments indexOfObject: @"--check-plugin-sdk"];
      if (option + 1 >= [arguments count])
        testAssert (
            NO, @"--check-plugin-sdk requires an external examples directory");
      else
        testInstalledPluginSDK ([arguments objectAtIndex: option + 1]);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode installed plugin SDK checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-languages"])
    {
      testLanguageBundles (temporaryDirectory);
      testLanguageEditingHooks (temporaryDirectory);
      testSyntaxHighlighting ();
      [[NSFileManager defaultManager] removeItemAtPath: temporaryDirectory
                                                 error: NULL];
      NSLog (@"Ycode language checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-colors"])
    {
      testEditorColorPreferences ();
      testEditorColors ();
      NSLog (@"Ycode editor color checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-delimiters"])
    {
      testMatchingDelimiters ();
      NSLog (@"Ycode delimiter checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-external-files"])
    {
      testExternalFileChanges (temporaryDirectory);
      testDirectoryWatching (temporaryDirectory);
      testLargeDirectoryWatching (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode external file checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-workspace-files"])
    {
      testWorkspaceFileOpening (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode workspace file checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-app-icons"])
    {
      testApplicationIcons (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode application icon checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-makefile-projects"])
    {
      testMakefileOpening (temporaryDirectory);
      testMakeDirectory (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode makefile project checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-find-replace"])
    {
      testFindReplace (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode find/replace checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }

  if ([arguments containsObject: @"--check-tab-overflow"])
    {
      testEditorTabOverflow ();
      testEditorFiles (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode tab overflow checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-project-settings"])
    {
      testProjectBuildSettings (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode project settings checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-close-files"])
    {
      testCloseModifiedFiles (temporaryDirectory);
      testQuitRunningProjects (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode close-file checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-variables"])
    {
      testDebuggerVariables ();
      testDebuggerInspection ();
      NSLog (@"Ycode debugger variable checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-completion"])
    {
      testWordCompletion ();
      testAutomaticCompletion ();
      NSLog (@"Ycode completion checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-trash"])
    {
      testDesktopTrash (temporaryDirectory);
      testGroupRemoval (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode trash checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-editing"])
    {
      testColumnGuide ();
      testEditorEditing (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode editing checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-file-modification"])
    {
      testFileWatchingPreference (temporaryDirectory);
      testFileModificationTracking (temporaryDirectory);
      testDirectoryWatching (temporaryDirectory);
      testLargeDirectoryWatching (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode file modification checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-output"])
    {
      testTranscriptCopy ();
      testDebuggerRecords ();
      NSLog (@"Ycode transcript and breakpoint checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-sound"])
    {
      testSoundInspector (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode sound inspector checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--read-tab-preferences"])
    {
      BOOL passed = [YCodePreferences tabWidth] == 4
                    && ![YCodePreferences useSpacesForTabs];
      [pool drain];
      return passed ? 0 : 1;
    }
  if ([arguments containsObject: @"--check-tabs"])
    {
      testTabPreferences (temporaryDirectory);
      testEditorColorPreferences ();
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode tab preference checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-test-navigation"])
    {
      testResultNavigation (temporaryDirectory);
      testSearchAndTestNavigator (temporaryDirectory);
      testGitOutputEscapes ();
      testGitCommitAndPush (temporaryDirectory);
      testGitHubSharing (temporaryDirectory);
      testGitCollaboration (temporaryDirectory);
      testGitHistoryGraph (temporaryDirectory);
      testProjectWorkflows (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode test navigation checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-architecture"])
    {
      testArchitectureSelection (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode architecture checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments count] == 3 &&
      [arguments containsObject: @"--check-uikit-sdk-path"])
    {
      NSString *sdk = [YCodeProject uiKitSimulatorSDKPath];
      NSString *expected = [arguments objectAtIndex: 2];
      BOOL passed = [expected length] ? [sdk isEqual: expected] : sdk == nil;
      [pool drain];
      return passed ? 0 : 1;
    }
  if ([arguments containsObject: @"--check-gsweb-projects"] ||
      [arguments containsObject: @"--check-gsweb-build"])
    {
      NSString *directory = [arguments count] == 3
                                ? [arguments objectAtIndex: 2]
                                : temporaryDirectory;
      testGSWebProjectTemplates (directory);
      if ([arguments count] != 3)
        [manager removeItemAtPath: directory error: NULL];
      NSLog (@"Ycode GSWeb template checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-uikit-projects"])
    {
      NSString *directory = [arguments count] == 3
                                ? [arguments objectAtIndex: 2]
                                : temporaryDirectory;
      testFrameworkDiscovery (directory);
      testUIKitProjectTemplates (directory);
      NSLog (@"Ycode UIKit template checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-appkit-resources"])
    {
      testAppKitResourceTypes (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode AppKit resource checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-new-project"])
    {
      testProjectCreationInSelectedDirectory (temporaryDirectory);
      testNewProjectTemplates (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode new-project checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-make-directory"])
    {
      testNavigatorFolderOrder ();
      testSynchronizedNavigator (temporaryDirectory);
      testMakeDirectory (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode Makefile directory checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--read-font-layout"])
    {
      NSUInteger i;
      BOOL passed = YES;
      for (i = 0; i < 4; i++)
        passed
            = passed &&
              [[YCodePreferences fontForPane: [[YCodePreferences fontPanes]
                                                 objectAtIndex: i]] pointSize]
                  == 18 + i;
      YCodeWindowController *window = [YCodeWindowController new];
      passed
          = passed
            && fabs (NSWidth ([[window valueForKey: @"_navigatorView"] frame])
                     - 280)
                   < 2
            && fabs (NSWidth ([[window valueForKey: @"_inspectorView"] frame])
                     - 210)
                   < 2;
      [window close];
      [window release];
      [pool drain];
      return passed ? 0 : 1;
    }
  if ([arguments containsObject: @"--check-font-layout"])
    {
      [NSApp finishLaunching];
      [NSApp activateIgnoringOtherApps: YES];
      testFontAndSidebarPreferences ();
      NSLog (@"Ycode font and sidebar checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments count] == 2 &&
      [[arguments objectAtIndex: 1] isEqual: @"--check-debug-gutter"])
    {
      testBreakpointFileTypes ();
      testHiddenRulersDebugGutter ();
      testDebugSessionGutter (temporaryDirectory);
      testDebuggerRecords ();
      NSLog (@"Ycode debugger gutter checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-architecture-status"])
    {
      testArchitectureSelection (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode architecture and status checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-issues"])
    {
      testBuildIssuesPane (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode issue checks: %lu failures", (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments containsObject: @"--check-build-run"])
    {
      testDebuggerRecords ();
      testBuildAndRun (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode build and run checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments count] == 2 &&
      [[arguments objectAtIndex: 1] isEqual: @"--check-target-toolbar"])
    {
      testBuildAndRun (temporaryDirectory);
      [manager removeItemAtPath: temporaryDirectory error: NULL];
      NSLog (@"Ycode target toolbar checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  if ([arguments count] == 4 &&
      [[arguments objectAtIndex: 1] isEqual: @"--check-panel-state"])
    {
      YCodeWindowController *window = [YCodeWindowController new];
      BOOL navigator = [[arguments objectAtIndex: 2] boolValue];
      BOOL inspector = [[arguments objectAtIndex: 3] boolValue];
      BOOL passed =
          [window isNavigatorVisible] == navigator &&
          [window isInspectorVisible] == inspector &&
          [[window valueForKey: @"_navigatorView"] isHidden] == !navigator &&
          [[window valueForKey: @"_inspectorView"] isHidden] == !inspector;
      [window close];
      [window release];
      [pool drain];
      return passed ? 0 : 1;
    }
  if ([arguments count] == 3 &&
      [[arguments objectAtIndex: 1] isEqual: @"--check-editor-preferences"])
    {
      YCodeEditorController *editor = [YCodeEditorController new];
      BOOL opened = [editor openFile: [arguments objectAtIndex: 2]];
      YCodeEditorDocument *source = [editor currentDocument];
      BOOL passed
          = opened
            && colorMatches ([[source textView] backgroundColor], 0.1, 0.2,
                             0.3)
            && colorMatches ([[source syntaxHighlighter] keywordColor], 0.18,
                             0.2, 0.3)
            && colorMatches ([[[source textView] textStorage]
                                      attribute: NSForegroundColorAttributeName
                                        atIndex: 4
                                 effectiveRange: NULL],
                             0.14, 0.2, 0.3)
            && ![[source scrollView] rulersVisible]
            && ![editor showLineNumbers];
      [editor closeFile: [arguments objectAtIndex: 2]];
      [editor release];
      [pool drain];
      return passed ? 0 : 1;
    }
  id savedWindowFrame = [[[NSUserDefaults standardUserDefaults]
      objectForKey: @"NSWindow Frame YCodeMainWindow"] retain];
  if ([arguments containsObject: @"--check-window-placement"])
    {
      testWindowFramePersistence ();
      if (savedWindowFrame)
        [[NSUserDefaults standardUserDefaults]
            setObject: savedWindowFrame
               forKey: @"NSWindow Frame YCodeMainWindow"];
      else
        [[NSUserDefaults standardUserDefaults]
            removeObjectForKey: @"NSWindow Frame YCodeMainWindow"];
      [savedWindowFrame release];
      NSLog (@"Ycode window placement checks: %lu failures",
             (unsigned long)failures);
      [pool drain];
      return failures ? 1 : 0;
    }
  [NSApp finishLaunching];
  [NSApp activateIgnoringOtherApps: YES];
  testWordCompletion ();
  testAutomaticCompletion ();
  testPanelVisibilityPersistence ();
  /* The outline layout and mouse tests need a visible navigator even
     when a previous session left it collapsed. */
  id savedNavigator = [[[NSUserDefaults standardUserDefaults]
      objectForKey: @"YCodeNavigatorHidden"] retain];
  [[NSUserDefaults standardUserDefaults] setBool: NO
                                          forKey: @"YCodeNavigatorHidden"];
  testNavigatorFolderOrder ();
  testWindowFramePersistence ();
  testProjectCreationInSelectedDirectory (temporaryDirectory);
  testNewProjectTemplates (temporaryDirectory);
  testAppKitResourceTypes (temporaryDirectory);
  testFrameworkDiscovery (temporaryDirectory);
  testUIKitProjectTemplates (temporaryDirectory);
  testGSWebProjectTemplates (temporaryDirectory);
  testApplicationStartup ();
  testHelp ();
  testTerminal (temporaryDirectory);
  testTerminalPreferences (temporaryDirectory);
  testMatchingDelimiters ();
  testExternalFileChanges (temporaryDirectory);
  testWorkspaceFileOpening (temporaryDirectory);
  testProjectDocumentOpening (temporaryDirectory);
  testFontAndSidebarPreferences ();
  testSoundInspector (
      [temporaryDirectory stringByAppendingPathComponent: @"Sound Inspector"]);
  testTabPreferences (
      [temporaryDirectory stringByAppendingPathComponent: @"Tab Preferences"]);
  testEditorColorPreferences ();
  testEditorColors ();
  testApplicationIcons (temporaryDirectory);
  testHiddenRulersDebugGutter ();
  testDebugSessionGutter (temporaryDirectory);
  testBreakpointFileTypes ();
  testLanguageBundles (temporaryDirectory);
  testLanguageEditingHooks (temporaryDirectory);
  testSyntaxHighlighting ();
  testDebuggerBundles (temporaryDirectory);
  testDebuggerVariables ();
  testDebuggerInspection ();
  testProjectBuildSettings (temporaryDirectory);
  testCloseModifiedFiles (temporaryDirectory);
  testQuitRunningProjects (temporaryDirectory);
  testFindReplace (temporaryDirectory);
  testFileWatchingPreference (temporaryDirectory);
  testFileModificationTracking (temporaryDirectory);
  testDirectoryWatching (temporaryDirectory);
  testLargeDirectoryWatching (temporaryDirectory);
  testTranscriptCopy ();
  testDebuggerRecords ();
  testAssert ([manager createDirectoryAtPath: temporaryDirectory
                  withIntermediateDirectories: YES
                                   attributes: nil
                                        error: &error],
              @"Create test directory");
  testAssert ([manager copyItemAtPath: @"../Ycode.xcodeproj"
                               toPath: package
                                error: &error],
              @"Copy project fixture to a path with spaces");
  url = [NSURL fileURLWithPath: package];
  document = [controller openDocumentWithContentsOfURL: url
                                               display: NO
                                                 error: &error];
  testAssert (document != nil && error == nil,
              @"Open xcodeproj through document controller");
  testAssert ([[document project] isKindOfClass: [PBXProject class]],
              @"Decode PBXProject root");
  testAssert ([[[document project] targets] count] > 0, @"Load targets");
  testAssert ([[[[document project] mainGroup] children] count] > 0,
              @"Load groups and files");
  testAssert ([[document project] container] == [document container],
              @"Associate project with container");
  testAssert ([[[document container] filename]
                  isEqualToString: [package stringByAppendingPathComponent:
                                               @"project.pbxproj"]],
              @"Use package contents path");
  testAssert (
      [[document projectDirectoryPath] isEqualToString: temporaryDirectory],
      @"Resolve project directory");
  testAssert ([controller openDocumentWithContentsOfURL: url
                                                display: NO
                                                  error: &error]
                  == document,
              @"Reuse already open project document");

  [document makeWindowControllers];
  [document showWindows];
  testRecentDocuments (document, temporaryDirectory);
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  testAssert ([[navigator rootItems] count] == 1,
              @"Populate project navigator");
  testNavigatorContextMenu (document);
  testAssert ([[navigator outlineView] numberOfRows] > 1,
              @"Display and expand project in window");
  testAssert ([[document windowControllers] count] == 1,
              @"Create project window");
  NSOutlineView *outline = [navigator outlineView];
  NSScrollView *navigatorScroll = [outline enclosingScrollView];
  testAssert ([outline gridStyleMask] == NSTableViewGridNone,
              @"Navigator has no grid lines");
  testAssert (NSContainsRect ([[navigatorScroll superview] bounds],
                              [navigatorScroll frame]),
              @"Navigator scroll view stays inside its section");
  testAssert (fabs (NSWidth ([navigatorScroll frame])
                    - NSWidth ([[navigatorScroll superview] bounds]))
                  < 1,
              @"Navigator scroll view fills the section width");
  testAssert (fabs ([[outline outlineTableColumn] width] -
                    [navigatorScroll contentSize].width)
                  < 3,
              @"Navigator column fits the available viewport");
  testAssert (NSMinX ([outline frame]) == 0
                  && NSMinX ([navigatorScroll documentVisibleRect]) == 0,
              @"Navigator rows start at the left of the viewport");
  NSWindow *projectWindow =
      [[[document windowControllers] objectAtIndex: 0] window];
  [projectWindow setContentSize: NSMakeSize (1100, 760)];
  testAssert (fabs ([[outline outlineTableColumn] width] -
                    [navigatorScroll contentSize].width)
                  < 3,
              @"Navigator column follows the viewport after resizing");
  testAssert (NSContainsRect ([[navigatorScroll superview] bounds],
                              [navigatorScroll frame]),
              @"Resized navigator stays inside its section");
  YCodeWindowController *windowController =
      [[document windowControllers] objectAtIndex: 0];
  NSSplitView *navigatorSplit =
      [windowController valueForKey: @"_mainSplitView"];
  [navigatorSplit setPosition: 300 ofDividerAtIndex: 0];
  testAssert (fabs ([[outline outlineTableColumn] width] -
                    [navigatorScroll contentSize].width)
                      < 3
                  && NSMinX ([outline frame]) == 0,
              @"Navigator remains fully visible after moving the divider");

  NSTabView *navigatorTabs =
      [windowController valueForKey: @"_navigatorTabView"];
  NSCell *navigatorCell = [[outline outlineTableColumn] dataCell];
  testAssert (
      [navigatorCell isKindOfClass: NSClassFromString (@"YCodeNavigatorCell")],
      @"Navigator cell draws an icon alongside the filename");
  {
    NSDictionary *fileIcons = [NSDictionary
        dictionaryWithObjectsAndKeys: @"FileLicense", @"COPYING.LIB",
                                     @"FileLicense", @"LICENSE",
                                     @"FileGNUmakefile", @"GNUmakefile",
                                     @"FileGNUmakefile",
                                     @"GNUmakefile.preamble",
                                     @"FileGNUmakefile",
                                     @"GNUmakefile.postamble", @"FileVersion",
                                     @"Version", @"FileChangeLog",
                                     @"ChangeLog", nil];
    NSEnumerator *names = [fileIcons keyEnumerator];
    NSString *name;
    while ((name = [names nextObject]) != nil)
      {
        PBXFileReference *file = [[PBXFileReference alloc]
            initWithPath: [@"Project" stringByAppendingPathComponent: name]];
        YCodeProjectNavigatorItem *item = [[YCodeProjectNavigatorItem alloc]
            initWithRepresentedObject: file
                                 type: YCodeNavigatorItemTypeFile];
        checkNavigatorIcon ([item icon], [fileIcons objectForKey: name]);
        [item release];
        [file release];
      }
  }
  NSDictionary *navigatorIcons = [NSDictionary
      dictionaryWithObjectsAndKeys: @"FilePlist", @"plist", @"FilePCH", @"pch",
                                   @"FileEntitlements", @"entitlements",
                                   @"FileAssetCatalog", @"xcasset",
                                   @"FileAssetCatalog", @"xcassets",
                                   @"FileGSDoc", @"gsdoc", @"FileStrings",
                                   @"strings", nil];
  NSArray *extensions = [NSArray
      arrayWithObjects: @"m", @"mm", @"c", @"C", @"cc", @"cp", @"cpp", @"cxx",
                       @"c++", @"h", @"hh", @"hpp", @"hxx", @"h++", @"swift",
                       @"plist", @"pch", @"gsdoc", @"entitlements", @"strings",
                       @"xcasset", @"xcassets", @"png", @"xib", @"gorm",
                       @"unknown", @"", nil];
  {
    NSEnumerator *extensionEnumerator = [extensions objectEnumerator];
    NSString *extension;
    while ((extension = [extensionEnumerator nextObject]) != nil)
      {
        PBXFileReference *file = [[PBXFileReference alloc]
            initWithPath: [@"Example"
                             stringByAppendingPathExtension: extension]];
        YCodeProjectNavigatorItem *item = [[YCodeProjectNavigatorItem alloc]
            initWithRepresentedObject: file
                                 type: YCodeNavigatorItemTypeFile];
        testAssert (
            [item icon] != nil
                && NSEqualSizes ([[item icon] size], NSMakeSize (16, 16)),
            [NSString stringWithFormat: @"Navigator has a small icon for '%@'",
                                       extension]);
        NSString *iconName = [navigatorIcons objectForKey: extension];
        if (iconName != nil)
          {
            checkNavigatorIcon (
                [item iconForFileExtension: [extension uppercaseString]],
                iconName);
          }
        [[outline delegate] outlineView: outline
                        willDisplayCell: navigatorCell
                         forTableColumn: [outline outlineTableColumn]
                                   item: item];
        testAssert ([navigatorCell image] == [item icon],
                    @"Reused row receives its file icon");
        [item release];
        [file release];
      }
  }
  {
    NSEnumerator *nameEnumerator = [[NSArray
        arrayWithObjects: @"FileM", @"FileMM", @"FileC", @"FileH", @"FileSwift",
                         @"FileProject", nil] objectEnumerator];
    NSString *name;
    while ((name = [nameEnumerator nextObject]) != nil)
      {
        NSString *path =
            [[NSBundle mainBundle] pathForResource: name
                                            ofType: @"tiff"
                                       inDirectory: @"ProjectCenterIcons"];
        NSImage *image
            = path ? [[NSImage alloc] initWithContentsOfFile: path] : nil;
        testAssert (image != nil,
                    @"ProjectCenter icon resources are bundled and readable");
        [image release];
      }
  }
  NSTabView *inspectorTabs =
      [windowController valueForKeyPath: @"_inspectors._inspectorTabView"];
  testAssert ([navigatorTabs isKindOfClass: [NSTabView class]] &&
                  [navigatorTabs numberOfTabViewItems] == 3,
              @"Navigator uses three native tabs");
  {
    NSEnumerator *itemEnumerator =
        [[navigatorTabs tabViewItems] objectEnumerator];
    NSTabViewItem *item;
    while ((item = [itemEnumerator nextObject]) != nil)
      testAssert (![[item label] isEqual: @"Issues"],
                  @"No Issues navigator tab");
  }
  [navigatorTabs selectTabViewItemWithIdentifier: @"search"];
  testAssert (
      [[[navigatorTabs selectedTabViewItem] identifier] isEqual: @"search"],
      @"Native navigator switches pages");
  [navigatorTabs selectTabViewItemWithIdentifier: @"project"];
  [windowController setupInspectorArea];
  [windowController setupNavigatorArea];
  testAssert (
      [inspectorTabs numberOfTabViewItems] == 3,
      @"Repeated setup keeps File, Image and Sound inspectors without duplicates");
  YCInspectorView *extra = [[YCInspectorView alloc] initWithFrame: NSZeroRect];
  [windowController registerInspectorView: extra];
  [windowController registerInspectorView: extra];
  testAssert ([inspectorTabs numberOfTabViewItems] == 4,
              @"Inspectors register uniquely");
  [extra release];
  NSString *inspectedPath =
      [temporaryDirectory stringByAppendingPathComponent: @"Inspector.m"];
  [@"int main(void) { return 0; }" writeToFile: inspectedPath
                                    atomically: YES
                                      encoding: NSUTF8StringEncoding
                                         error: NULL];
  YCodeEditorController *editor = [windowController editorController];
  [editor openFile: inspectedPath];
  NSView *fileInspector = [[inspectorTabs tabViewItemAtIndex: 0] view];
  NSTextView *details = [fileInspector valueForKey: @"_details"];
  testAssert (
      [[details string] rangeOfString: inspectedPath].location != NSNotFound &&
          [[details string] rangeOfString: @"Objective-C source"].location
              != NSNotFound,
      @"File inspector follows the active source file");
  NSString *imagePath =
      [temporaryDirectory stringByAppendingPathComponent: @"Preview.PNG"];
  NSBitmapImageRep *bitmap =
      [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                              pixelsWide: 32
                                              pixelsHigh: 24
                                           bitsPerSample: 8
                                         samplesPerPixel: 4
                                                hasAlpha: YES
                                                isPlanar: NO
                                          colorSpaceName: NSDeviceRGBColorSpace
                                             bytesPerRow: 0
                                            bitsPerPixel: 0];
  memset ([bitmap bitmapData], 128,
          [bitmap bytesPerRow] * [bitmap pixelsHigh]);
  NSData *imageData =
      [bitmap representationUsingType: NSPNGFileType
                           properties: [NSDictionary dictionary]];
  [imageData writeToFile: imagePath atomically: YES];
  [bitmap release];
  testAssert ([editor openFile: imagePath],
              @"Open image through the ordinary file selection path");
  YCodeEditorDocument *imageDocument = [editor currentDocument];
  testAssert ([imageDocument isImageDocument] &&
                  [imageDocument textView] == nil &&
                  [[[imageDocument scrollView] documentView]
                      isKindOfClass: [NSImageView class]]
                  && ![[imageDocument scrollView] rulersVisible],
              @"Image editor displays a preview without text or rulers");
  NSClipView *imageClip = [[imageDocument scrollView] contentView];
  NSRect imageFrame = [[[imageDocument scrollView] documentView] frame];
  testAssert (fabs (NSMidX ([imageClip bounds]) - NSMidX (imageFrame)) < 1
                  && fabs (NSMidY ([imageClip bounds]) - NSMidY (imageFrame))
                         < 1,
              @"Small image is centered in both axes");
  NSSize originalClipSize = [imageClip frame].size;
  [imageClip setFrameSize: NSMakeSize (180, 140)];
  testAssert (fabs (NSMidX ([imageClip bounds]) - NSMidX (imageFrame)) < 1
                  && fabs (NSMidY ([imageClip bounds]) - NSMidY (imageFrame))
                         < 1,
              @"Image stays centered when the viewport resizes");
  [[imageClip documentView] setFrameSize: NSMakeSize (10000, 10000)];
  [imageClip scrollToPoint: NSMakePoint (100, 100)];
  testAssert (NSMinX ([imageClip bounds]) == 100
                  && NSMinY ([imageClip bounds]) == 100,
              @"Images larger than the viewport remain scrollable");
  [[imageClip documentView] setFrameSize: imageFrame.size];
  [imageClip setFrameSize: originalClipSize];
  PBXFileReference *previewFile = [[PBXFileReference alloc] init];
  [previewFile setPath: imagePath];
  YCodeProjectNavigatorItem *previewItem = [[YCodeProjectNavigatorItem alloc]
      initWithRepresentedObject: previewFile
                           type: YCodeNavigatorItemTypeFile];
  NSImage *fallbackIcon = [[previewItem icon] retain];
  [navigator updateThumbnailForItem: previewItem];
  testAssert (
      [previewItem icon] != fallbackIcon
          && NSEqualSizes ([[previewItem icon] size], NSMakeSize (16, 12)),
      @"Readable image gets a miniature navigator thumbnail");
  NSBitmapImageRep *thumbnailPixels = [NSBitmapImageRep
      imageRepWithData: [[previewItem icon] TIFFRepresentation]];
  testAssert (
      [thumbnailPixels pixelsWide] <= 16 && [thumbnailPixels pixelsHigh] <= 16,
      @"Navigator stores downsampled pixels instead of the original image");
  testAssert ([[thumbnailPixels colorAtX: 8 y: 8] alphaComponent] > 0,
              @"Thumbnail retains decoded image pixels");
  navigatorCell = [[[navigator outlineView] outlineTableColumn] dataCell];
  [navigatorCell setImage: [previewItem icon]];
  NSRect thumbnailRect =
      [navigatorCell imageRectForBounds: NSMakeRect (0, 0, 100, 20)];
  testAssert (
      NSEqualSizes (thumbnailRect.size, NSMakeSize (16, 12))
          && NSMidY (thumbnailRect) == 10,
      @"Navigator centers the thumbnail without stretching its proportions");
  [fallbackIcon release];
  [previewItem release];
  [previewFile release];
  testAssert (
      [[[inspectorTabs selectedTabViewItem] identifier] isEqual: @"image"],
      @"Selecting an image shows its inspector");
  NSTextView *imageDetails =
      [[[inspectorTabs selectedTabViewItem] view] valueForKey: @"_details"];
  testAssert (
      [[imageDetails string] rangeOfString: @"32 × 24 pixels"].location
              != NSNotFound
          &&
          [[imageDetails string] rangeOfString: @"Transparency\nYes"].location
              != NSNotFound,
      @"Image inspector reports decoded dimensions and transparency");
  [imageDocument setContent: @"Do not overwrite image bytes"];
  [imageDocument insertText: @"text" atLocation: 0];
  testAssert (
      ![imageDocument isModified] && [editor saveCurrentFile] &&
          [[NSData dataWithContentsOfFile: imagePath] isEqual: imageData],
      @"Text editing and saving cannot corrupt an image");
  NSUInteger openCount = [[editor openDocuments] count];
  testAssert ([editor openFile: imagePath] &&
                  [[editor openDocuments] count] == openCount,
              @"Repeated image selection reuses its tab");
  testAssert ([imageDocument reloadFromFile], @"Reload image preview");
  [editor openFile: inspectedPath];
  testAssert (
      ![[editor currentDocument] isImageDocument] &&
          [[editor currentDocument] textView] != nil &&
          [[[inspectorTabs selectedTabViewItem] identifier] isEqual: @"file"] &&
          [[imageDetails string] isEqual: @"No image selected."],
      @"Switching back to source restores text editing and clears image details");
  NSString *invalidImage =
      [temporaryDirectory stringByAppendingPathComponent: @"Broken.png"];
  [@"not an image" writeToFile: invalidImage
                    atomically: YES
                      encoding: NSUTF8StringEncoding
                         error: NULL];
  PBXFileReference *brokenFile = [[PBXFileReference alloc] init];
  [brokenFile setPath: invalidImage];
  YCodeProjectNavigatorItem *brokenItem = [[YCodeProjectNavigatorItem alloc]
      initWithRepresentedObject: brokenFile
                           type: YCodeNavigatorItemTypeFile];
  NSImage *brokenIcon = [brokenItem icon];
  [navigator updateThumbnailForItem: brokenItem];
  testAssert ([brokenItem icon] == brokenIcon,
              @"Unreadable image retains the normal navigator file icon");
  [brokenItem release];
  [brokenFile release];
  testAssert (![editor openFile: invalidImage] &&
                  [[editor openDocuments] count] == openCount,
              @"Invalid images do not open as editable text");
  {
    NSEnumerator *openDocumentEnumerator =
        [[NSArray arrayWithArray: [editor openDocuments]] objectEnumerator];
    YCodeEditorDocument *openDocument;
    while ((openDocument = [openDocumentEnumerator nextObject]) != nil)
      [[[editor tabForDocument: openDocument] closeButton] performClick: nil];
  }
  testAssert ([[editor openDocuments] count] == 0,
              @"Close buttons remove both source and image tabs");
  testAssert ([[details string] isEqual: @"No source file selected."],
              @"Closing the final editor clears File inspector");

  testSaveActiveFile (document, temporaryDirectory);
  testDesktopTrash (temporaryDirectory);
  testGroupRemoval (temporaryDirectory);
  testProjectFileMembership (document, temporaryDirectory);

  // A failed read must report an error and preserve an already loaded project.
  PBXProject *originalProject = [document project];
  NSArray *invalidContents = [NSArray
      arrayWithObjects:
          @"", @"not a property list", @"{ objects = {}; }",
          @"{ objects = { ROOT = { isa = PBXGroup; }; }; rootObject = ROOT; }",
          nil];
  NSString *invalidPackage =
      [temporaryDirectory stringByAppendingPathComponent: @"Invalid.xcodeproj"];
  [manager createDirectoryAtPath: invalidPackage
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSUInteger index;
  for (index = 0; index < [invalidContents count]; index++)
    {
      if (index > 0)
        [[invalidContents objectAtIndex: index]
            writeToFile: [invalidPackage
                            stringByAppendingPathComponent: @"project.pbxproj"]
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
      error = nil;
      testAssert (![document readFromURL: [NSURL fileURLWithPath: invalidPackage]
                                  ofType: @"YCodeXcodeProjectType"
                                   error: &error]
                      && error != nil,
                  @"Reject missing, malformed, or invalid project root");
      testAssert ([document project] == originalProject &&
                      [[document fileURL] isEqual: url],
                  @"Keep loaded document intact after failed read");
    }
  [document close];
  testWindowResizing (temporaryDirectory);
  testLanguageServer (temporaryDirectory);
  testCodeUnderstanding (temporaryDirectory);
  testSemanticEdits (temporaryDirectory);
  testCompilationCapture (temporaryDirectory);
  testCompilerSettings (temporaryDirectory);
  testInitialCursorPosition (temporaryDirectory);
  testColumnGuide ();
  testEditorEditing (temporaryDirectory);
  testEditorBundles ();
  testEditorBundleFiles (temporaryDirectory);
  testBuildtoolEditor (temporaryDirectory);
  testModelViewer (temporaryDirectory);
  testEditorTabOverflow ();
  testEditorFiles (temporaryDirectory);
  testPrinting ();
  testUMLDiagram (temporaryDirectory);
  testDependencyEditor (temporaryDirectory);
  testWorkspaceGraph (temporaryDirectory);
  testGNUstepSettings (temporaryDirectory);
  testProjectCenterManagement (temporaryDirectory);
  testProjectCenterImport (temporaryDirectory);
  testProjectCenterExport (temporaryDirectory);
  testResultNavigation (temporaryDirectory);
  testSearchAndTestNavigator (temporaryDirectory);
  testGitOutputEscapes ();
  testGitCommitAndPush (temporaryDirectory);
  testGitHubSharing (temporaryDirectory);
  testGitCollaboration (temporaryDirectory);
  testGitHistoryGraph (temporaryDirectory);
  testArchitectureSelection (temporaryDirectory);
  testMakefileOpening (temporaryDirectory);
  testMakeDirectory (temporaryDirectory);
  testSynchronizedNavigator (temporaryDirectory);
  testBuildAndRun (temporaryDirectory);
  testBuildIssuesPane (temporaryDirectory);
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  {
    NSEnumerator *keyEnumerator =
        [[[defaults dictionaryRepresentation] allKeys] objectEnumerator];
    NSString *key;
    while ((key = [keyEnumerator nextObject]) != nil)
      {
        if ([key hasPrefix: @"YCodeLastSourceFile:"] &&
            [key rangeOfString: temporaryDirectory].location != NSNotFound)
          [defaults removeObjectForKey: key];
      }
  }
  if (savedNavigator)
    [defaults setObject: savedNavigator forKey: @"YCodeNavigatorHidden"];
  else
    [defaults removeObjectForKey: @"YCodeNavigatorHidden"];
  [savedNavigator release];
  if (savedWindowFrame)
    [defaults setObject: savedWindowFrame
                 forKey: @"NSWindow Frame YCodeMainWindow"];
  else
    [defaults removeObjectForKey: @"NSWindow Frame YCodeMainWindow"];
  [savedWindowFrame release];
  [defaults synchronize];
  [manager removeItemAtPath: temporaryDirectory error: NULL];
  NSLog (@"Ycode project loading checks: %lu failures",
         (unsigned long)failures);
  [pool drain];
  return failures ? 1 : 0;
}
