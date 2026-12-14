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
  NSPopUpButton *_history;
  NSArray *_remotes;
  NSString *_branchSummary;
  NSString *_pushURL;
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

- (id) initWithWindowController: (YCodeWindowController *)owner;
- (void) show;
- (void) close;
- (BOOL) isBusy;
/** Return the current local branch, or nil outside Git or with detached HEAD. */
+ (NSString *) branchForDirectory: (NSString *)directory;
/** Decode porcelain v1 -z, including rename source paths. */
+ (NSArray *) entriesFromStatusData: (NSData *)data;
- (IBAction) refresh: (id)sender;
- (IBAction) stage: (id)sender;
- (IBAction) unstage: (id)sender;
/** Confirm and restore selected tracked paths to HEAD in the index and worktree. */
- (IBAction) revert: (id)sender;
- (IBAction) diff: (id)sender;
- (IBAction) stagedDiff: (id)sender;
- (IBAction) history: (id)sender;
/** Save repository editors, stage all non-ignored changes, and commit. */
- (IBAction) commit: (id)sender;
/** Publish HEAD to the selected remote branch and establish its upstream. */
- (IBAction) push: (id)sender;
- (IBAction) openFile: (id)sender;
- (IBAction) cancel: (id)sender;
- (IBAction) fetch: (id)sender;
/** Update from the selected remote branch only when a fast-forward is possible. */
- (IBAction) pull: (id)sender;
- (IBAction) saveRemote: (id)sender;
- (IBAction) remoteChanged: (id)sender;
- (IBAction) setUpstream: (id)sender;
- (IBAction) createBranch: (id)sender;
- (IBAction) switchBranch: (id)sender;
- (IBAction) conflicts: (id)sender;
- (IBAction) reviewConflict: (id)sender;
- (IBAction) applyResolution: (id)sender;
- (IBAction) showCommit: (id)sender;
- (IBAction) moreHistory: (id)sender;
@end
#endif
