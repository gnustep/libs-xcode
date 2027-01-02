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

#ifndef _YCodeGitHubController_h_
#define _YCodeGitHubController_h_

#import "YCodeGitController.h"

@interface YCodeGitHubController : NSObject
{
  YCodeGitController *_owner; /* Non-retained back reference. */
  NSArray *_githubArguments;
  NSString *_githubRemote;
}

- (id) initWithOwner: (YCodeGitController *)owner;
- (BOOL) beginGitHubPublishWithName: (NSString *)name
                            remote: (NSString *)remote
                           private: (BOOL)isPrivate;
- (BOOL) confirmPushTo: (NSString *)url branch: (NSString *)branch;
- (void) showCreateDialog;
- (void) finishGitHubDialog: (id)sender;
- (IBAction) shareOnGitHub: (id)sender;
- (NSArray *) arguments;
- (NSString *) remote;
@end
#endif
