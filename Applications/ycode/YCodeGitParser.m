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

#import "YCodeGitParser.h"

static NSDictionary *
YCGitGraphEdge (NSUInteger from, NSUInteger to, NSString *kind)
{
  return [NSDictionary
      dictionaryWithObjectsAndKeys: [NSNumber numberWithUnsignedInteger: from],
                                   @"from",
                                   [NSNumber numberWithUnsignedInteger: to],
                                   @"to", kind, @"kind", nil];
}

@implementation YCodeGitParser

+ (NSArray *) entriesFromStatusData: (NSData *)data
{
  if ([data length]
      && ((const unsigned char *)[data bytes])[[data length] - 1] != 0)
    return nil;
  NSString *text
      = AUTORELEASE ([[NSString alloc] initWithData: data
                                           encoding: NSUTF8StringEncoding]);
  if (!text)
    return nil;
  NSString *zero = [NSString stringWithFormat: @"%C", (unichar)0];
  NSArray *records = [text componentsSeparatedByString: zero];
  NSMutableArray *entries = [NSMutableArray array];
  NSUInteger i;
  for (i = 0; i < [records count]; i++)
    {
      NSString *record = [records objectAtIndex: i];
      if (![record length] && i == [records count] - 1)
        break;
      if ([record length] < 4 || [record characterAtIndex: 2] != ' ')
        return nil;
      NSString *status = [record substringToIndex: 2];
      NSString *path = [record substringFromIndex: 3];
      if ([path isAbsolutePath] ||
          [[path pathComponents] containsObject: @".."])
        return nil;
      NSMutableDictionary *entry = [NSMutableDictionary
          dictionaryWithObjectsAndKeys: status, @"status", path, @"path", nil];
      if ([status rangeOfString: @"R"].location != NSNotFound ||
          [status rangeOfString: @"C"].location != NSNotFound)
        {
          if (++i >= [records count])
            return nil;
          NSString *original = [records objectAtIndex: i];
          if (![original length] || [original isAbsolutePath] ||
              [[original pathComponents] containsObject: @".."])
            return nil;
          [entry setObject: original forKey: @"original"];
        }
      [entries addObject: entry];
    }
  return entries;
}

/* All operations share the same editor scope, including windows for sibling projects. */
+ (NSArray *) historyRowsFromOutput: (NSString *)output
{
  NSMutableArray *rows = [NSMutableArray array];
  NSMutableArray *lanes = [NSMutableArray array];
  NSMutableDictionary *laneColors = [NSMutableDictionary dictionary];
  NSUInteger nextColor = 0;
  NSString *separator = [NSString stringWithFormat: @"%C", (unichar)0];
  NSCharacterSet *nonHex = [[NSCharacterSet
      characterSetWithCharactersInString: @"0123456789abcdef"] invertedSet];
  NSEnumerator *lines =
      [[output componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [lines nextObject]))
    {
      if (![line length])
        continue;
      NSArray *parts = [line componentsSeparatedByString: separator];
      if ([parts count] != 6)
        continue;
      NSString *hash = [parts objectAtIndex: 0];
      if (([hash length] != 40 && [hash length] != 64) ||
          [hash rangeOfCharacterFromSet: nonHex].location != NSNotFound)
        continue;
      NSArray *parents =
          [[parts objectAtIndex: 1] length]
              ? [[parts objectAtIndex: 1] componentsSeparatedByString: @" "]
              : [NSArray array];
      BOOL valid = YES;
      NSEnumerator *parentEnumerator = [parents objectEnumerator];
      NSString *parent;
      while ((parent = [parentEnumerator nextObject]))
        if ([parent length] != [hash length] ||
            [parent rangeOfCharacterFromSet: nonHex].location != NSNotFound ||
            [parent isEqual: hash])
          valid = NO;
      if (!valid)
        continue;
      if (![laneColors objectForKey: hash])
        [laneColors setObject: [NSNumber numberWithUnsignedInteger: nextColor++]
                       forKey: hash];
      NSUInteger parentIndex = 0;
      parentEnumerator = [parents objectEnumerator];
      while ((parent = [parentEnumerator nextObject]))
        {
          if (![laneColors objectForKey: parent])
            [laneColors
                setObject: parentIndex == 0
                              ? [laneColors objectForKey: hash]
                              : [NSNumber
                                    numberWithUnsignedInteger: nextColor++]
                   forKey: parent];
          parentIndex++;
        }
      NSArray *before = [NSArray arrayWithArray: lanes];
      NSUInteger lane = [lanes indexOfObject: hash];
      BOOL incoming = lane != NSNotFound;
      if (!incoming)
        {
          lane = [lanes count];
          [lanes addObject: hash];
        }
      [lanes removeObjectAtIndex: lane];
      NSUInteger insertion = lane;
      parentEnumerator = [parents objectEnumerator];
      while ((parent = [parentEnumerator nextObject]))
        if (![lanes containsObject: parent])
          {
            [lanes insertObject: parent atIndex: MIN (insertion, [lanes count])];
            insertion++;
          }
      NSMutableArray *edges = [NSMutableArray array];
      NSUInteger index;
      for (index = 0; index < [before count]; index++)
        if (![[before objectAtIndex: index] isEqual: hash])
          [edges
              addObject: YCGitGraphEdge (
                            index,
                            [lanes indexOfObject: [before objectAtIndex: index]],
                            @"through")];
      if (incoming)
        [edges addObject: YCGitGraphEdge (lane, lane, @"incoming")];
      parentEnumerator = [parents objectEnumerator];
      while ((parent = [parentEnumerator nextObject]))
        [edges addObject: YCGitGraphEdge (lane, [lanes indexOfObject: parent],
                                         @"parent")];
      for (index = 0; index < [edges count]; index++)
        {
          NSMutableDictionary *edge = [NSMutableDictionary
              dictionaryWithDictionary: [edges objectAtIndex: index]];
          NSString *kind = [edge objectForKey: @"kind"];
          NSString *colorHash =
              [kind isEqual: @"through"]
                  ? [before objectAtIndex: [[edge objectForKey: @"from"]
                                              unsignedIntegerValue]]
              : [kind isEqual: @"parent"]
                  ? [lanes objectAtIndex: [[edge objectForKey: @"to"]
                                             unsignedIntegerValue]]
                  : hash;
          [edge setObject: [laneColors objectForKey: colorHash] forKey: @"color"];
          [edges replaceObjectAtIndex: index withObject: edge];
        }
      NSDictionary *graph = [NSDictionary
          dictionaryWithObjectsAndKeys:
              [laneColors objectForKey: hash], @"color",
              [NSNumber numberWithUnsignedInteger: lane], @"lane", edges,
              @"edges",
              [NSNumber numberWithUnsignedInteger: MAX (lane + 1,
                                                       MAX ([before count],
                                                            [lanes count]))],
              @"width", nil];
      [rows addObject: [NSDictionary
                          dictionaryWithObjectsAndKeys: graph, @"graph", hash,
                                                       @"hash", parents,
                                                       @"parents",
                                                       [parts objectAtIndex: 2],
                                                       @"date",
                                                       [parts objectAtIndex: 3],
                                                       @"author",
                                                       [parts objectAtIndex: 4],
                                                       @"refs",
                                                       [parts objectAtIndex: 5],
                                                       @"subject", nil]];
    }
  return rows;
}

@end
