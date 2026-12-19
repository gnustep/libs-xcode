/*
   Project: Ycode

   Copyright (C) 2026 Free Software Foundation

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

#import "YCodeWorkspace.h"

static NSString *
YCRelative (NSString *base, NSString *path)
{
  NSArray *a = [[base stringByStandardizingPath] pathComponents];
  NSArray *b = [[path stringByStandardizingPath] pathComponents];
  NSUInteger i = 0;
  while (i < [a count] && i < [b count] &&
         [[a objectAtIndex: i] isEqual: [b objectAtIndex: i]])
    i++;
  if (!i)
    return path;
  NSMutableArray *parts = [NSMutableArray array];
  NSUInteger j;
  for (j = i; j < [a count]; j++)
    [parts addObject: @".."];
  for (j = i; j < [b count]; j++)
    [parts addObject: [b objectAtIndex: j]];
  return [NSString pathWithComponents: parts];
}

static BOOL
YCMember (NSString *path)
{
  NSString *ext = [path pathExtension];
  return [ext isEqual: @"pcproj"] || [ext isEqual: @"xcodeproj"] ||
         [[NSArray arrayWithObjects: @"PC.project", @"GNUmakefile", @"Makefile",
                                    @"makefile", nil]
             containsObject: [path lastPathComponent]];
}

/* Resolve nested workspace groups without rewriting Xcode's XML. */
@interface YCodeWorkspaceReader : NSObject <NSXMLParserDelegate>
{
  NSMutableArray *_groups;
  NSMutableArray *_members;
}

- (NSArray *) read: (NSString *)path;
@end

@implementation YCodeWorkspaceReader
- (NSArray *) read: (NSString *)path
{
  NSData *data = [NSData
      dataWithContentsOfFile:
          [path stringByAppendingPathComponent: @"contents.xcworkspacedata"]];
  if (!data)
    return nil;
  _groups = [NSMutableArray
      arrayWithObject: [path stringByDeletingLastPathComponent]];
  _members = [NSMutableArray array];
  NSXMLParser *parser = AUTORELEASE ([[NSXMLParser alloc] initWithData: data]);
  [parser setShouldResolveExternalEntities: NO];
  [parser setDelegate: self];
  return [parser parse] ? _members : nil;
}

- (void) parser: (NSXMLParser *)parser
    didStartElement: (NSString *)element
       namespaceURI: (NSString *)uri
      qualifiedName: (NSString *)qualified
         attributes: (NSDictionary *)attrs
{
  BOOL group = [element isEqual: @"Group"];
  if (!group && ![element isEqual: @"FileRef"])
    return;
  NSString *location = [attrs objectForKey: @"location"] ?: @"group:";
  NSRange colon = [location rangeOfString: @":"];
  NSString *kind = colon.location == NSNotFound
                       ? @"group"
                       : [location substringToIndex: colon.location];
  NSString *relative = colon.location == NSNotFound
                           ? location
                           : [location substringFromIndex: NSMaxRange (colon)];
  NSString *root = [_groups firstObject];
  NSString *base = [kind isEqual: @"container"] ? root : [_groups lastObject];
  if (![kind isEqual: @"container"] && ![kind isEqual: @"group"]
      && ![kind isEqual: @"absolute"] && ![kind isEqual: @"self"])
    {
      [parser abortParsing];
      return;
    }
  NSString *path = [relative isAbsolutePath]
                       ? relative
                       : [base stringByAppendingPathComponent: relative];
  if (group)
    [_groups addObject: path];
  else if (YCMember (path))
    {
      NSString *node = YCRelative (root, path);
      if (![_members containsObject: node])
        [_members addObject: node];
    }
}

- (void) parser: (NSXMLParser *)parser
    didEndElement: (NSString *)element
     namespaceURI: (NSString *)uri
    qualifiedName: (NSString *)qualified
{
  if ([element isEqual: @"Group"])
    [_groups removeLastObject];
}

@end

/* Shell single quotes plus make's separate dollar escaping. */
static NSString *
YCQuote (NSString *argument)
{
  NSString *escaped = [argument stringByReplacingOccurrencesOfString: @"'"
                                                          withString: @"'\\''"];
  return [NSString
      stringWithFormat: @"'%@'",
                       [escaped stringByReplacingOccurrencesOfString: @"$"
                                                          withString: @"$$"]];
}

@implementation YCodeProject (Workspace)
+ (BOOL) createWorkspace: (NSString *)path
               projects: (NSArray *)projects
                  error: (NSError **)error
{
  NSFileManager *manager = [NSFileManager defaultManager];
  if (![projects count] || ![[path pathExtension] isEqual: @"xcworkspace"])
    return NO;
  NSMutableString *xml = [NSMutableString
      stringWithString:
          @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Workspace version=\"1.0\">\n"];
  NSEnumerator *items = [projects objectEnumerator];
  NSString *member;
  while ((member = [items nextObject]))
    {
      if (!YCMember (member) || ![manager fileExistsAtPath: member] ||
          [member rangeOfCharacterFromSet: [NSCharacterSet controlCharacterSet]]
                  .location
              != NSNotFound)
        return NO;
      NSString *relative
          = YCRelative ([path stringByDeletingLastPathComponent], member);
      relative = [relative stringByReplacingOccurrencesOfString: @"&"
                                                     withString: @"&amp;"];
      relative = [relative stringByReplacingOccurrencesOfString: @"<"
                                                     withString: @"&lt;"];
      relative = [relative stringByReplacingOccurrencesOfString: @"\""
                                                     withString: @"&quot;"];
      [xml appendFormat: @"  <FileRef location=\"group:%@\"/>\n", relative];
    }
  [xml appendString: @"</Workspace>\n"];
  if (![manager createDirectoryAtPath: path
          withIntermediateDirectories: NO
                           attributes: nil
                                error: error])
    return NO;
  return [xml writeToFile: [path stringByAppendingPathComponent:
                                    @"contents.xcworkspacedata"]
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: error];
}

- (BOOL) isWorkspace
{
  return [[[self projectPath] pathExtension] isEqual: @"xcworkspace"];
}

- (NSString *) workspaceGraphPath
{
  return [[self projectPath]
      stringByAppendingPathComponent: @"YCodeDependencies.plist"];
}

- (NSArray *) workspaceProjects
{
  return [AUTORELEASE ([YCodeWorkspaceReader new]) read: [self projectPath]];
}

- (NSString *) workspaceMember: (NSString *)node
{
  return [node isAbsolutePath]
             ? node
             : [[[[self projectPath] stringByDeletingLastPathComponent]
                   stringByAppendingPathComponent: node]
                   stringByStandardizingPath];
}

- (NSDictionary *) workspaceLinks
{
  NSString *path = [self workspaceGraphPath];
  if (![[NSFileManager defaultManager] fileExistsAtPath: path])
    return [NSDictionary dictionary];
  NSDictionary *links = [NSDictionary dictionaryWithContentsOfFile: path];
  NSArray *nodes = [self workspaceProjects];
  if (!nodes)
    return nil;
  NSEnumerator *items = [links keyEnumerator];
  NSString *node;
  while ((node = [items nextObject]))
    {
      NSArray *deps = [links objectForKey: node];
      if (![nodes containsObject: node] || ![deps isKindOfClass: [NSArray class]]
          || ![[NSSet setWithArray: deps]
              isSubsetOfSet: [NSSet setWithArray: nodes]])
        return nil;
    }
  return links;
}

- (NSString *) workspaceRulesForConfiguration: (NSString *)configuration
                                       clean: (BOOL)clean
{
  NSArray *nodes = [self workspaceProjects];
  NSDictionary *links = [self workspaceLinks];
  if (![nodes count] || !links || !YCWaves (nodes, links) ||
      [configuration
          rangeOfCharacterFromSet: [NSCharacterSet controlCharacterSet]]
              .location
          != NSNotFound)
    return nil;
  NSMutableString *rules =
      [NSMutableString stringWithString: @".PHONY: workspace\n"];
  NSUInteger i;
  for (i = 0; i < [nodes count]; i++)
    {
      NSString *node = [nodes objectAtIndex: i];
      NSString *path = [self workspaceMember: node];
      if (![[NSFileManager defaultManager] fileExistsAtPath: path] ||
          [path rangeOfCharacterFromSet: [NSCharacterSet controlCharacterSet]]
                  .location
              != NSNotFound)
        return nil;
      NSString *directory = [path stringByDeletingLastPathComponent];
      NSString *target =
          [NSString stringWithFormat: @"member%lu", (unsigned long)i];
      [rules appendFormat: @".PHONY: %@\nworkspace: %@\n", target, target];
      NSEnumerator *deps = [[links objectForKey: node] objectEnumerator];
      NSString *input;
      while ((input = [deps nextObject]))
        {
          NSString *dep = [NSString
              stringWithFormat: @"member%lu",
                               (unsigned long)[nodes indexOfObject: input]];
          [rules appendFormat: @"%@: %@\n", clean ? dep : target,
                              clean ? target : dep];
        }
      NSString *command;
      if ([[path pathExtension] isEqual: @"xcodeproj"])
        {
#ifdef GNUSTEP
          NSString *tool = @"buildtool";
#else
          NSString *tool = @"xcodebuild";
#endif
          command = [NSString
              stringWithFormat: @"cd %@ && %@ -project %@ -configuration %@ %@",
                               YCQuote (directory), tool, YCQuote (path),
                               YCQuote (configuration),
                               clean ? @"clean" : @"build"];
        }
      else
        {
          BOOL pc = [[path pathExtension] isEqual: @"pcproj"] ||
                    [[path lastPathComponent] isEqual: @"PC.project"];
          NSString *make = pc ? @"GNUmakefile" : [path lastPathComponent];
          if (![[NSFileManager defaultManager]
                  fileExistsAtPath: [directory
                                       stringByAppendingPathComponent: make]])
            return nil;
          command = [NSString
              stringWithFormat: @"$(MAKE) -C %@ -f %@ %@ %@",
                               YCQuote (directory), YCQuote (make),
                               [configuration isEqual: @"Debug"] ? @"debug=yes"
                                                                : @"debug=no",
                               clean ? @"clean" : @""];
        }
      [rules
          appendFormat:
              @"%@:\n\t@echo 'Ycode building' %@\n\t@(%@) && echo 'Ycode built' %@ || { echo 'Ycode failed' %@; exit 1; }\n",
              target, YCQuote (node), command, YCQuote (node), YCQuote (node)];
    }
  return rules;
}

@end
