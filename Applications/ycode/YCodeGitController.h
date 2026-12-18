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

#ifndef YCODE_GIT_CONTROLLER_H
#define YCODE_GIT_CONTROLLER_H
#import <AppKit/AppKit.h>
@class YCodeWindowController;
@class YCodeTerminalView;

/** Git status, review, staging, repository-wide commits and pushing. */
@interface YCodeGitController
    : NSObject <NSTableViewDataSource, NSTableViewDelegate>
{
  YCodeWindowController *_owner;
  NSPanel *_panel;
  NSTableView *_table;
  NSTextView *_details;
  YCodeTerminalView *_progress;
  NSTextField *_message;
  NSTextField *_status;
  NSTextView *_body;
  NSTextField *_summary;
  NSTextField *_scope;
  NSComboBox *_remote;
  NSTextField *_remoteURL;
  NSComboBox *_branch;
  NSTextField *_upstream;
  NSTableView *_history;
  NSPopUpButton *_historyView;
  NSPopUpButton *_historyScope;
  NSTextField *_historyCount;
  NSArray *_historyRows;
  BOOL _loadingHistory;
  NSArray *_remotes;
  NSString *_branchSummary;
  NSString *_pushURL;
  NSArray *_githubArguments;
  NSString *_githubRemote;
  NSUInteger _historyLimit;
  NSTimer *_timer;
  NSTimeInterval _started;
  NSTimeInterval _cancelTime;
  NSTimeInterval _exitTime;
  int _processID;
  BOOL _timedOut;
  BOOL _streamOutput;
  NSString *_nextOperation;
  NSArray *_nextArguments;
  NSMutableArray *_reviewPaths;
  NSMutableString *_reviewOutput;
  NSPanel *_conflictPanel;
  NSMutableArray *_conflictViews;
  NSTextView *_resolution;
  NSString *_conflictPath;
  NSString *_conflictSnapshot;
  NSUInteger _conflictStage;
  NSMutableArray *_buttons;
  NSArray *_entries;
  NSString *_directory;
  NSString *_root;
  NSString *_operation;
  NSArray *_pendingPaths;
  NSString *_commitMessage;
  NSTask *_task;
  NSPipe *_pipe;
  NSMutableData *_output;
  BOOL _eof;
  BOOL _terminated;
  BOOL _cancelled;
  BOOL _truncated;
  BOOL _closed;
  int _exitStatus;
}

/**
 * Initializes the panel for its non-retained owning project window
 * controller.
 */
- (id) initWithWindowController: (YCodeWindowController *)owner;

/**
 * Shows the repository panel and starts a status refresh.
 */
- (void) show;

/**
 * Closes the panel, cancels active Git work, and prevents new operations.
 */
- (void) close;

/**
 * Returns whether an operation is already in progress.
 */
- (BOOL) isBusy;

/** Return the current local branch, or nil outside Git or with detached HEAD. */
+ (NSString *) branchForDirectory: (NSString *)directory;

/** Decode NUL-delimited porcelain v1 output, including rename source paths. */
+ (NSArray *) entriesFromStatusData: (NSData *)data;

/**
 * Refreshes repository status, branches, remote URLs, and upstream metadata.
 */
- (IBAction) refresh: (id)sender;

/**
 * Stages the selected paths after checking for unsaved editor contents. Does
 * nothing when no paths are selected.
 */
- (IBAction) stage: (id)sender;

/**
 * Removes the selected changes from the index while preserving working files.
 */
- (IBAction) unstage: (id)sender;

/** Confirm and restore selected tracked paths to HEAD in the index and worktree. */
- (IBAction) revert: (id)sender;

/**
 * Displays unstaged changes, including the contents of untracked files.
 */
- (IBAction) diff: (id)sender;

/**
 * Displays the diff of staged changes against HEAD.
 */
- (IBAction) stagedDiff: (id)sender;

/** Parses commit parents and lays out graphical nodes and connecting paths. */
+ (NSArray *) historyRowsFromOutput: (NSString *)output;

/** Switches between changed files and the commit graph. */
- (IBAction) historyViewChanged: (id)sender;

/** Validates and saves the commit limit entered in the History view. */
- (IBAction) historyCountChanged: (id)sender;

/** Reloads history for the current branch or all branches. */
- (IBAction) historyScopeChanged: (id)sender;

/**
 * Loads recent commit history for the repository.
 */
- (IBAction) history: (id)sender;

/** Save repository editors, stage all non-ignored changes, and commit. */
- (IBAction) commit: (id)sender;

/**
 * Creates a GitHub repository and uploads committed history using gh.
 * Offers Git initialization for projects that do not yet have a repository.
 */
- (IBAction) shareOnGitHub: (id)sender;

/** Publish HEAD to the selected remote branch and establish its upstream. */
- (IBAction) push: (id)sender;

/**
 * Opens the selected repository file in an editor, or opens conflict review
 * for an unmerged path.
 */
- (IBAction) openFile: (id)sender;

/**
 * Requests cancellation of the current Git operation and its child processes.
 */
- (IBAction) cancel: (id)sender;

/**
 * Fetches the selected remote with streamed progress output.
 */
- (IBAction) fetch: (id)sender;

/** Update from the selected remote branch only when a fast-forward is possible. */
- (IBAction) pull: (id)sender;

/**
 * Adds or updates the named remote using the URL entered in the panel.
 */
- (IBAction) saveRemote: (id)sender;

/**
 * Refreshes the URL and upstream summary for the selected remote.
 */
- (IBAction) remoteChanged: (id)sender;

/**
 * Sets the current branch's upstream to the selected remote branch.
 */
- (IBAction) setUpstream: (id)sender;

/**
 * Validates and creates the named local branch.
 */
- (IBAction) createBranch: (id)sender;

/**
 * Switches to the selected local branch after checking for unsaved or
 * uncommitted changes.
 */
- (IBAction) switchBranch: (id)sender;

/**
 * Selects conflicted paths in the repository status table.
 */
- (IBAction) conflicts: (id)sender;

/**
 * Opens the selected conflict's base, ours, and theirs versions with an
 * editable resolution.
 */
- (IBAction) reviewConflict: (id)sender;

/**
 * Applies the reviewed resolution to the editor as an undoable, unsaved
 * change.
 */
- (IBAction) applyResolution: (id)sender;

/**
 * Displays the selected commit's metadata and patch.
 */
- (IBAction) showCommit: (id)sender;

/**
 * Increases the history limit and reloads the commit list.
 */
- (IBAction) moreHistory: (id)sender;
@end
#endif
