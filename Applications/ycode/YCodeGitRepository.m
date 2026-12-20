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

#import "YCodeGitRepository.h"

@implementation YCodeGitRepository

- (id) initWithDirectory: (NSString *)directory
{
  self = [super init];
  if (self)
    {
      _directory = [directory copy];
      _entries = [NSArray new];
    }
  return self;
}

- (void) dealloc
{
  [_entries release];
  [_directory release];
  [_root release];
  [_remotes release];
  [_branchSummary release];
  [_pushURL release];
  [super dealloc];
}

- (void) updateMetadata: (NSString *)output
{
  NSString *head = @"unknown", *upstream = @"none", *counts = @"no upstream";
  NSEnumerator *lines =
      [[output componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [lines nextObject]))
    {
      if ([line hasPrefix: @"# branch.head "])
        head = [line substringFromIndex: 14];
      if ([line hasPrefix: @"# branch.upstream "])
        upstream = [line substringFromIndex: 18];
      if ([line hasPrefix: @"# branch.ab "])
        counts =
            [NSString stringWithFormat: @"ahead/behind %@ (last fetched state)",
                                       [line substringFromIndex: 12]];
    }
  ASSIGN (_branchSummary,
          ([NSString stringWithFormat: @"Branch: %@   Upstream: %@   %@", head,
                                      upstream, counts]));
}

- (void) updateRemotes: (NSString *)output
{
  NSMutableArray *names = [NSMutableArray array];
  NSEnumerator *lines =
      [[output componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [lines nextObject]))
    if ([line length])
      [names addObject: line];
  ASSIGN (_remotes, names);
}

- (void) setPushURL: (NSString *)output
{
  ASSIGN (_pushURL,
          [output stringByTrimmingCharactersInSet: [NSCharacterSet
                                                      newlineCharacterSet]]);
}

- (void) setRoot: (NSString *)root
{
  ASSIGN (_root, root);
}

- (void) setEntries: (NSArray *)entries
{
  ASSIGN (_entries, entries);
}

- (NSArray *) remotes
{
  return _remotes;
}

- (NSString *) branchSummary
{
  return _branchSummary;
}

- (NSString *) pushURL
{
  return _pushURL;
}

- (NSArray *) entries
{
  return _entries;
}

- (NSString *) directory
{
  return _directory;
}

- (NSString *) root
{
  return _root;
}

+ (NSString *) branchForDirectory: (NSString *)directory
{
  if (![directory length])
    return nil;
  directory = [directory stringByResolvingSymlinksInPath];
  NSFileManager *manager = [NSFileManager defaultManager];
  NSCharacterSet *newlines = [NSCharacterSet newlineCharacterSet];
  while ([directory length])
    {
      NSString *git = [directory stringByAppendingPathComponent: @".git"];
      BOOL isDirectory = NO;
      if ([manager fileExistsAtPath: git isDirectory: &isDirectory])
        {
          if (!isDirectory)
            {
              NSString *link =
                  [NSString stringWithContentsOfFile: git
                                            encoding: NSUTF8StringEncoding
                                               error: NULL];
              if (![link hasPrefix: @"gitdir: "])
                return nil;
              git = [[link substringFromIndex: 8]
                  stringByTrimmingCharactersInSet: newlines];
              if (![git isAbsolutePath])
                git = [directory stringByAppendingPathComponent: git];
            }
          NSString *head =
              [NSString stringWithContentsOfFile:
                            [git stringByAppendingPathComponent: @"HEAD"]
                                        encoding: NSUTF8StringEncoding
                                           error: NULL];
          NSString *prefix = @"ref: refs/heads/";
          if (![head hasPrefix: prefix])
            return nil;
          NSString *branch = [[head substringFromIndex: [prefix length]]
              stringByTrimmingCharactersInSet: newlines];
          return [branch length] ? branch : nil;
        }
      NSString *parent = [directory stringByDeletingLastPathComponent];
      if ([parent isEqual: directory])
        break;
      directory = parent;
    }
  return nil;
}

@end
