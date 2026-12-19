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

#import "YCodeGNUstep.h"
#import "YCodeBuildSystem.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeDependencyEditor.h"

@interface YCodeProject (Metadata)
- (NSDictionary *) normalizedProjectCenterProject: (NSDictionary *)metadata
                                        fromPath: (NSString *)path;
- (BOOL) loadProjectCenterProjectAtPath: (NSString *)path;
@end

static BOOL
YCError (NSError **error, NSString *reason)
{
  if (error)
    *error = [NSError
        errorWithDomain: @"YCodeGNUstep"
                   code: 1
               userInfo: [NSDictionary
                            dictionaryWithObject: reason
                                          forKey: NSLocalizedDescriptionKey]];
  return NO;
}

static NSArray *
YCFields (void)
{
  return [NSArray arrayWithObjects: @"CPPOPTIONS", @"OBJC_COMPILEROPTIONS",
                                   @"COMPILEROPTIONS", @"LINKEROPTIONS",
                                   @"SEARCH_HEADER_DIRS", @"SEARCH_LIB_DIRS",
                                   @"PUBLIC_HEADERS", @"INSTALLDOMAIN", nil];
}

static NSArray *
YCDomains (void)
{
  return [NSArray arrayWithObjects: @"Default", @"USER", @"LOCAL", @"NETWORK",
                                   @"SYSTEM", nil];
}

static NSArray *
YCWords (NSString *text)
{
  NSMutableArray *words = [NSMutableArray array];
  NSEnumerator *items = [[text
      componentsSeparatedByCharactersInSet:
          [NSCharacterSet whitespaceAndNewlineCharacterSet]] objectEnumerator];
  NSString *item;
  while ((item = [items nextObject]))
    if ([item length])
      [words addObject: item];
  return words;
}

static NSString *
YCOptions (NSDictionary *metadata)
{
  NSArray *variables =
      [NSArray arrayWithObjects: @"CPPFLAGS", @"OBJCFLAGS", @"CFLAGS",
                                @"LDFLAGS", @"INCLUDE_DIRS", @"LIB_DIRS", nil];
  NSMutableString *text =
      [NSMutableString stringWithString: @"# Begin Ycode build settings\n"];
  NSUInteger i;
  for (i = 0; i < [variables count]; i++)
    {
      id value = [metadata objectForKey: [YCFields () objectAtIndex: i]];
      if (i >= 4)
        {
          NSMutableArray *flags = [NSMutableArray array];
          NSEnumerator *paths = [value objectEnumerator];
          NSString *path;
          while ((path = [paths nextObject]))
            [flags addObject: [(i == 4 ? @"-I" : @"-L")
                                 stringByAppendingString: path]];
          value = [flags componentsJoinedByString: @" "];
        }
      [text appendFormat: @"ADDITIONAL_%@ += %@\n", [variables objectAtIndex: i],
                         value ?: @""];
    }
  [text appendString: @"# End Ycode build settings\n"];
  return text;
}

static NSString *
YCDomainLine (NSDictionary *metadata)
{
  NSString *value = [metadata objectForKey: @"INSTALLDOMAIN"];
  return
      [value length]
          ? [NSString
                stringWithFormat: @"GNUSTEP_INSTALLATION_DOMAIN = %@\n", value]
          : @"";
}

/* Consume only literal assignments that agree with the project model.
   Preserve unrelated lines and continued recipes exactly. */
static NSString *
YCAdopt (NSString *source, NSString *expected, NSString *name)
{
  NSMutableDictionary *wanted = [NSMutableDictionary dictionary];
  NSEnumerator *lines =
      [[expected componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [lines nextObject]))
    {
      NSArray *words = YCWords (line);
      if ([words count] >= 2 && [[words objectAtIndex: 1] hasSuffix: @"="])
        [wanted setObject: words forKey: [words objectAtIndex: 0]];
    }
  NSMutableSet *keys = [NSMutableSet setWithArray: [wanted allKeys]];
  if (name)
    {
      [keys addObject: @"SUBPROJECTS"];
      NSEnumerator *types =
          [[NSArray arrayWithObjects: @"OBJC", @"OBJCC", @"C", @"CC", @"HEADER",
                                     @"RESOURCE", @"LOCALIZED_RESOURCE", nil]
              objectEnumerator];
      NSString *type;
      while ((type = [types nextObject]))
        [keys
            addObject: [NSString stringWithFormat: @"%@_%@_FILES", name, type]];
    }
  NSMutableString *result = [NSMutableString string];
  NSUInteger offset = 0;
  NSInteger depth = 0;
  while (offset < [source length])
    {
      NSUInteger start = offset;
      do
        offset
            = NSMaxRange ([source lineRangeForRange: NSMakeRange (offset, 0)]);
      while (offset < [source length] && offset > 1 &&
             [source characterAtIndex: offset - 2] == '\\');
      NSString *raw =
          [source substringWithRange: NSMakeRange (start, offset - start)];
      NSString *flat = [raw stringByReplacingOccurrencesOfString: @"\\\n"
                                                      withString: @" "];
      NSArray *words = YCWords (flat);
      NSString *key = [words firstObject];
      if ([key isEqual: @"ifeq"] || [key isEqual: @"ifneq"] ||
          [key isEqual: @"ifdef"] || [key isEqual: @"ifndef"])
        depth++;
      if ([key isEqual: @"endif"])
        depth--;
      if (key && [keys containsObject: key])
        {
          if (depth || [raw hasPrefix: @"\t"]
              || ![[wanted objectForKey: key] isEqual: words])
            return nil;
          [wanted removeObjectForKey: key];
          continue;
        }
      if (![key hasPrefix: @"#"] && ![raw hasPrefix: @"\t"] &&
          [flat rangeOfString: @"="].location != NSNotFound)
        {
          NSString *lhs =
              [[flat componentsSeparatedByString: @"="] firstObject];
          /* HEADER_FILES_DIR and HEADER_FILES_INSTALL_DIR are separate
             ProjectCenter settings. Match full variable names only. */
          NSCharacterSet *separator =
              [NSCharacterSet characterSetWithCharactersInString: @" \t:+?!"];
          NSEnumerator *names =
              [[lhs componentsSeparatedByCharactersInSet: separator]
                  objectEnumerator];
          NSString *candidate;
          while ((candidate = [names nextObject]))
            if ([keys containsObject: candidate])
              return nil;
        }
      [result appendString: raw];
    }
  return [wanted count] || depth ? nil : result;
}

static NSString *
YCReadText (NSString *path)
{
  return [NSString stringWithContentsOfFile: path
                                   encoding: NSUTF8StringEncoding
                                      error: NULL];
}

static BOOL
YCCommit (NSArray *files, NSArray *before, NSArray *after, BOOL backup,
          NSError **error)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSUInteger i;
  for (i = 0; i < [files count]; i++)
    {
      NSString *path = [files objectAtIndex: i];
      if (![[NSData dataWithContentsOfFile: path]
              isEqual: [before objectAtIndex: i]]
          || ![[[manager attributesOfItemAtPath: path error: NULL] fileType]
              isEqual: NSFileTypeRegular]
          || (backup &&
              [manager fileExistsAtPath: [path stringByAppendingPathExtension:
                                                  @"before-ycode"]]))
        return YCError (
            error,
            @"Check for external edits, symbolic links or existing .before-ycode backups.");
    }
  if (backup)
    for (i = 0; i < [files count]; i++)
      {
        NSString *path = [files objectAtIndex: i];
        if (![manager copyItemAtPath: path
                              toPath: [path stringByAppendingPathExtension:
                                               @"before-ycode"]
                               error: error])
          return NO;
      }
  for (i = 0; i < [files count]; i++)
    {
      NSString *path = [files objectAtIndex: i];
      if (![[NSData dataWithContentsOfFile: path]
              isEqual: [before objectAtIndex: i]]
          || ![[after objectAtIndex: i] writeToFile: path atomically: YES])
        {
          while (i > 0)
            {
              i--;
              if (![[before objectAtIndex: i]
                      writeToFile: [files objectAtIndex: i]
                       atomically: YES])
                return YCError (
                    error,
                    @"Rollback failed. Review project files and backups.");
            }
          return YCError (
              error,
              @"Could not save settings. Previous files were restored.");
        }
    }
  return YES;
}

@implementation YCodeProject (GNUstep)
- (BOOL) applyGNUstepSettings: (NSDictionary *)settings
                       adopt: (BOOL)adopt
                       error: (NSError **)error
{
  if (![self isProjectCenterProject] || [self isDocumentEdited] ||
      [[self buildSystem] isBusy] || [[self dependencyEditor] isDirty])
    return YCError (
        error,
        @"Finish the build and save the project and dependency graph first.");
  NSString *path = [self projectPath];
  NSString *makePath = [[self projectDirectoryPath]
      stringByAppendingPathComponent: @"GNUmakefile"];
  NSString *prePath = [makePath stringByAppendingPathExtension: @"preamble"];
  NSFileManager *manager = [NSFileManager defaultManager];
  BOOL dir = NO;
  [manager fileExistsAtPath: path isDirectory: &dir];
  NSString *file
      = dir ? [path stringByAppendingPathComponent: @"PC.project"] : path;
  NSMutableArray *files =
      [NSMutableArray arrayWithObjects: makePath, file, nil];
  NSEnumerator *documents =
      [[[self editorController] openDocuments] objectEnumerator];
  YCodeEditorDocument *document;
  while ((document = [documents nextObject]))
    if ([document isModified]
        && ([files containsObject: [document filePath]] ||
            [prePath isEqual: [document filePath]]))
      return YCError (
          error,
          @"Save or discard open makefile and project text edits first.");
  NSDictionary *original =
      [[self settings] objectForKey: @"ProjectCenterMetadata"];
  NSDictionary *before = [self normalizedProjectCenterProject: original
                                                     fromPath: path];
  NSString *make = YCReadText (makePath);
  NSData *raw = [NSData dataWithContentsOfFile: file];
  if (!before || ![make length] || !raw
      || ![[NSDictionary dictionaryWithContentsOfFile: file] isEqual: original])
    return YCError (
        error, @"Reopen the project and check PC.project and GNUmakefile.");
  NSMutableDictionary *output =
      [NSMutableDictionary dictionaryWithDictionary: original];
  NSArray *keys = YCFields ();
  NSUInteger i;
  for (i = 0; i < [keys count]; i++)
    {
      NSString *key = [keys objectAtIndex: i];
      id value = [settings objectForKey: key] ?: [before objectForKey: key];
      if (!value)
        continue;
      if (i >= 4 && i <= 6)
        {
          if (![value isKindOfClass: [NSArray class]])
            return YCError (error, @"Expected a list of paths.");
          NSEnumerator *paths = [value objectEnumerator];
          NSString *entry;
          while ((entry = [paths nextObject]))
            if (![entry isKindOfClass: [NSString class]] || ![entry length] ||
                [entry
                    rangeOfCharacterFromSet:
                        [[NSCharacterSet
                            characterSetWithCharactersInString:
                                @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_./+-"]
                            invertedSet]]
                        .location
                    != NSNotFound
                || (i == 6
                    && ![[before objectForKey: @"HEADER_FILES"]
                        containsObject: entry]
                    && ![[before objectForKey: @"PUBLIC_HEADERS"]
                        containsObject: entry]))
              return YCError (
                  error,
                  @"Use simple paths and choose public headers from project headers.");
        }
      else if (![value isKindOfClass: [NSString class]] ||
               [value rangeOfCharacterFromSet:
                          [NSCharacterSet characterSetWithCharactersInString:
                                              @"\r\n$#;|&<>\x60\\"]]
                       .location
                   != NSNotFound
               || (i == 7 && [value length]
                   && ![YCDomains () containsObject: value]))
        return YCError (
            error,
            @"Check flags and installation domain. Make expressions and shell operators are unsupported.");
      if (i == 7 && (![value length] || [value isEqual: @"Default"]))
        [output removeObjectForKey: key];
      else
        [output setObject: value forKey: key];
    }
  [output setObject: @"YES" forKey: @"YCodeManagedSettings"];
  if (adopt && [[before objectForKey: @"LOCALIZED_RESOURCES"] count] &&
      [make rangeOfString: @"# Begin Ycode project files"].location
          == NSNotFound)
    [output setObject: @"YES" forKey: @"YCodeLocalizedLists"];
  NSDictionary *after = [self normalizedProjectCenterProject: output
                                                    fromPath: path];
  NSString *block = YCodeMakeMembership (after);
  NSString *old = YCodeMakeMembership (before);
  if (!old || !block)
    return YCError (
        error,
        @"Cannot represent this project's file names safely in GNUmakefile.");
  NSString *common = @"include $(GNUSTEP_MAKEFILES)/common.make\n";
  NSString *updated = make;
  NSString *pre = YCReadText (prePath);
  NSString *newPre = nil;
  BOOL managed = [make rangeOfString: @"# Begin Ycode project files\n"].location
                 != NSNotFound;
  if (!managed)
    {
      if (!adopt ||
          [make rangeOfString: @"# GNUmakefile - Generated by ProjectCenter\n"]
                  .location
              == NSNotFound
          || [before objectForKey: @"YCodeManagedSettings"] ||
          [[before objectForKey: @"YCodeDependencies"] count])
        return YCError (
            error,
            @"Adoption requires a ProjectCenter-generated GNUmakefile with matching file lists.");
      NSString *name = [before objectForKey: @"PROJECT_NAME"];
      NSString *declaration =
          [NSString stringWithFormat: @"PACKAGE_NAME = %@\n", name];
      if ([make rangeOfString: declaration].location == NSNotFound)
        return YCError (
            error,
            @"The generated package name differs from the project. Check GNUmakefile.");
      NSMutableDictionary *expected =
          [NSMutableDictionary dictionaryWithDictionary: before];
      [expected setObject: @"YES" forKey: @"YCodeManagedSettings"];
      if ([output objectForKey: @"YCodeLocalizedLists"])
        [expected setObject: @"YES" forKey: @"YCodeLocalizedLists"];
      updated = YCAdopt (make, YCodeMakeMembership (expected),
                         [before objectForKey: @"PROJECT_NAME"]);
      if ([manager fileExistsAtPath: prePath])
        {
          if (![pre length] ||
              [pre
                  rangeOfString:
                      @"# GNUmakefile.preamble - Generated by ProjectCenter\n"]
                      .location
                  == NSNotFound)
            return YCError (
                error,
                @"The preamble is custom. Keep managing this makefile manually.");
          newPre = YCAdopt (pre, YCOptions (before), nil);
          if (!newPre)
            return YCError (
                error,
                @"The preamble differs from ProjectCenter settings. Nothing was changed.");
        }
      NSString *anchor = @"-include GNUmakefile.preamble\n";
      if (!updated ||
          [updated rangeOfString: [@"\n" stringByAppendingString: anchor]]
                  .location
              == NSNotFound
          || [[updated componentsSeparatedByString: anchor] count] != 2)
        return YCError (
            error,
            @"File lists or include rules differ from ProjectCenter. Nothing was changed.");
      updated = [updated
          stringByReplacingOccurrencesOfString: anchor
                                    withString: [block stringByAppendingString:
                                                          anchor]];
    }
  else
    {
      if ([[make componentsSeparatedByString: old] count] != 2)
        old = YCodeMembershipBlock (before, YES);
      if (!old || [[make componentsSeparatedByString: old] count] != 2)
        return YCError (
            error, @"The managed file list has changed. Review GNUmakefile.");
      updated = [make stringByReplacingOccurrencesOfString: old
                                                withString: block];
    }
  if ([before objectForKey: @"YCodeManagedSettings"])
    {
      NSString *options = YCOptions (before);
      if ([[updated componentsSeparatedByString: options] count] != 2)
        return YCError (
            error, @"The generated build settings were changed externally.");
      updated = [updated stringByReplacingOccurrencesOfString: options
                                                   withString: @""];
    }
  NSString *domain = YCDomainLine (before);
  if ([before objectForKey: @"YCodeManagedSettings"] &&
      [updated rangeOfString: [domain stringByAppendingString: common]].location
          == NSNotFound)
    return YCError (
        error,
        @"The installation domain changed on disk. Review GNUmakefile.");
  if (!managed && [domain length] &&
      [updated rangeOfString: [domain stringByAppendingString: common]].location
          == NSNotFound)
    return YCError (
        error, @"The generated installation domain differs from the project.");
  if ([domain length]
      && (!managed || [before objectForKey: @"YCodeManagedSettings"]))
    updated = [updated stringByReplacingOccurrencesOfString:
                           [@"\n" stringByAppendingString: domain]
                                                 withString: @"\n"];
  if ((![updated hasPrefix: common] &&
       [updated rangeOfString: [@"\n" stringByAppendingString: common]].location
           == NSNotFound)
      || [updated rangeOfString: @"GNUSTEP_INSTALLATION_DOMAIN"].location
             != NSNotFound
      || [[updated componentsSeparatedByString: common] count] != 2)
    return YCError (
        error,
        @"Check the common.make include and installation domain in GNUmakefile.");
  updated = [updated
      stringByReplacingOccurrencesOfString: common
                                withString:
                                    [YCDomainLine (output)
                                        stringByAppendingString: common]];
  updated = [updated
      stringByReplacingOccurrencesOfString: block
                                withString: [block stringByAppendingString:
                                                      YCOptions (after)]];
  NSData *plist = [NSPropertyListSerialization
      dataWithPropertyList: output
                    format: NSPropertyListXMLFormat_v1_0
                   options: 0
                     error: error];
  if (!plist || ![self loadProjectCenterProject: output fromPath: path])
    return YCError (error,
                    @"Cannot represent the changed ProjectCenter settings.");
  NSMutableArray *sources = [NSMutableArray
      arrayWithObjects: [make dataUsingEncoding: NSUTF8StringEncoding], raw,
                       nil];
  NSMutableArray *results = [NSMutableArray
      arrayWithObjects: [updated dataUsingEncoding: NSUTF8StringEncoding], plist,
                       nil];
  if (newPre)
    {
      [files addObject: prePath];
      [sources addObject: [pre dataUsingEncoding: NSUTF8StringEncoding]];
      [results addObject: [newPre dataUsingEncoding: NSUTF8StringEncoding]];
    }
  if (!YCCommit (files, sources, results, !managed, error)
      || ![self loadProjectCenterProjectAtPath: path])
    return NO;
  [[self dependencyEditor] reload];
  return YES;
}

- (void) finishInspector: (NSButton *)sender
{
  [NSApp stopModalWithCode: [sender tag]];
}

- (void) showGNUstepInspector
{
  NSDictionary *model = [self
      normalizedProjectCenterProject: [[self settings]
                                         objectForKey: @"ProjectCenterMetadata"]
                            fromPath: [self projectPath]];
  NSString *make = YCReadText ([[self projectDirectoryPath]
      stringByAppendingPathComponent: @"GNUmakefile"]);
  BOOL adopt = !make ||
               [make rangeOfString: @"# Begin Ycode project files\n"].location
                   == NSNotFound;
  NSPanel *panel = AUTORELEASE ([[NSPanel alloc]
      initWithContentRect: NSMakeRect (0, 0, 620, 428)
                styleMask: NSTitledWindowMask
                  backing: NSBackingStoreBuffered
                    defer: NO]);
  [panel setTitle: [NSString
                      stringWithFormat: @"GNUstep Project Settings - %@",
                                       [model objectForKey: @"PROJECT_NAME"]]];
  NSArray *titles = [NSArray
      arrayWithObjects: @"Preprocessor flags", @"Objective-C flags", @"C flags",
                       @"Linker flags", @"Header search paths",
                       @"Library search paths", @"Public headers",
                       @"Installation domain", nil];
  NSMutableArray *fields = [NSMutableArray array];
  NSUInteger i;
  for (i = 0; i < 9; i++)
    {
      CGFloat y = 384 - 37 * i;
      NSTextField *label = AUTORELEASE ([[NSTextField alloc]
          initWithFrame: NSMakeRect (18, y, i == 8 ? 584 : 166, 24)]);
      [label setEditable: NO];
      [label setBezeled: NO];
      [label setDrawsBackground: NO];
      [label
          setStringValue:
              i == 8
                  ? @"Separate paths and header names with spaces. Search order runs left to right."
                  : [titles objectAtIndex: i]];
      [[panel contentView] addSubview: label];
      if (i == 8)
        break;
      NSRect frame = NSMakeRect (190, y, 410, 26);
      id value = [model objectForKey: [YCFields () objectAtIndex: i]];
      id field;
      if (i == 7)
        {
          field = AUTORELEASE ([[NSPopUpButton alloc] initWithFrame: frame
                                                          pullsDown: NO]);
          [field addItemsWithTitles: YCDomains ()];
          if ([value length])
            [field selectItemWithTitle: value];
        }
      else
        {
          field = AUTORELEASE ([[NSTextField alloc] initWithFrame: frame]);
          if (i == 6 && !value && !adopt
              && ![model objectForKey: @"YCodeManagedSettings"] &&
              [[NSArray arrayWithObjects: @"Library", @"StaticLibrary", nil]
                  containsObject: [model objectForKey: @"PROJECT_TYPE"]])
            value = [model objectForKey: @"HEADER_FILES"];
          if ([value isKindOfClass: [NSArray class]])
            value = [value componentsJoinedByString: @" "];
          [field setStringValue: value ?: @""];
          if (i == 6)
            [field setToolTip: [[model objectForKey: @"HEADER_FILES"]
                                  componentsJoinedByString: @" "]];
        }
      [field setTag: 100 + i];
      [fields addObject: field];
      [[panel contentView] addSubview: field];
    }
  NSTextField *message = AUTORELEASE (
      [[NSTextField alloc] initWithFrame: NSMakeRect (18, 51, 584, 38)]);
  [message setEditable: NO];
  [message setBezeled: NO];
  [message setDrawsBackground: NO];
  [message
      setStringValue:
          adopt
              ? @"Adoption checks generated lists and saves .before-ycode backups before writing."
              : @"Settings apply to PC.project and GNUmakefile."];
  [[panel contentView] addSubview: message];
  for (i = 0; i < 2; i++)
    {
      NSButton *button = AUTORELEASE ([[NSButton alloc]
          initWithFrame: NSMakeRect (304 + 150 * i, 12, 146, 32)]);
      [button setTarget: self];
      [button setAction: @selector (finishInspector:)];
      [button setTag: i];
      [button setTitle: i ? (adopt ? @"Adopt and Save" : @"Save") : @"Cancel"];
      [button setKeyEquivalent: i ? @"\r" : @"\033"];
      [[panel contentView] addSubview: button];
    }
  [panel center];
  while ([NSApp runModalForWindow: panel] == 1)
    {
      NSMutableDictionary *draft = [NSMutableDictionary dictionary];
      for (i = 0; i < [fields count]; i++)
        {
          id field = [fields objectAtIndex: i];
          id value
              = i == 7 ? [field titleOfSelectedItem] : [field stringValue];
          [draft setObject: i >= 4 && i <= 6 ? YCWords (value) : value
                    forKey: [YCFields () objectAtIndex: i]];
        }
      NSError *error = nil;
      if ([self applyGNUstepSettings: draft adopt: adopt error: &error])
        break;
      [message setStringValue: [error localizedDescription]
                                  ?: @"Could not save this project."];
    }
  [panel orderOut: nil];
}

/* Declarative bundles never load executable code into the IDE. */
+ (NSDictionary *) projectTypeBundles
{
  NSMutableDictionary *types = [NSMutableDictionary dictionary];
  NSMutableArray *roots = [NSMutableArray array];
  NSString *override = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_PROJECT_TYPES"];
  if ([override length])
    [roots addObject: override];
  NSEnumerator *base = [NSSearchPathForDirectoriesInDomains (
      NSApplicationSupportDirectory, NSUserDomainMask | NSLocalDomainMask, YES)
      objectEnumerator];
  NSString *root;
  while ((root = [base nextObject]))
    [roots
        addObject: [root stringByAppendingPathComponent: @"Ycode/ProjectTypes"]];
  NSString *builtIn = [[NSBundle mainBundle] pathForResource: @"ProjectTypes"
                                                      ofType: nil];
  if (builtIn)
    [roots addObject: builtIn];
  NSFileManager *manager = [NSFileManager defaultManager];
  base = [roots objectEnumerator];
  while ((root = [base nextObject]))
    {
      NSEnumerator *names = [[[manager contentsOfDirectoryAtPath: root
                                                           error: NULL]
          sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
      NSString *name;
      while ((name = [names nextObject]))
        {
          if (![[name pathExtension] isEqual: @"ycprojecttype"])
            continue;
          NSString *bundle = [root stringByAppendingPathComponent: name];
          NSDictionary *manifest = [NSDictionary
              dictionaryWithContentsOfFile:
                  [bundle
                      stringByAppendingPathComponent: @"ProjectType.plist"]];
          NSString *title = [manifest objectForKey: @"Name"];
          NSString *kind = [manifest objectForKey: @"Base"];
          if (![title isKindOfClass: [NSString class]] || ![title length] ||
              [types objectForKey: title]
              || ![[YCodeProject standardProjectTypes] containsObject: kind] ||
              [[YCodeProject standardProjectTypes] containsObject: title] ||
              [[NSArray arrayWithObjects: @"Aggregate", @"ResourceSet",
                                         @"Dynamic Library", @"Static Library",
                                         @"Resource Set", nil]
                  containsObject: title]
              || [kind isEqual: @"Aggregate"] || [kind isEqual: @"ResourceSet"])
            continue;
          NSString *folder = [bundle stringByAppendingPathComponent: @"Files"];
          NSMutableDictionary *templates = [NSMutableDictionary dictionary];
          NSEnumerator *entries =
              [[manager contentsOfDirectoryAtPath: folder
                                            error: NULL] objectEnumerator];
          NSString *entry;
          while ((entry = [entries nextObject]))
            {
              NSString *path = [folder stringByAppendingPathComponent: entry];
              if (![entry hasPrefix: @"."] &&
                  [[NSArray arrayWithObjects: @"m", @"h", @"xib", @"txt",
                                             @"strings", @"plist", nil]
                      containsObject: [entry pathExtension]]
                  &&
                  [entry
                      rangeOfCharacterFromSet:
                          [[NSCharacterSet
                              characterSetWithCharactersInString:
                                  @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-."]
                              invertedSet]]
                          .location
                      == NSNotFound
                  && [[[manager attributesOfItemAtPath: path error: NULL]
                      fileType] isEqual: NSFileTypeRegular])
                {
                  NSString *data = YCReadText (path);
                  if (data)
                    [templates setObject: data forKey: entry];
                }
            }
          if ([templates count])
            [types setObject: [NSDictionary
                                 dictionaryWithObjectsAndKeys: kind, @"Base",
                                                              templates,
                                                              @"Files", nil]
                      forKey: title];
        }
    }
  return types;
}

@end
