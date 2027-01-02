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

#import "YCodeGitHubController.h"
#import "YCodeGitControllerPrivate.h"

@implementation YCodeGitHubController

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
  [_githubArguments release];
  [_githubRemote release];
  [super dealloc];
}

- (BOOL) beginGitHubPublishWithName: (NSString *)name
                            remote: (NSString *)remote
                           private: (BOOL)isPrivate
{
  if ([_owner isBusy] || [_owner closed] || ![_owner root])
    return NO;
  NSCharacterSet *invalid = [[NSCharacterSet
      characterSetWithCharactersInString:
          @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_."]
      invertedSet];
  NSArray *parts = [name componentsSeparatedByString: @"/"];
  BOOL valid = [parts count] >= 1 && [parts count] <= 2;
  NSEnumerator *enumerator = [parts objectEnumerator];
  NSString *part;
  while ((part = [enumerator nextObject]))
    if (![part length] || [part hasPrefix: @"-"] || [part isEqual: @"."] ||
        [part isEqual: @".."] ||
        [part rangeOfCharacterFromSet: invalid].location != NSNotFound)
      valid = NO;
  if (!valid || ![remote length] || [remote hasPrefix: @"-"] ||
      [remote isEqual: @"."] || [remote isEqual: @".."] ||
      [remote rangeOfCharacterFromSet: invalid].location != NSNotFound)
    {
      [[_owner status]
          setStringValue:
              @"Enter repository or owner/repository and a remote name using letters, numbers, dots, underscores or hyphens."];
      return NO;
    }
  if (![[YCodeGitController branchForDirectory: [_owner root]] length])
    {
      [[_owner status]
          setStringValue:
              @"Switch to a local branch before sharing on GitHub."];
      return NO;
    }
  ASSIGN (_githubRemote, remote);
  ASSIGN (_githubArguments,
          ([NSArray arrayWithObjects: @"repo", @"create", name,
                                     isPrivate ? @"--private" : @"--public",
                                     @"--source", [_owner root], @"--remote",
                                     remote, @"--push", nil]));
  [_owner runArguments: [NSArray arrayWithObjects: @"rev-parse", @"--verify",
                                                 @"HEAD", nil]
             operation: @"github HEAD"];
  return YES;
}

- (void) finishGitHubDialog: (id)sender
{
  [NSApp stopModalWithCode: [sender tag]];
}

- (IBAction) shareOnGitHub: (id)sender
{
  if ([_owner isBusy] || [_owner closed] || ![[_owner directory] length])
    return;
  if (![_owner root])
    {
      NSAlert *alert = AUTORELEASE ([NSAlert new]);
      [alert setMessageText: @"Initialize Git for this project?"];
      [alert
          setInformativeText:
              [NSString
                  stringWithFormat:
                      @"Create a local Git repository in %@. Review files and .gitignore before committing. You will confirm the upload separately.",
                      [_owner directory]]];
      [alert addButtonWithTitle: @"Cancel"];
      [alert addButtonWithTitle: @"Initialize Git"];
      if ([alert runModal] == NSAlertSecondButtonReturn)
        [_owner runArguments: [NSArray arrayWithObject: @"init"]
                   operation: @"initialize for sharing"];
      return;
    }
  [_owner runArguments: [NSArray arrayWithObjects: @"status", @"--porcelain=v1",
                                                 @"-z",
                                                 @"--untracked-files=all", nil]
             operation: @"share status"];
}

- (BOOL) confirmPushTo: (NSString *)url branch: (NSString *)branch
{
  NSString *lower = [url lowercaseString];
  if (![lower hasPrefix: @"git@github.com:"]
      && ![lower hasPrefix: @"https://github.com/"]
      && ![lower hasPrefix: @"ssh://git@github.com/"])
    {
      [self showCreateDialog];
      return NO;
    }
  NSAlert *alert = AUTORELEASE ([NSAlert new]);
  [alert setMessageText: @"Push to the selected GitHub repository?"];
  [alert
      setInformativeText:
          [NSString
              stringWithFormat: @"Upload committed history to %@ on branch %@.",
                               url, branch]];
  [alert addButtonWithTitle: @"Cancel"];
  [alert addButtonWithTitle: @"Push"];
  [alert addButtonWithTitle: @"Create Another…"];
  NSInteger result = [alert runModal];
  if (result == NSAlertThirdButtonReturn)
    [self showCreateDialog];
  return result == NSAlertSecondButtonReturn;
}

- (void) showCreateDialog
{
  NSPanel *dialog = AUTORELEASE ([[NSPanel alloc]
      initWithContentRect: NSMakeRect (0, 0, 520, 330)
                styleMask: NSTitledWindowMask
                  backing: NSBackingStoreBuffered
                    defer: NO]);
  [dialog setReleasedWhenClosed: NO];
  [dialog setTitle: @"Create repository on GitHub"];
  NSView *content = [dialog contentView];
  YCGitLabel (
      content, NSMakeRect (20, 236, 480, 78),
      [NSString
          stringWithFormat:
              @"Upload committed history from %@ to github.com using your gh account. Save and commit changes first. Use owner/name for an organization. Existing remotes are preserved.",
              [_owner root]]);
  NSView *view = AUTORELEASE (
      [[NSView alloc] initWithFrame: NSMakeRect (20, 70, 480, 148)]);
  YCGitLabel (view, NSMakeRect (0, 116, 160, 24), @"Repository name");
  NSTextField *name = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (165, 116, 270, 24)]);
  [name setStringValue: [[[_owner root] lastPathComponent]
                           stringByReplacingOccurrencesOfString: @" "
                                                     withString: @"-"]];
  [view addSubview: name];
  YCGitLabel (view, NSMakeRect (0, 78, 160, 24), @"New remote name");
  NSTextField *remote = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (165, 78, 270, 24)]);
  [remote setStringValue: [[_owner remotes] containsObject: @"origin"]
                             ? @"github"
                             : @"origin"];
  [view addSubview: remote];
  YCGitLabel (view, NSMakeRect (0, 40, 160, 24), @"Visibility");
  NSPopUpButton *visibility = AUTORELEASE ([[NSPopUpButton alloc]
      initWithFrame: NSMakeRect (165, 40, 270, 26)
          pullsDown: NO]);
  [visibility addItemsWithTitles: [NSArray arrayWithObjects: @"Private",
                                                           @"Public", nil]];
  [view addSubview: visibility];
  YCGitLabel (view, NSMakeRect (0, 0, 440, 28),
              @"Requires GitHub CLI: gh auth login --hostname github.com");
  [content addSubview: view];
  NSUInteger i;
  for (i = 0; i < 2; i++)
    {
      NSButton *button = AUTORELEASE ([[NSButton alloc]
          initWithFrame: NSMakeRect (180 + i * 160, 20, 150, 32)]);
      [button setTitle: i ? @"Create and Upload" : @"Cancel"];
      [button setBezelStyle: NSRoundedBezelStyle];
      [button setTag: i];
      [button setTarget: self];
      [button setAction: @selector (finishGitHubDialog:)];
      [content addSubview: button];
    }
  [dialog setInitialFirstResponder: visibility];
  [dialog center];
  NSInteger result = [NSApp runModalForWindow: dialog];
  [dialog orderOut: nil];
  if (result == 1)
    [self beginGitHubPublishWithName: [name stringValue]
                              remote: [remote stringValue]
                             private: [visibility indexOfSelectedItem] == 0];
}

- (NSArray *) arguments
{
  return _githubArguments;
}

- (NSString *) remote
{
  return _githubRemote;
}

@end
