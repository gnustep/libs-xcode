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

static NSString *
workflowGit (NSString *directory, NSArray *arguments)
{
  NSTask *task = [NSTask new];
  NSPipe *pipe = [NSPipe pipe];
  [task setLaunchPath: @"/usr/bin/env"];
  NSMutableArray *args = [NSMutableArray arrayWithObject: @"git"];
  [args addObjectsFromArray: arguments];
  [task setArguments: args];
  [task setCurrentDirectoryPath: directory];
  [task setStandardOutput: pipe];
  [task setStandardError: pipe];
  [task launch];
  NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
  [task waitUntilExit];
  testAssert (
      [task terminationStatus] == 0,
      [NSString stringWithFormat: @"Git fixture command: %@", arguments]);
  NSString *output
      = AUTORELEASE ([[NSString alloc] initWithData: data
                                           encoding: NSUTF8StringEncoding]);
  [task release];
  return output;
}

static void
waitForWorkflowGit (YCodeGitController *git)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 15];
  while ([git isBusy] && [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert (![git isBusy], @"Git operations finish without blocking the UI");
}

static void
selectWorkflowGitPaths (YCodeGitController *git, NSArray *paths)
{
  NSArray *entries = [git valueForKeyPath: @"_repository._entries"];
  NSMutableIndexSet *indexes = [NSMutableIndexSet indexSet];
  NSUInteger i;
  for (i = 0; i < [entries count]; i++)
    if ([paths
            containsObject: [[entries objectAtIndex: i] objectForKey: @"path"]])
      [indexes addIndex: i];
  testAssert ([indexes count] == [paths count],
              @"Select the requested Git fixture paths");
  [[git valueForKey: @"_table"] selectRowIndexes: indexes
                           byExtendingSelection: NO];
}

static void
captureWorkflowPanel (id controller, NSString *filename)
{
  NSString *directory = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_WORKFLOW_SCREENSHOTS"];
  if (![directory length])
    return;
  NSPanel *panel = [controller valueForKey: @"_panel"];
  [panel makeKeyAndOrderFront: nil];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
  [panel display];
  NSView *view = [panel contentView];
  NSBitmapImageRep *bitmap =
      [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
  NSData *data = [bitmap representationUsingType: NSPNGFileType
                                      properties: [NSDictionary dictionary]];
  [data writeToFile: [directory stringByAppendingPathComponent: filename]
         atomically: YES];
}

void
testGitHistoryGraph (NSString *directory)
{
#ifndef _WIN32
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id oldCount = [[defaults objectForKey: @"YCodeGitHistoryCommitCount"] retain];
  [defaults setInteger: 50 forKey: @"YCodeGitHistoryCommitCount"];
  NSString *root =
      [directory stringByAppendingPathComponent: @"Graph Repository"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  workflowGit (root, [NSArray arrayWithObjects: @"init", @"-q", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.name",
                                               @"Graph Author", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.email",
                                               @"graph@example.invalid", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"commit.gpgSign",
                                               @"false", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                               @"/dev/null", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"commit", @"--allow-empty",
                                               @"-m", @"Base", nil]);
  NSString *branch = [YCodeGitController branchForDirectory: root];
  NSString *base = [workflowGit (
      root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
      stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]];
  workflowGit (root,
               [NSArray arrayWithObjects: @"checkout", @"-b", @"feature", nil]);
  [@"feature change\n"
      writeToFile: [root stringByAppendingPathComponent: @"feature.txt"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  workflowGit (root, [NSArray arrayWithObjects: @"add", @"feature.txt", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"commit", @"-m",
                                               @"Feature commit", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"checkout", branch, nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"commit", @"--allow-empty",
                                               @"-m", @"Main commit", nil]);
  workflowGit (root,
               [NSArray arrayWithObjects: @"merge", @"--no-ff", @"feature",
                                         @"-m", @"Merge feature", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"tag", @"release-test", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"checkout", @"-b", @"unmerged",
                                               base, nil]);
  workflowGit (root,
               [NSArray arrayWithObjects: @"commit", @"--allow-empty", @"-m",
                                         @"Unmerged commit", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"checkout", branch, nil]);
  YCodeProject *project = [YCodeProject new];
  [project
      setProjectPath: [root stringByAppendingPathComponent: @"Graph.xcodeproj"]];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  YCodeGitController *git =
      [[YCodeGitController alloc] initWithWindowController: window];
  [git show];
  waitForWorkflowGit (git);
  [git history: nil];
  waitForWorkflowGit (git);
  NSArray *rows = [git valueForKey: @"_historyRows"];
  NSUInteger count = 0, i, feature = NSNotFound;
  BOOL connectors = NO, tags = NO;
  for (i = 0; i < [rows count]; i++)
    {
      NSDictionary *row = [rows objectAtIndex: i];
      if ([row objectForKey: @"hash"])
        count++;
      if ([[row objectForKey: @"parents"] count] == 2 &&
          [[[row objectForKey: @"graph"] objectForKey: @"edges"] count] >= 2)
        connectors = YES;
      if ([[row objectForKey: @"subject"] isEqual: @"Feature commit"])
        feature = i;
      if ([[row objectForKey: @"refs"] length] &&
          [[row objectForKey: @"refs"] rangeOfString: @"release-test"].location
              != NSNotFound)
        tags = YES;
    }
  testAssert (
      count == 4 && [rows count] == 4 && connectors && tags,
      @"Current-branch history shows merge connectors and branch/tag decorations");
  NSTableView *table = [git valueForKey: @"_history"];
  if (feature != NSNotFound)
    [table selectRowIndexes: [NSIndexSet indexSetWithIndex: feature]
        byExtendingSelection: NO];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_details"] string] rangeOfString: @"+feature change"]
              .location
          != NSNotFound,
      @"Selecting a graph commit automatically displays its patch");
  [git moreHistory: nil];
  waitForWorkflowGit (git);
  rows = [git valueForKey: @"_historyRows"];
  testAssert ([table selectedRow] >= 0 &&
                  [[[rows objectAtIndex: [table selectedRow]]
                      objectForKey: @"subject"] isEqual: @"Feature commit"],
              @"More History preserves the selected commit");
  NSPopUpButton *scope = [git valueForKey: @"_historyScope"];
  [scope selectItemAtIndex: 1];
  [git historyScopeChanged: nil];
  waitForWorkflowGit (git);
  rows = [git valueForKey: @"_historyRows"];
  count = 0;
  for (i = 0; i < [rows count]; i++)
    if ([[rows objectAtIndex: i] objectForKey: @"hash"])
      count++;
  testAssert (
      count == 5 &&
          [[git valueForKey: @"_historyLimit"] unsignedIntegerValue] == 100,
      @"All Branches includes unmerged history and retains the commit limit");
  NSTextField *countField = [git valueForKey: @"_historyCount"];
  [countField setStringValue: @"0"];
  [git historyCountChanged: nil];
  testAssert (![git isBusy] && [[git valueForKey: @"_historyRows"] count] == 5,
              @"Invalid commit counts leave the existing graph intact");
  [countField setStringValue: @"2"];
  [git historyCountChanged: nil];
  waitForWorkflowGit (git);
  testAssert ([[git valueForKey: @"_historyRows"] count] == 2 &&
                  [defaults integerForKey: @"YCodeGitHistoryCommitCount"] == 2,
              @"GUI commit count limits history and saves the preference");
  [git moreHistory: nil];
  waitForWorkflowGit (git);
  testAssert ([[git valueForKey: @"_historyRows"] count] == 4 &&
                  [countField integerValue] == 4,
              @"More History doubles the displayed count");
  [countField setStringValue: @"250"];
  [git historyCountChanged: nil];
  waitForWorkflowGit (git);
  YCodeGitController *reopened =
      [[YCodeGitController alloc] initWithWindowController: window];
  testAssert ([[reopened valueForKey: @"_historyCount"] integerValue] == 250,
              @"New Source Control panels restore the chosen count");
  [reopened close];
  [reopened release];
  NSPopUpButton *view = [git valueForKey: @"_historyView"];
  [view selectItemAtIndex: 0];
  [git historyViewChanged: nil];
  testAssert (
      [[table enclosingScrollView] isHidden]
          && ![[[git valueForKey: @"_table"] enclosingScrollView] isHidden],
      @"Changes view restores the working-tree table");
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--git-graph-screenshot"])
    {
      [git history: nil];
      waitForWorkflowGit (git);
      NSView *content = [[git valueForKey: @"_panel"] contentView];
      [[content window] display];
      NSBitmapImageRep *bitmap =
          [content bitmapImageRepForCachingDisplayInRect: [content bounds]];
      [content cacheDisplayInRect: [content bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: @"/tmp/ycode-git-graph.png"
           atomically: YES];
    }
  [git close];
  [git release];
  [window close];
  [window release];
  [project release];
  if (oldCount)
    [defaults setObject: oldCount forKey: @"YCodeGitHistoryCommitCount"];
  else
    [defaults removeObjectForKey: @"YCodeGitHistoryCommitCount"];
  [defaults synchronize];
  [oldCount release];
#endif
}

void
testGitCollaboration (NSString *temporaryDirectory)
{
#ifndef _WIN32
  id oldHistoryCount = [[[NSUserDefaults standardUserDefaults]
      objectForKey: @"YCodeGitHistoryCommitCount"] retain];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Git Collaboration"];
  NSString *remote = [temporaryDirectory
      stringByAppendingPathComponent: @"Collaboration Remote.git"];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  workflowGit (root, [NSArray arrayWithObjects: @"init", @"-q", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.name",
                                               @"Ycode Test", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.email",
                                               @"ycode@example.invalid", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"commit.gpgSign",
                                               @"false", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                               @"/dev/null", nil]);
  workflowGit (root,
               [NSArray arrayWithObjects: @"init", @"--bare", remote, nil]);
  NSString *file = [root stringByAppendingPathComponent: @"shared.txt"];
  [@"base\n" writeToFile: file
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project
      setProjectPath: [root stringByAppendingPathComponent: @"Main.xcodeproj"]];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  [window showWindow: nil];
  YCodeGitController *git =
      [[YCodeGitController alloc] initWithWindowController: window];
  [git show];
  waitForWorkflowGit (git);
  [git diff: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_details"] string] rangeOfString: @"+base"].location
          != NSNotFound,
      @"Review displays a new file as an addition without staging it");
  [[git valueForKey: @"_message"] setStringValue: @"Initial subject"];
  [[git valueForKey: @"_body"] setString: @"First body line\nSecond body line"];
  [git commit: nil];
  waitForWorkflowGit (git);
  NSString *message = workflowGit (
      root, [NSArray arrayWithObjects: @"log", @"-1", @"--format=%B", nil]);
  testAssert (
      [message rangeOfString:
                   @"Initial subject\n\nFirst body line\nSecond body line"]
              .location
          != NSNotFound,
      @"Commit preserves a subject and multiline body");
  NSString *mainBranch = [YCodeGitController branchForDirectory: root];
  [[git valueForKey: @"_remote"] setStringValue: @"origin"];
  [[git valueForKey: @"_remoteURL"] setStringValue: remote];
  [git saveRemote: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_summary"] stringValue] rangeOfString: remote]
              .location
          != NSNotFound,
      @"Remote setup displays the actual push URL");
  [git push: nil];
  waitForWorkflowGit (git);
  testAssert (
      [workflowGit (
          root, [NSArray arrayWithObjects: @"rev-parse", @"@{upstream}", nil])
          isEqual: workflowGit (root, [NSArray arrayWithObjects: @"rev-parse",
                                                               @"HEAD", nil])],
      @"Publishing a branch establishes its upstream");
  [[git valueForKey: @"_branch"] setStringValue: @"topic"];
  [git createBranch: nil];
  waitForWorkflowGit (git);
  testAssert ([[YCodeGitController branchForDirectory: root] isEqual: @"topic"],
              @"Create Branch switches to the new local branch");
  [[git valueForKey: @"_branch"] setStringValue: mainBranch];
  [git switchBranch: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[YCodeGitController branchForDirectory: root] isEqual: mainBranch],
      @"Switch Branch selects an existing branch");

  /* Another project window in the same repository must protect its buffers. */
  YCodeProject *sibling = [YCodeProject new];
  [sibling
      setProjectPath: [root
                         stringByAppendingPathComponent: @"Sibling.xcodeproj"]];
  YCodeWindowController *other = [YCodeWindowController new];
  [other setProject: sibling];
  [other showWindow: nil];
  [[window editorController] openFile: file];
  [[other editorController] openFile: file];
  YCodeEditorDocument *otherDocument =
      [[other editorController] documentForFilePath: file];
  [otherDocument setContent: @"unsaved sibling\n"];
  [otherDocument setModified: YES];
  [@"disk change\n" writeToFile: file
                     atomically: YES
                       encoding: NSUTF8StringEncoding
                          error: NULL];
  [git refresh: nil];
  waitForWorkflowGit (git);
  selectWorkflowGitPaths (git, [NSArray arrayWithObject: @"shared.txt"]);
  [git stage: nil];
  testAssert (
      ![git isBusy] &&
          [[[git valueForKey: @"_status"] stringValue]
              rangeOfString: @"all project windows"]
                  .location
              != NSNotFound,
      @"Stage refuses unsaved sibling-window edits even when the owner has a clean copy");
  [git revert: nil];
  testAssert (
      ![git isBusy] &&
          [[[git valueForKey: @"_status"] stringValue]
              rangeOfString: @"unsaved edits"]
                  .location
              != NSNotFound,
      @"Revert checks every project's buffers before showing confirmation");
  [[git valueForKey: @"_branch"] setStringValue: @"topic"];
  [git switchBranch: nil];
  testAssert (
      ![git isBusy] &&
          [[YCodeGitController branchForDirectory: root] isEqual: mainBranch],
      @"Branch switching refuses unsaved sibling editors");
  [@"base\n" writeToFile: file
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  [otherDocument setModified: NO];
  [otherDocument reloadFromFile];
  [[[window editorController] documentForFilePath: file]
      checkForExternalChanges];
  [other close];
  [other release];
  [sibling release];

  /* Simulate another developer and fetch/pull their commit using the panel. */
  NSString *peer =
      [temporaryDirectory stringByAppendingPathComponent: @"Peer Clone"];
  workflowGit (root, [NSArray arrayWithObjects: @"clone", @"--branch",
                                               mainBranch, remote, peer, nil]);
  workflowGit (
      peer, [NSArray arrayWithObjects: @"config", @"user.name", @"Peer", nil]);
  workflowGit (peer, [NSArray arrayWithObjects: @"config", @"user.email",
                                               @"peer@example.invalid", nil]);
  workflowGit (peer, [NSArray arrayWithObjects: @"config", @"commit.gpgSign",
                                               @"false", nil]);
  workflowGit (peer, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                               @"/dev/null", nil]);
  [@"peer edit\n"
      writeToFile: [peer stringByAppendingPathComponent: @"shared.txt"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  workflowGit (
      peer, [NSArray arrayWithObjects: @"commit", @"-am", @"Peer change", nil]);
  workflowGit (peer, [NSArray arrayWithObject: @"push"]);
  [git fetch: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_summary"] stringValue] rangeOfString: @"+0 -1"]
              .location
          != NSNotFound,
      @"Fetch refreshes upstream ahead/behind counts");
  [git pull: nil];
  waitForWorkflowGit (git);
  testAssert (
      [workflowGit (root,
                    [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
          isEqual: workflowGit (peer, [NSArray arrayWithObjects: @"rev-parse",
                                                               @"HEAD", nil])],
      @"Pull fast-forwards to the selected remote branch");
  testAssert ([[[[window editorController] documentForFilePath: file] content]
                  isEqual: @"peer edit\n"],
              @"Pull refreshes open editors");
  [git setUpstream: nil];
  waitForWorkflowGit (git);
  [git history: nil];
  waitForWorkflowGit (git);
  testAssert ([[git valueForKey: @"_history"] numberOfRows] == 2,
              @"History exposes selectable commits");
  [git showCommit: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_details"] string] rangeOfString: @"+peer edit"]
              .location
          != NSNotFound,
      @"Commit review includes its changed-file patch");
  NSUInteger previousHistoryLimit =
      [[git valueForKey: @"_historyLimit"] unsignedIntegerValue];
  [git moreHistory: nil];
  waitForWorkflowGit (git);
  testAssert ([[git valueForKey: @"_historyLimit"] unsignedIntegerValue]
                  == MIN (previousHistoryLimit * 2, 100000),
              @"More History expands the history window");

  /* Refuse divergent Pull without creating a merge or rewriting local history. */
  NSString *base = [workflowGit (
      root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
      stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]];
  [@"ours\n" writeToFile: file
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  [[git valueForKey: @"_message"] setStringValue: @"Local divergence"];
  [git commit: nil];
  waitForWorkflowGit (git);
  NSString *ours = [workflowGit (
      root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
      stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]];
  [@"theirs\n" writeToFile: [peer stringByAppendingPathComponent: @"shared.txt"]
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  workflowGit (peer, [NSArray arrayWithObjects: @"commit", @"-am",
                                               @"Peer divergence", nil]);
  workflowGit (peer, [NSArray arrayWithObject: @"push"]);
  [git pull: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_status"] stringValue] rangeOfString: @"failed"]
                  .location
              != NSNotFound
          && [[workflowGit (
              root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
              stringByTrimmingCharactersInSet: [NSCharacterSet
                                                  newlineCharacterSet]]
              isEqual: ours],
      @"Divergent Pull fails without merging or rebasing");

  /* A three-way index provides deterministic base/ours/theirs without a modal merge. */
  NSString *theirs = [@"origin/" stringByAppendingString: mainBranch];
  workflowGit (root, [NSArray arrayWithObjects: @"read-tree", @"-i", @"-m",
                                               base, ours, theirs, nil]);
  [git refresh: nil];
  waitForWorkflowGit (git);
  [git conflicts: nil];
  testAssert ([[git valueForKey: @"_table"] numberOfSelectedRows] == 1,
              @"Conflicts navigates to unmerged paths");
  [git reviewConflict: nil];
  waitForWorkflowGit (git);
  captureWorkflowPanel (
      [NSDictionary dictionaryWithObject:
                        [git valueForKeyPath: @"_conflicts._conflictPanel"]
                                  forKey: @"_panel"],
      @"git-merge.png");
  NSArray *stages = [git valueForKeyPath: @"_conflicts._conflictViews"];
  testAssert ([stages count] == 3 &&
                  [[[stages objectAtIndex: 0] string] isEqual: @"peer edit\n"] &&
                  [[[stages objectAtIndex: 1] string] isEqual: @"ours\n"] &&
                  [[[stages objectAtIndex: 2] string] isEqual: @"theirs\n"],
              @"Merge View shows the actual three Git index stages");
  [[git valueForKeyPath: @"_conflicts._resolution"] setString: @"resolved\n"];
  [git applyResolution: nil];
  YCodeEditorDocument *document =
      [[window editorController] documentForFilePath: file];
  testAssert ([[document content] isEqual: @"resolved\n"] &&
                  [document isModified],
              @"Merge resolution is an unsaved editor edit");
  [[[document textView] undoManager] undo];
  testAssert ([[document content] isEqual: @"ours\n"],
              @"Merge resolution can be undone");
  [document setModified: NO];
  workflowGit (root,
               [NSArray arrayWithObjects: @"reset", @"--mixed", @"HEAD", nil]);

  /* Live output and cancellation of TERM-resistant hook descendants. */
  NSString *hooks = [root stringByAppendingPathComponent: @".git/hooks"];
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                               hooks, nil]);
  NSString *hook = [hooks stringByAppendingPathComponent: @"pre-commit"];
  [@"#!/bin/sh\ntrap '' TERM\necho live-hook-output\nsleep 30 &\necho $! > .git/ycode-child-pid\nwait\n"
      writeToFile: hook
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager setAttributes: [NSDictionary
                             dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                           forKey: NSFilePosixPermissions]
            ofItemAtPath: hook
                   error: NULL];
  [@"pending hook commit\n" writeToFile: file
                             atomically: YES
                               encoding: NSUTF8StringEncoding
                                  error: NULL];
  [[git valueForKey: @"_message"] setStringValue: @"Cancelled hook commit"];
  [git commit: nil];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 10];
  while ([git isBusy] && [deadline timeIntervalSinceNow] > 0 &&
         [[[git valueForKey: @"_details"] string]
             rangeOfString: @"live-hook-output"]
                 .location
             == NSNotFound)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert ([git isBusy] &&
                  [[[git valueForKey: @"_details"] string]
                      rangeOfString: @"live-hook-output"]
                          .location
                      != NSNotFound,
              @"Git output streams while a hook is still running");
  [git cancel: nil];
  waitForWorkflowGit (git);
  testAssert (
      ![git isBusy] &&
          [[[git valueForKey: @"_message"] stringValue]
              isEqual: @"Cancelled hook commit"],
      @"Cancellation releases the panel even when descendants ignore TERM");
#ifdef __linux__
  int childPID =
      [[NSString stringWithContentsOfFile: [root stringByAppendingPathComponent:
                                                    @".git/ycode-child-pid"]
                                 encoding: NSUTF8StringEncoding
                                    error: NULL] intValue];
  NSString *childState = [NSString
      stringWithContentsOfFile: [NSString
                                   stringWithFormat: @"/proc/%d/stat", childPID]
                      encoding: NSUTF8StringEncoding
                         error: NULL];
  testAssert (
      childPID > 0
          && (!childState ||
              [childState rangeOfString: @") Z"].location != NSNotFound),
      @"Cancellation kills the hook's child process, not just the Git parent");
#endif
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedTimeout = [[defaults objectForKey: @"YCodeGitCommandTimeout"] retain];
  [defaults setDouble: 1 forKey: @"YCodeGitCommandTimeout"];
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert ([[git valueForKeyPath: @"_command._timedOut"] boolValue],
              @"A command deadline stops a stalled hook");
  if (savedTimeout)
    [defaults setObject: savedTimeout forKey: @"YCodeGitCommandTimeout"];
  else
    [defaults removeObjectForKey: @"YCodeGitCommandTimeout"];
  [savedTimeout release];
  [manager removeItemAtPath: hook error: NULL];
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert ([[git valueForKeyPath: @"_repository._entries"] count] == 0,
              @"Git remains usable after cancellation and timeout");
  /* A hook can leave a child holding stdout after Git itself has exited. */
  [@"#!/bin/sh\necho parent-will-exit\nsleep 30 &\nexit 0\n"
      writeToFile: hook
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager setAttributes: [NSDictionary
                             dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                           forKey: NSFilePosixPermissions]
            ofItemAtPath: hook
                   error: NULL];
  [@"inherited pipe\n" writeToFile: file
                        atomically: YES
                          encoding: NSUTF8StringEncoding
                             error: NULL];
  [[git valueForKey: @"_message"] setStringValue: @"Inherited pipe commit"];
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert (
      ![git isBusy] && [[git valueForKeyPath: @"_command._timedOut"] boolValue],
      @"A descendant holding stdout after Git exits cannot leave the panel busy");
  [manager removeItemAtPath: hook error: NULL];
  [git refresh: nil];
  waitForWorkflowGit (git);
  /* Branch metadata must distinguish detached HEAD from an unnamed branch. */
  workflowGit (
      root, [NSArray arrayWithObjects: @"checkout", @"--detach", @"HEAD", nil]);
  [git refresh: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_summary"] stringValue] rangeOfString: @"detached"]
              .location
          != NSNotFound,
      @"Detached HEAD is explicit in repository state");
  [[git valueForKey: @"_branch"] setStringValue: mainBranch];
  [git switchBranch: nil];
  waitForWorkflowGit (git);
  captureWorkflowPanel (git, @"git-collaboration.png");
  /* Closing the actual panel must release a live process, not merely hide it. */
  [@"#!/bin/sh\necho close-hook-start\nsleep 30 &\nwait\n"
      writeToFile: hook
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager setAttributes: [NSDictionary
                             dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                           forKey: NSFilePosixPermissions]
            ofItemAtPath: hook
                   error: NULL];
  [@"closing panel\n" writeToFile: file
                       atomically: YES
                         encoding: NSUTF8StringEncoding
                            error: NULL];
  [[git valueForKey: @"_message"] setStringValue: @"Panel close"];
  [git commit: nil];
  deadline = [NSDate dateWithTimeIntervalSinceNow: 10];
  while ([git isBusy] && [deadline timeIntervalSinceNow] > 0 &&
         [[[git valueForKey: @"_details"] string]
             rangeOfString: @"close-hook-start"]
                 .location
             == NSNotFound)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  testAssert ([git isBusy], @"Close fixture reaches a running Git command");
  [[git valueForKey: @"_panel"] close];
  testAssert (![git isBusy] && [[git valueForKey: @"_closed"] boolValue] &&
                  [git valueForKeyPath: @"_command._timer"] == nil,
              @"Panel closure stops Git and releases its deadline timer");
  [git show];
  waitForWorkflowGit (git);
  testAssert (
      ![[git valueForKey: @"_closed"] boolValue],
      @"Source Control can reopen after cancelling through panel closure");

  [git close];
  [git release];
  [window close];
  [window release];
  [project release];
  if (oldHistoryCount)
    [[NSUserDefaults standardUserDefaults]
        setObject: oldHistoryCount
           forKey: @"YCodeGitHistoryCommitCount"];
  else
    [[NSUserDefaults standardUserDefaults]
        removeObjectForKey: @"YCodeGitHistoryCommitCount"];
  [[NSUserDefaults standardUserDefaults] synchronize];
  [oldHistoryCount release];
#endif
}

void
testGitHubSharing (NSString *temporaryDirectory)
{
#if defined(GNUSTEP) && !defined(_WIN32)
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [temporaryDirectory
      stringByAppendingPathComponent: @"GitHub Project With Spaces"];
  NSString *bin =
      [temporaryDirectory stringByAppendingPathComponent: @"fake-gh"];
  NSString *log =
      [temporaryDirectory stringByAppendingPathComponent: @"gh-arguments.txt"];
  NSString *bare =
      [temporaryDirectory stringByAppendingPathComponent: @"github-remote.git"];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager createDirectoryAtPath: bin
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *script
      = @"#!/bin/sh\nset -eu\nprintf '%s\\n' \"$@\" >> \"$YCODE_FAKE_GH_LOG\"\ncase \"$1:$2\" in\nauth:status) test \"${YCODE_FAKE_GH_FAIL_AUTH:-0}\" = 0; exit $?;;\nrepo:create) shift 3;;\n*) exit 99;;\nesac\nsource= remote=\nwhile test $# -gt 0; do\ncase \"$1\" in\n--source) source=$2; shift 2;;\n--remote) remote=$2; shift 2;;\n*) shift;;\nesac\ndone\ngit -C \"$source\" remote add \"$remote\" \"$YCODE_FAKE_GH_REMOTE\"\ngit -C \"$source\" push -u \"$remote\" HEAD\n";
  NSString *tool = [bin stringByAppendingPathComponent: @"gh"];
  [script writeToFile: tool
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  [manager setAttributes: [NSDictionary
                             dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                           forKey: NSFilePosixPermissions]
            ofItemAtPath: tool
                   error: NULL];
  NSProcessInfo *info = [NSProcessInfo processInfo];
  NSDictionary *old = [[info environment] copy];
  [info setValue: [bin
                     stringByAppendingFormat: @":%@",
                                             [old objectForKey: @"PATH"] ?: @""]
      inEnvironment: @"PATH"];
  [info setValue: log inEnvironment: @"YCODE_FAKE_GH_LOG"];
  [info setValue: bare inEnvironment: @"YCODE_FAKE_GH_REMOTE"];
  [info setValue: @"0" inEnvironment: @"YCODE_FAKE_GH_FAIL_AUTH"];
  workflowGit (root, [NSArray arrayWithObjects: @"init", @"--bare", bare, nil]);
  YCodeProject *project = [YCodeProject new];
  [project
      setProjectPath: [root
                         stringByAppendingPathComponent: @"Example.xcodeproj"]];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  YCodeGitController *git =
      [[YCodeGitController alloc] initWithWindowController: window];
  NSString *file = [root stringByAppendingPathComponent: @"hello.txt"];
  [@"hello" writeToFile: file
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  answerCloseAlert (NSAlertSecondButtonReturn);
  [git shareOnGitHub: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[git valueForKeyPath: @"_repository._root"] isEqual: root] &&
          [[git valueForKey: @"_continueSharing"] boolValue] &&
          [[git valueForKeyPath: @"_repository._entries"] count] == 1,
      @"Initialization continues to file review without another Share click");
  [git cancel: nil];
  testAssert (![[git valueForKey: @"_continueSharing"] boolValue]
                  && ![manager fileExistsAtPath: log],
              @"Cancelling review clears the pending upload");
  [git beginGitHubPublishWithName: @"example" remote: @"origin" private: YES];
  waitForWorkflowGit (git);
  testAssert (![manager fileExistsAtPath: log],
              @"An initial commit is required before contacting GitHub");
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.name",
                                               @"Ycode Test", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.email",
                                               @"test@example.invalid", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"commit.gpgSign",
                                               @"false", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                               @"/dev/null", nil]);
  [git shareOnGitHub: nil];
  waitForWorkflowGit (git);
  [[git valueForKey: @"_message"] setStringValue: @"Initial"];
  answerCloseAlert (0);
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert (![[git valueForKey: @"_continueSharing"] boolValue]
                  && ![manager fileExistsAtPath: log]
                  && ![[git valueForKeyPath: @"_repository._entries"] count],
              @"Cancelling creation after committing leaves the commit local");
  [@"changed" writeToFile: file
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: NULL];
  [git beginGitHubPublishWithName: @"example" remote: @"origin" private: YES];
  waitForWorkflowGit (git);
  testAssert (![manager fileExistsAtPath: log],
              @"Uncommitted files prevent GitHub creation");

  testAssert (![git beginGitHubPublishWithName: @"--public"
                                        remote: @"origin"
                                       private: YES],
              @"GitHub names cannot inject command options");
  [info setValue: @"1" inEnvironment: @"YCODE_FAKE_GH_FAIL_AUTH"];
  [git shareOnGitHub: nil];
  waitForWorkflowGit (git);
  [[git valueForKey: @"_message"] setStringValue: @"Changed"];
  answerCloseAlert (1);
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[git valueForKeyPath: @"_github._githubArguments"]
          containsObject: @"--private"],
      @"Commit continues to the GitHub dialog with private visibility");
  NSString *record = [NSString stringWithContentsOfFile: log
                                               encoding: NSUTF8StringEncoding
                                                  error: NULL];
  testAssert (
      [record rangeOfString: @"create"].location == NSNotFound &&
          [[[[git valueForKey: @"_details"] string] description]
              rangeOfString: @"gh auth login"]
                  .location
              != NSNotFound,
      @"Authentication failure stops creation and explains how to log in");
  [info setValue: @"0" inEnvironment: @"YCODE_FAKE_GH_FAIL_AUTH"];
  [git beginGitHubPublishWithName: @"owner/example"
                           remote: @"origin"
                          private: YES];
  waitForWorkflowGit (git);
  record = [NSString stringWithContentsOfFile: log
                                     encoding: NSUTF8StringEncoding
                                        error: NULL];
  testAssert (
      [record rangeOfString: @"owner/example\n--private\n--source\n"].location
              != NSNotFound
          && [record rangeOfString: root].location != NSNotFound &&
          [workflowGit (bare,
                        [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
              isEqual: workflowGit (root,
                                   [NSArray arrayWithObjects: @"rev-parse",
                                                             @"HEAD", nil])],
      @"GitHub CLI receives private visibility and a literal source path, and uploads commits");
  NSUInteger length = [record length];
  /* Simulate GitHub discovery only. All pushes still go to the local bare repository. */
  NSString *wrapper = [bin stringByAppendingPathComponent: @"git"];
  [@"#!/bin/sh\ncase \" $* \" in *' remote get-url --push --all -- origin '*) echo git@github.com:owner/example.git; exit 0;; esac\nPATH=${PATH#*:} exec git \"$@\"\n"
      writeToFile: wrapper
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager setAttributes: [NSDictionary
                             dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                           forKey: NSFilePosixPermissions]
            ofItemAtPath: wrapper
                   error: NULL];
  [@"update" writeToFile: file
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  [git shareOnGitHub: nil];
  waitForWorkflowGit (git);
  [[git valueForKey: @"_message"] setStringValue: @"Update"];
  answerCloseAlert (NSAlertSecondButtonReturn);
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert (
      [workflowGit (bare, [NSArray arrayWithObjects: @"show", @"HEAD:hello.txt",
                                                    nil]) isEqual: @"update"],
      @"Sharing with a selected GitHub remote offers Push after commit");
  workflowGit (root, [NSArray arrayWithObjects: @"commit", @"--allow-empty",
                                               @"-m", @"Local only", nil]);
  answerCloseAlert (NSAlertFirstButtonReturn);
  [git shareOnGitHub: nil];
  waitForWorkflowGit (git);
  testAssert (
      ![workflowGit (bare,
                     [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
          isEqual: workflowGit (root, [NSArray arrayWithObjects: @"rev-parse",
                                                               @"HEAD", nil])],
      @"Cancelling the push leaves unpublished commits local");
  [git beginGitHubPublishWithName: @"other" remote: @"origin" private: NO];
  waitForWorkflowGit (git);
  testAssert (
      [[NSString stringWithContentsOfFile: log
                                 encoding: NSUTF8StringEncoding
                                    error: NULL] length]
          == length,
      @"An existing remote stops repository creation without overwriting it");
  [git beginGitHubPublishWithName: @"public-example"
                           remote: @"github"
                          private: NO];
  waitForWorkflowGit (git);
  record = [NSString stringWithContentsOfFile: log
                                     encoding: NSUTF8StringEncoding
                                        error: NULL];
  testAssert (
      [record rangeOfString: @"public-example\n--public\n"].location
              != NSNotFound
          && [[git valueForKeyPath: @"_repository._remotes"]
              containsObject: @"github"],
      @"Explicit public sharing adds a new remote and refreshes the panel");
  [git close];
  [git release];
  [window close];
  [window release];
  [project release];
  NSArray *keys = [NSArray arrayWithObjects: @"PATH", @"YCODE_FAKE_GH_LOG",
                                            @"YCODE_FAKE_GH_REMOTE",
                                            @"YCODE_FAKE_GH_FAIL_AUTH", nil];
  NSEnumerator *enumerator = [keys objectEnumerator];
  NSString *key;
  while ((key = [enumerator nextObject]))
    [info setValue: [old objectForKey: key] inEnvironment: key];
  [old release];
#endif
}

void
testGitCommitAndPush (NSString *temporaryDirectory)
{
#ifndef _WIN32
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Commit And Push"];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  workflowGit (root, [NSArray arrayWithObjects: @"init", @"-q", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.name",
                                               @"Ycode Test", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.email",
                                               @"test@example.invalid", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"commit.gpgSign",
                                               @"false", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                               @"/dev/null", nil]);
  NSString *first = [root stringByAppendingPathComponent: @"First File.txt"];
  NSString *deleted = [root stringByAppendingPathComponent: @"Deleted.txt"];
  [@"original\n" writeToFile: first
                  atomically: YES
                    encoding: NSUTF8StringEncoding
                       error: NULL];
  [@"delete me\n" writeToFile: deleted
                   atomically: YES
                     encoding: NSUTF8StringEncoding
                        error: NULL];
  [@"ignored.txt\n"
      writeToFile: [root stringByAppendingPathComponent: @".gitignore"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project
      setProjectPath: [root
                         stringByAppendingPathComponent: @"Example.xcodeproj"]];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  [window showWindow: nil];
  YCodeGitController *git =
      [[YCodeGitController alloc] initWithWindowController: window];
  [git show];
  waitForWorkflowGit (git);
  NSTextField *message = [git valueForKey: @"_message"];
  [message selectText: nil];
  [[message currentEditor] insertText: @"Initial all-files commit"];
  [[message currentEditor] insertNewline: nil];
  testAssert ([git isBusy] && [message currentEditor] == nil,
              @"Return starts the commit without reselecting the subject");
  waitForWorkflowGit (git);
  testAssert (
      [[git valueForKeyPath: @"_repository._entries"] count] == 0
          && ![[message stringValue] length],
      @"Commit includes untracked files without manual staging, including an unborn branch");
  [@"staged version\n" writeToFile: first
                        atomically: YES
                          encoding: NSUTF8StringEncoding
                             error: NULL];
  workflowGit (
      root, [NSArray arrayWithObjects: @"add", @"--", @"First File.txt", nil]);
  [[window editorController] openFile: first];
  YCodeEditorDocument *editorDocument =
      [[window editorController] documentForFilePath: first];
  [editorDocument setContent: @"latest unsaved version\n"];
  [editorDocument setModified: YES];
  [manager removeItemAtPath: deleted error: NULL];
  [@"new\n" writeToFile: [root stringByAppendingPathComponent: @"New.txt"]
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  [@"ignored\n"
      writeToFile: [root stringByAppendingPathComponent: @"ignored.txt"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [message selectText: nil];
  [[message currentEditor] insertText: @"All changes $(literal)"];
  NSEnumerator *buttons = [[git valueForKey: @"_buttons"] objectEnumerator];
  NSButton *button;
  while ((button = [buttons nextObject]))
    if (sel_isEqual ([button action], @selector (commit:)))
      break;
  [button performClick: nil];
  testAssert (button != nil && [message currentEditor] == nil,
              @"Commit All Changes ends subject editing before refreshing");
  waitForWorkflowGit (git);
  testAssert (
      [workflowGit (
          root,
          [NSArray arrayWithObjects: @"show", @"HEAD:First File.txt", nil])
          isEqual: @"latest unsaved version\n"]
          && ![editorDocument isModified],
      @"Commit saves editor contents and replaces an older staged version");
  NSString *files = workflowGit (
      root,
      [NSArray arrayWithObjects: @"ls-tree", @"--name-only", @"HEAD", nil]);
  testAssert (
      [files rangeOfString: @"New.txt"].location != NSNotFound &&
          [files rangeOfString: @"Deleted.txt"].location == NSNotFound &&
          [files rangeOfString: @"ignored.txt"].location == NSNotFound &&
          [[git valueForKeyPath: @"_repository._entries"] count] == 0,
      @"Commit includes additions and deletions but respects ignored files");
  [git push: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[[git valueForKey: @"_status"] stringValue] rangeOfString: @"failed"]
              .location
          != NSNotFound,
      @"Push without a remote reports failure");
  NSString *remote = [temporaryDirectory
      stringByAppendingPathComponent: @"Remote With Spaces.git"];
  workflowGit (root,
               [NSArray arrayWithObjects: @"init", @"--bare", remote, nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"remote", @"add", @"origin",
                                               remote, nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"config", @"push.default",
                                               @"current", nil]);
  [git refresh: nil];
  waitForWorkflowGit (git);
  [git push: nil];
  waitForWorkflowGit (git);
  NSString *branch = [YCodeGitController branchForDirectory: root];
  testAssert (
      [workflowGit (remote,
                    [NSArray arrayWithObjects: @"rev-parse", branch, nil])
          isEqual: workflowGit (root, [NSArray arrayWithObjects: @"rev-parse",
                                                               @"HEAD", nil])],
      @"Push publishes the committed branch to a local bare remote");
  [message setStringValue: @"Retain failed message"];
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert (
      [[message stringValue] isEqual: @"Retain failed message"] &&
          [[[git valueForKey: @"_status"] stringValue] rangeOfString: @"failed"]
                  .location
              != NSNotFound,
      @"Failed commit retains its message and reports the Git error");
  [@"changed\n" writeToFile: [root stringByAppendingPathComponent: @"New.txt"]
                 atomically: YES
                   encoding: NSUTF8StringEncoding
                      error: NULL];
  NSString *head = workflowGit (
      root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil]);
  NSString *lock = [root stringByAppendingPathComponent: @".git/index.lock"];
  [@"locked" writeToFile: lock
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert ([workflowGit (
                  root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD", nil])
                  isEqual: head]
                  && [[[git valueForKey: @"_status"] stringValue]
                         rangeOfString: @"stage all for commit failed"]
                             .location
                         != NSNotFound,
              @"Failed staging does not proceed to commit");
  [manager removeItemAtPath: lock error: NULL];
  /* Build an unmerged index without invoking an interactive merge driver. */
  [@"conflicting version\n" writeToFile: first
                             atomically: YES
                               encoding: NSUTF8StringEncoding
                                  error: NULL];
  workflowGit (
      root, [NSArray arrayWithObjects: @"add", @"--", @"First File.txt", nil]);
  NSString *tree = [workflowGit (root, [NSArray arrayWithObject: @"write-tree"])
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  workflowGit (
      root, [NSArray arrayWithObjects: @"read-tree", @"--reset", @"HEAD", nil]);
  workflowGit (root, [NSArray arrayWithObjects: @"read-tree", @"-i", @"-m",
                                               @"HEAD^", @"HEAD", tree, nil]);
  [git commit: nil];
  waitForWorkflowGit (git);
  testAssert (
      [workflowGit (root, [NSArray arrayWithObjects: @"ls-files", @"-u", nil])
          length]
              > 0
          && [[[git valueForKey: @"_status"] stringValue]
                 rangeOfString: @"Resolve conflicts"]
                     .location
                 != NSNotFound
          &&
          [workflowGit (root, [NSArray arrayWithObjects: @"rev-parse", @"HEAD",
                                                        nil]) isEqual: head],
      @"Commit refuses unresolved conflicts without silently staging their resolution");
  workflowGit (root,
               [NSArray arrayWithObjects: @"reset", @"--mixed", @"HEAD", nil]);
  [message setStringValue: @"Commit before rejected push"];
  [git commit: nil];
  waitForWorkflowGit (git);
  NSString *remoteHead = workflowGit (
      remote, [NSArray arrayWithObjects: @"rev-parse", branch, nil]);
  NSString *hooks = [remote stringByAppendingPathComponent: @"hooks"];
  workflowGit (remote, [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                                 hooks, nil]);
  NSString *hook = [hooks stringByAppendingPathComponent: @"pre-receive"];
  [@"#!/bin/sh\necho rejected-by-test >&2\nexit 1\n"
      writeToFile: hook
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [manager
      setAttributes: [NSDictionary
                        dictionaryWithObject: [NSNumber
                                                 numberWithUnsignedLong: 0755]
                                      forKey: NSFilePosixPermissions]
       ofItemAtPath: hook
              error: NULL];
  [git push: nil];
  waitForWorkflowGit (git);
  testAssert (
      [workflowGit (remote, [NSArray arrayWithObjects: @"rev-parse", branch,
                                                      nil]) isEqual: remoteHead]
          &&
          [[[git valueForKey: @"_status"] stringValue] rangeOfString: @"failed"]
                  .location
              != NSNotFound
          && [[[git valueForKey: @"_details"] string]
                 rangeOfString: @"rejected-by-test"]
                     .location
                 != NSNotFound,
      @"Rejected push preserves remote history and displays the server error");
  [git close];
  [git release];
  [window close];
  [window release];
  [project release];
#endif
}

void
testProjectWorkflows (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [temporaryDirectory
      stringByAppendingPathComponent: @"Project Workflows With Spaces"];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *first = [root stringByAppendingPathComponent: @"First File.txt"];
  NSString *second = [root stringByAppendingPathComponent: @"Second.txt"];
  [@"needle NEEDLE\r\n" writeToFile: first
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: NULL];
  [@"needle second\n" writeToFile: second
                       atomically: YES
                         encoding: NSUTF8StringEncoding
                            error: NULL];
  YCodeProject *document = [YCodeProject new];
  PBXProject *project = AUTORELEASE ([PBXProject new]);
  PBXGroup *group = AUTORELEASE ([PBXGroup new]);
  [group setSourceTree: @"<group>"];
  [project setMainGroup: group];
  [document setProject: project];
  [document
      setProjectPath: [root
                         stringByAppendingPathComponent: @"Example.xcodeproj"]];
  [document addFilesToProject: [NSArray arrayWithObjects: first, second, nil]];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: document];
  [window showWindow: nil];
  [window replaceInProject: nil];
  YCodeProjectReplace *replace = [window valueForKey: @"_projectReplace"];
  /* Programmatic field setup must not claim the shared X selection. */
  [[replace valueForKey: @"_panel"] makeFirstResponder: nil];
  NSTextField *find = [replace valueForKey: @"_find"];
  NSTextField *replacement = [replace valueForKey: @"_replacement"];
  [find setStringValue: @"needle"];
  [replacement setStringValue: @"thread"];
  [replace preview: nil];
  NSArray *changes = [replace valueForKey: @"_changes"];
  testAssert (
      [changes count] == 2 &&
          [[[changes objectAtIndex: 0] objectForKey: @"count"] intValue] == 2,
      @"Project replacement previews case-insensitive matches across files");
  captureWorkflowPanel (replace, @"replace-preview.png");
  testAssert (
      [[NSString stringWithContentsOfFile: first
                                 encoding: NSUTF8StringEncoding
                                    error: NULL] isEqual: @"needle NEEDLE\r\n"],
      @"Preview leaves disk contents untouched");
  /* A disk edit after preview must prevent changes to every selected file. */
  [@"changed needle\n" writeToFile: second
                        atomically: YES
                          encoding: NSUTF8StringEncoding
                             error: NULL];
  [replace apply: nil];
  YCodeEditorController *editor = [window editorController];
  testAssert (![[editor documentForFilePath: first] isModified],
              @"Stale project replacement applies no earlier file edits");
  [editor openFile: first];
  YCodeEditorDocument *firstDocument = [editor documentForFilePath: first];
  [firstDocument setContent: @"unsaved needle NEEDLE\r\n"];
  [replace preview: nil];
  changes = [replace valueForKey: @"_changes"];
  if ([changes count] == 2)
    [[changes objectAtIndex: 1] setObject: [NSNumber numberWithBool: NO]
                                  forKey: @"include"];
  [replace apply: nil];
  testAssert ([[firstDocument content] isEqual: @"unsaved thread thread\r\n"] &&
                  [firstDocument isModified],
              @"Project replacement uses unsaved text and preserves CRLF");
  testAssert ([editor documentForFilePath: second] == nil &&
                  [[NSString stringWithContentsOfFile: second
                                             encoding: NSUTF8StringEncoding
                                                error: NULL]
                      isEqual: @"changed needle\n"],
              @"Excluded replacement files stay unopened and unchanged");
  [[[firstDocument textView] undoManager] undo];
  testAssert ([[firstDocument content] isEqual: @"unsaved needle NEEDLE\r\n"],
              @"Project replacement can be undone per file");
  [(NSButton *)[replace valueForKey: @"_caseSensitive"] setState: NSOnState];
  [replacement setStringValue: @""];
  [replace preview: nil];
  [replace apply: nil];
  testAssert ([[firstDocument content] isEqual: @"unsaved  NEEDLE\r\n"],
              @"Case-sensitive project replacement supports deletion");
  [editor saveAllFiles];
  [replace close];

#ifndef _WIN32
  BOOL hasGit = NO;
  NSEnumerator *gitPaths =
      [[[[[NSProcessInfo processInfo] environment] objectForKey: @"PATH"]
          componentsSeparatedByString: @":"] objectEnumerator];
  NSString *gitPath;
  while ((gitPath = [gitPaths nextObject]) != nil)
    if ([manager
            isExecutableFileAtPath: [gitPath
                                       stringByAppendingPathComponent: @"git"]])
      hasGit = YES;
  if (hasGit)
    {
      workflowGit (root, [NSArray arrayWithObjects: @"init", @"-q", nil]);
      workflowGit (root, [NSArray arrayWithObjects: @"config", @"user.name",
                                                   @"Ycode Test", nil]);
      workflowGit (
          root, [NSArray arrayWithObjects: @"config", @"user.email",
                                          @"ycode-test@example.invalid", nil]);
      workflowGit (root,
                   [NSArray arrayWithObjects: @"config", @"commit.gpgSign",
                                             @"false", nil]);
      workflowGit (root,
                   [NSArray arrayWithObjects: @"config", @"core.hooksPath",
                                             @"/dev/null", nil]);
      [window showSourceControl: nil];
      YCodeGitController *git = [window valueForKey: @"_gitController"];
      waitForWorkflowGit (git);
      NSArray *entries = [git valueForKeyPath: @"_repository._entries"];
      testAssert (
          [entries count] == 2,
          @"Git panel discovers repository status in a path with spaces");
      NSTableView *table = [git valueForKey: @"_table"];
      [table selectAll: nil];
      [git stage: nil];
      waitForWorkflowGit (git);
      entries = [git valueForKeyPath: @"_repository._entries"];
      testAssert ([entries count] == 2 &&
                      [[[entries objectAtIndex: 0] objectForKey: @"status"]
                          isEqual: @"A "],
                  @"Git panel stages selected untracked files");
      [table selectAll: nil];
      answerCloseAlert (NSAlertSecondButtonReturn);
      [git revert: nil];
      waitForWorkflowGit (git);
      testAssert (
          [manager fileExistsAtPath: first] && [manager fileExistsAtPath: second]
              && [[[git valueForKey: @"_status"] stringValue]
                     rangeOfString: @"failed"]
                         .location
                     != NSNotFound,
          @"Revert before the first commit reports Git's error and preserves staged new files");
      [table selectAll: nil];
      [git unstage: nil];
      waitForWorkflowGit (git);
      entries = [git valueForKeyPath: @"_repository._entries"];
      testAssert (
          [entries count] == 2 &&
              [[[entries objectAtIndex: 0] objectForKey: @"status"]
                  isEqual: @"??"],
          @"Unstage works before the first commit without deleting files");
      [table selectAll: nil];
      [git stage: nil];
      waitForWorkflowGit (git);
      [git stagedDiff: nil];
      waitForWorkflowGit (git);
      testAssert ([[[git valueForKey: @"_details"] string]
                      rangeOfString: @"First File.txt"]
                          .location
                      != NSNotFound,
                  @"Staged diff displays repository changes");
      captureWorkflowPanel (git, @"git-review.png");
      [[git valueForKey: @"_message"]
          setStringValue:
              @"Test commit with $(literal) and quotes ' untouched"];
      [git commit: nil];
      waitForWorkflowGit (git);
      testAssert ([[git valueForKeyPath: @"_repository._entries"] count] == 0,
                  @"Git panel commits staged changes and refreshes status");
      [git history: nil];
      waitForWorkflowGit (git);
      testAssert (
          [[[git valueForKey: @"_details"] string] rangeOfString: @"$(literal)"]
                  .location
              != NSNotFound,
          @"History shows the exact commit message without shell interpretation");
      YCodeEditorDocument *secondDocument =
          [editor documentForFilePath: second];
      NSString *savedSecond = [[secondDocument content] copy];
      [secondDocument setContent: @"unsaved editor change\n"];
      [secondDocument setModified: YES];
      [@"saved disk change\n" writeToFile: second
                               atomically: YES
                                 encoding: NSUTF8StringEncoding
                                    error: NULL];
      [git refresh: nil];
      waitForWorkflowGit (git);
      [table selectAll: nil];
      [git stage: nil];
      waitForWorkflowGit (git);
      testAssert ([[[git valueForKey: @"_status"] stringValue]
                      rangeOfString: @"Save the selected files"]
                          .location
                      != NSNotFound,
                  @"Staging refuses files with unsaved editor changes");
      testAssert (
          ![workflowGit (root, [NSArray arrayWithObjects: @"diff", @"--cached",
                                                         @"--name-only", nil])
              length],
          @"Refused staging leaves the index unchanged");
      [savedSecond writeToFile: second
                    atomically: YES
                      encoding: NSUTF8StringEncoding
                         error: NULL];
      [secondDocument setModified: NO];
      [secondDocument reloadFromFile];
      [savedSecond release];
      /* Leading dashes, literal glob characters and newlines must survive status
     parsing and be passed to Git as literal path arguments. */
      NSString *odd = @"-file [literal]*\nname.txt";
      NSString *oddPath = [root stringByAppendingPathComponent: odd];
      [@"odd contents\n" writeToFile: oddPath
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
      [git refresh: nil];
      waitForWorkflowGit (git);
      entries = [git valueForKeyPath: @"_repository._entries"];
      testAssert (
          [entries count] == 1 &&
              [[[entries objectAtIndex: 0] objectForKey: @"path"] isEqual: odd],
          @"Porcelain parsing preserves newlines, spaces, glob characters and leading dashes");
      [table selectAll: nil];
      [git stage: nil];
      waitForWorkflowGit (git);
      [table selectAll: nil];
      [git unstage: nil];
      waitForWorkflowGit (git);
      testAssert (
          [[[git valueForKeyPath: @"_repository._entries"] objectAtIndex: 0]
              objectForKey: @"status"]
                  != nil
              && [manager fileExistsAtPath: oddPath],
          @"Stage and unstage literal filenames preserve the worktree");
      NSString *originalFirst = workflowGit (
          root,
          [NSArray arrayWithObjects: @"show", @"HEAD:First File.txt", nil]);
      NSString *originalSecond = workflowGit (
          root, [NSArray arrayWithObjects: @"show", @"HEAD:Second.txt", nil]);
      [@"staged edit\n" writeToFile: first
                         atomically: YES
                           encoding: NSUTF8StringEncoding
                              error: NULL];
      workflowGit (root, [NSArray arrayWithObjects: @"add", @"--",
                                                   @"First File.txt", nil]);
      [@"unstaged edit\n" writeToFile: first
                           atomically: YES
                             encoding: NSUTF8StringEncoding
                                error: NULL];
      workflowGit (
          root, [NSArray arrayWithObjects: @"rm", @"--", @"Second.txt", nil]);
      [firstDocument loadFromFile];
      [git refresh: nil];
      waitForWorkflowGit (git);
      selectWorkflowGitPaths (
          git, [NSArray arrayWithObjects: @"First File.txt", odd, nil]);
      [git revert: nil];
      testAssert (
          ![git isBusy] &&
              [[[git valueForKey: @"_status"] stringValue]
                  rangeOfString: @"Untracked files"]
                      .location
                  != NSNotFound,
          @"Revert refuses mixed tracked and untracked selections without touching files");
      selectWorkflowGitPaths (git,
                              [NSArray arrayWithObject: @"First File.txt"]);
      [firstDocument setContent: @"unsaved buffer edit\n"];
      [firstDocument setModified: YES];
      [git revert: nil];
      testAssert (
          ![git isBusy] &&
              [[[git valueForKey: @"_status"] stringValue]
                  rangeOfString: @"unsaved edits"]
                      .location
                  != NSNotFound,
          @"Revert protects unsaved editor changes before showing confirmation");
      [firstDocument setContent: @"unstaged edit\n"];
      [firstDocument setModified: NO];
      answerCloseAlert (NSAlertFirstButtonReturn);
      [git revert: nil];
      testAssert (
          [[NSString stringWithContentsOfFile: first
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"unstaged edit\n"]
              &&
              [workflowGit (
                  root, [NSArray arrayWithObjects: @"diff", @"--cached",
                                                  @"--name-only", nil]) length]
                  > 0,
          @"Cancelling Revert preserves both working files and staged changes");
      answerCloseAlert (NSAlertSecondButtonReturn);
      [git revert: nil];
      waitForWorkflowGit (git);
      testAssert (
          [[NSString stringWithContentsOfFile: first
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: originalFirst]
              && [[firstDocument content] isEqual: originalFirst],
          @"Revert restores HEAD and refreshes the selected open editor");
      testAssert (
          ![manager fileExistsAtPath: second] &&
              [manager fileExistsAtPath: oddPath],
          @"Single-file Revert preserves unselected staged deletions and untracked files");
      [@"another edit\n" writeToFile: first
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
      [git refresh: nil];
      waitForWorkflowGit (git);
      selectWorkflowGitPaths (
          git,
          [NSArray arrayWithObjects: @"First File.txt", @"Second.txt", nil]);
      answerCloseAlert (NSAlertSecondButtonReturn);
      [git revert: nil];
      waitForWorkflowGit (git);
      testAssert (
          [[NSString stringWithContentsOfFile: first
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: originalFirst]
              &&
              [[NSString stringWithContentsOfFile: second
                                         encoding: NSUTF8StringEncoding
                                            error: NULL] isEqual: originalSecond]
              && ![workflowGit (root,
                                [NSArray arrayWithObjects: @"diff", @"--cached",
                                                          @"--name-only", nil])
                  length],
          @"Multi-file Revert restores modified and deleted files and clears their staged changes");
      /* A staged new path is tracked in the index, but absent from HEAD. */
      [git refresh: nil];
      waitForWorkflowGit (git);
      selectWorkflowGitPaths (git, [NSArray arrayWithObject: odd]);
      [git stage: nil];
      waitForWorkflowGit (git);
      selectWorkflowGitPaths (git, [NSArray arrayWithObject: odd]);
      answerCloseAlert (NSAlertSecondButtonReturn);
      [git revert: nil];
      waitForWorkflowGit (git);
      testAssert (
          ![manager fileExistsAtPath: oddPath] &&
              [[git valueForKeyPath: @"_repository._entries"] count] == 0,
          @"Confirmed Revert removes staged additions with literal special-character paths absent from HEAD");
      [manager removeItemAtPath: oddPath error: NULL];
      NSString *renamed = @"Renamed File.txt";
      workflowGit (root,
                   [NSArray arrayWithObjects: @"mv", @"--", @"First File.txt",
                                             renamed, nil]);
      [git refresh: nil];
      waitForWorkflowGit (git);
      entries = [git valueForKeyPath: @"_repository._entries"];
      testAssert ([entries count] == 1 &&
                      [[[entries objectAtIndex: 0] objectForKey: @"original"]
                          isEqual: @"First File.txt"]
                      && [[[entries objectAtIndex: 0] objectForKey: @"path"]
                          isEqual: renamed],
                  @"Git rename status preserves both paths");
      [table selectAll: nil];
      [git unstage: nil];
      waitForWorkflowGit (git);
      NSString *staged
          = workflowGit (root, [NSArray arrayWithObjects: @"diff", @"--cached",
                                                         @"--name-only", nil]);
      testAssert (![staged length],
                  @"Unstaging a rename handles both source and destination");
      workflowGit (root,
                   [NSArray arrayWithObjects: @"add", @"-A", @"--",
                                             @"First File.txt", renamed, nil]);
      [git refresh: nil];
      waitForWorkflowGit (git);
      selectWorkflowGitPaths (git, [NSArray arrayWithObject: renamed]);
      answerCloseAlert (NSAlertSecondButtonReturn);
      [git revert: nil];
      waitForWorkflowGit (git);
      testAssert (
          [manager fileExistsAtPath: first]
              && ![manager
                  fileExistsAtPath: [root
                                       stringByAppendingPathComponent: renamed]]
              && [[git valueForKeyPath: @"_repository._entries"] count] == 0,
          @"Revert restores both paths of a staged rename");
      /* A copy's source is not part of the selected change. Reverting the copy
         must never discard independent changes in that source file. */
      NSArray *copyEntries = [NSArray
          arrayWithObject: [NSDictionary
                              dictionaryWithObjectsAndKeys: @"C ", @"status",
                                                           @"Copy.txt",
                                                           @"path",
                                                           @"First File.txt",
                                                           @"original", nil]];
      [git setValue: copyEntries forKeyPath: @"_repository._entries"];
      [table reloadData];
      [table selectAll: nil];
      testAssert (
          [[git performSelector: @selector (selectedPaths)]
              isEqual: [NSArray arrayWithObject: @"Copy.txt"]],
          @"Selecting a copy excludes its independently editable source path");
      [git refresh: nil];
      waitForWorkflowGit (git);
      NSString *zero = [NSString stringWithFormat: @"%C", (unichar)0];
      NSData *conflict =
          [[NSString stringWithFormat: @"UU conflict.txt%@", zero]
              dataUsingEncoding: NSUTF8StringEncoding];
      testAssert ([[[[YCodeGitController entriesFromStatusData: conflict]
                      objectAtIndex: 0] objectForKey: @"status"] isEqual: @"UU"],
                  @"Git status retains unmerged conflict markers");
      testAssert (
          [YCodeGitController
              entriesFromStatusData:
                  [@" M unterminated" dataUsingEncoding: NSUTF8StringEncoding]]
              == nil,
          @"Truncated porcelain status is rejected");
      [git close];
    }
  else
    NSLog (@"SKIP: Git workflow integration (git is not installed)");
#endif
  NSEnumerator *documents = [[editor openDocuments] objectEnumerator];
  YCodeEditorDocument *source;
  while ((source = [documents nextObject]) != nil)
    [source setModified: NO];
  [[window window] close];
  [window release];
  [document release];
}
