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

#import "YCodeGitConflictController.h"
#import "YCodeGitControllerPrivate.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"

@implementation YCodeGitConflictController

- (id) initWithOwner: (YCodeGitController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (void) dealloc
{
  [_conflictPanel release];
  [_conflictViews release];
  [_resolution release];
  [_conflictPath release];
  [_conflictSnapshot release];
  [super dealloc];
}

- (IBAction) reviewConflict: (id)sender
{
  if ([_owner isBusy] || ![_owner root] || [_owner closed] ||
      [[_owner table] numberOfSelectedRows] != 1)
    return;
  NSInteger row = [[_owner table] selectedRow];
  if (row < 0 || (NSUInteger)row >= [[_owner entries] count])
    return;
  NSDictionary *entry = [[_owner entries] objectAtIndex: row];
  if (!YCGitUnmerged ([entry objectForKey: @"status"]))
    {
      [[_owner status] setStringValue: @"Select a conflicted file first."];
      return;
    }
  NSArray *paths = [NSArray arrayWithObject: [entry objectForKey: @"path"]];
  if (![_owner canRevertPaths: paths])
    return;
  ASSIGN (_conflictPath, [entry objectForKey: @"path"]);
  NSString *absolute =
      [[_owner root] stringByAppendingPathComponent: _conflictPath];
  NSDictionary *attributes =
      [[NSFileManager defaultManager] attributesOfItemAtPath: absolute
                                                       error: NULL];
  NSString *text =
      [[attributes objectForKey: NSFileSize] unsignedLongLongValue]
              <= 8 * 1024 * 1024
          ? [NSString stringWithContentsOfFile: absolute
                                      encoding: NSUTF8StringEncoding
                                         error: NULL]
          : nil;
  if (text &&
      [text rangeOfString: [NSString stringWithFormat: @"%C", (unichar)0]]
              .location
          != NSNotFound)
    text = nil;
  ASSIGN (_conflictSnapshot, text);
  if (!_conflictPanel)
    {
      _conflictPanel = [[NSPanel alloc]
          initWithContentRect: NSMakeRect (100, 100, 1050, 700)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_conflictPanel setReleasedWhenClosed: NO];
      NSView *content = [_conflictPanel contentView];
      _conflictViews = [NSMutableArray new];
      NSArray *titles = [NSArray
          arrayWithObjects: @"Base (index stage 1)", @"Ours (index stage 2)",
                           @"Theirs (index stage 3)", nil];
      NSUInteger i;
      for (i = 0; i < 3; i++)
        {
          YCGitLabel (content, NSMakeRect (12 + i * 344, 670, 332, 22),
                      [titles objectAtIndex: i]);
          NSScrollView *scroll = AUTORELEASE ([[NSScrollView alloc]
              initWithFrame: NSMakeRect (12 + i * 344, 380, 332, 284)]);
          [scroll setHasVerticalScroller: YES];
          [scroll setHasHorizontalScroller: YES];
          NSTextView *view = AUTORELEASE (
              [[NSTextView alloc] initWithFrame: [scroll bounds]]);
          [view setEditable: NO];
          [view setFont: [NSFont userFixedPitchFontOfSize: 12]];
          [scroll setDocumentView: view];
          [content addSubview: scroll];
          [_conflictViews addObject: view];
        }
      YCGitLabel (
          content, NSMakeRect (12, 348, 1026, 26),
          @"Resolution — edit below, Apply to Editor, then Save and Stage. Ours/theirs follow Git index stages, including during a rebase.");
      NSScrollView *scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 54, 1026, 286)]);
      [scroll setHasVerticalScroller: YES];
      _resolution = [[NSTextView alloc] initWithFrame: [scroll bounds]];
      [_resolution setRichText: NO];
      [_resolution setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [scroll setDocumentView: _resolution];
      [content addSubview: scroll];
      NSButton *apply = AUTORELEASE (
          [[NSButton alloc] initWithFrame: NSMakeRect (800, 10, 238, 32)]);
      [apply setTitle: @"Apply to Editor"];
      [apply setBezelStyle: NSRoundedBezelStyle];
      [apply setTarget: self];
      [apply setAction: @selector (applyResolution:)];
      [content addSubview: apply];
    }
  [_conflictPanel
      setTitle: [@"Merge — " stringByAppendingString: _conflictPath]];
  [_resolution
      setString:
          text
              ? text
              : @"This is a deleted, binary, or non-UTF-8 file. Inspect the stages and resolve it in the editor or Terminal."];
  [_resolution setEditable: text != nil];
  NSEnumerator *views = [_conflictViews objectEnumerator];
  NSTextView *view;
  while ((view = [views nextObject]))
    [view setString: @"Loading…"];
  _conflictStage = 0;
  [self loadConflictStage];
}

- (void) loadConflictStage
{
  if (_conflictStage >= 3)
    {
      [_conflictPanel makeKeyAndOrderFront: nil];
      [[_owner status]
          setStringValue:
              @"Merge stages loaded. Applying a resolution edits a buffer; save and stage it explicitly."];
      return;
    }
  NSString *object =
      [NSString stringWithFormat: @":%lu:%@", (unsigned long)_conflictStage + 1,
                                 _conflictPath];
  [_owner runArguments: [NSArray arrayWithObjects: @"show", object, nil]
             operation: @"conflict stage"];
}

- (void) receivedConflictStage: (NSString *)output
{
  if ([output rangeOfString: [NSString stringWithFormat: @"%C", (unichar)0]]
          .location
      != NSNotFound)
    output = @"[Binary stage — use an external merge tool]";
  [[_conflictViews objectAtIndex: _conflictStage] setString: output];
  _conflictStage++;
  [self loadConflictStage];
}

- (IBAction) applyResolution: (id)sender
{
  if ([_owner isBusy] || [_owner closed] || !_conflictSnapshot
      || ![_resolution isEditable])
    return;
  NSString *path =
      [[_owner root] stringByAppendingPathComponent: _conflictPath];
  NSString *disk = [NSString stringWithContentsOfFile: path
                                             encoding: NSUTF8StringEncoding
                                                error: NULL];
  if (![disk isEqual: _conflictSnapshot]
      || ![_owner canRevertPaths: [NSArray arrayWithObject: _conflictPath]])
    {
      [[_owner status]
          setStringValue:
              @"The file changed since Merge View opened. Save pending edits and open Merge View again."];
      return;
    }
  YCodeEditorController *editor = [_owner editorController];
  if (![editor openFile: path])
    return;
  YCodeEditorDocument *document = [editor documentForFilePath: path];
  [document checkForExternalChanges];
  NSTextView *view = [document textView];
  if (!view || ![view isEditable] || [document hasExternalChanges]
      || ![[document content] isEqual: _conflictSnapshot])
    {
      [[_owner status]
          setStringValue:
              @"The editor changed or cannot edit this file. Reopen Merge View after resolving it."];
      return;
    }
  NSRange range = NSMakeRange (0, [[view string] length]);
  NSUndoManager *undo = [view undoManager];
  [undo beginUndoGrouping];
  if ([view shouldChangeTextInRange: range
                  replacementString: [_resolution string]])
    {
      [[view textStorage] replaceCharactersInRange: range
                                        withString: [_resolution string]];
      [view didChangeText];
      [undo setActionName: @"Resolve Git Conflict"];
    }
  [undo endUndoGrouping];
  [_conflictPanel orderOut: nil];
  [[_owner status]
      setStringValue:
          @"Resolution applied as an undoable editor change. Save the file, then Stage it to mark the conflict resolved."];
}

- (void) close
{
  [_conflictPanel close];
}

@end
