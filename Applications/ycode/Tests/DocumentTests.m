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

void
testHelp (void)
{
  AppController *delegate = [[AppController alloc] init];
  [delegate buildMainMenu];
  [delegate awakeFromNib];
#ifdef GNUSTEP
  id item = [[[[NSApp mainMenu] itemWithTitle: @"Info"] submenu]
      itemWithTitle: @"Help"];
#else
  id item = [[[[NSApp mainMenu] itemWithTitle: @"Help"] submenu]
      itemWithTitle: @"Ycode Help"];
#endif
  testAssert ([item target] == delegate
                  && sel_isEqual ([item action], @selector (showHelp:)),
              @"Help menu routes to the application user guide");
  NSUInteger count =
      [[[NSDocumentController sharedDocumentController] documents] count];
  testAssert ([NSApp sendAction: [item action] to: [item target] from: item],
              @"Invoke Help through its menu action");
  NSWindow *window = [delegate valueForKey: @"_helpWindow"];
  testAssert ([window isVisible] && [[window title] isEqual: @"Ycode Help"],
              @"Help displays without opening a project");
  NSScrollView *scroll = [[[window contentView] subviews] lastObject];
  NSTextView *view = [scroll documentView];
  testAssert (![view isEditable] && [view isSelectable] &&
                  [scroll hasVerticalScroller],
              @"Help is scrollable and copyable but cannot be edited");
  testAssert ([[view string] rangeOfString: @"4. MAKEFILE PROJECTS"].location
                      != NSNotFound
                  && [[view string] rangeOfString: @"5. DEBUGGING"].location
                         != NSNotFound
                  &&
                  [[view string] rangeOfString: @"7. TROUBLESHOOTING"].location
                      != NSNotFound,
              @"Help loads the bundled user documentation");
  [delegate showHelp: nil];
  testAssert ([delegate valueForKey: @"_helpWindow"] == window,
              @"Repeated Help reuses its window");
  [window close];
  [delegate showHelp: nil];
  testAssert ([window isVisible] &&
                  [delegate valueForKey: @"_helpWindow"] == window,
              @"Help reopens safely after closing");
  testAssert (
      [[[NSDocumentController sharedDocumentController] documents] count]
          == count,
      @"Help does not create project documents");
  [window close];
  [delegate autorelease];
}

void
testRecentDocuments (YCodeProject *project, NSString *directory)
{
  YCodeDocumentController *controller =
      [YCodeDocumentController sharedDocumentController];
  NSArray *saved = [[controller recentDocumentURLs] copy];
  NSMenu *menu = [[[[[NSApp mainMenu] itemWithTitle: @"File"] submenu]
      itemWithTitle: @"Recent Documents"] submenu];
  testAssert (menu != nil, @"File menu exposes Recent Documents");
  [controller clearRecentDocuments: nil];
  NSURL *missing = [NSURL
      fileURLWithPath:
          [directory stringByAppendingPathComponent: @"Missing.xcodeproj"]];
  [controller noteNewRecentDocumentURL: missing];
  [controller noteNewRecentDocumentURL: [project fileURL]];
  [menu update];
  NSMenuItem *first = [menu itemAtIndex: 0];
  testAssert ([[first representedObject] isEqual: [project fileURL]] &&
                  [first isEnabled],
              @"Recent Documents shows the latest project first");
  testAssert (![[menu itemAtIndex: 1] isEnabled],
              @"Missing recent projects are disabled");
  NSUInteger count = [[controller documents] count];
  [NSApp sendAction: [first action] to: [first target] from: first];
  testAssert ([[controller documents] count] == count &&
                  [controller documentForURL: [project fileURL]] == project,
              @"Opening a recent project reuses its existing document");
  [menu update];
  NSUInteger occurrences = 0;
  {
    NSEnumerator *itemEnumerator = [[menu itemArray] objectEnumerator];
    NSMenuItem *item;
    while ((item = [itemEnumerator nextObject]) != nil)
      if ([[item representedObject] isEqual: [project fileURL]])
        occurrences++;
  }
  testAssert (occurrences == 1,
              @"Reopening does not duplicate recent entries");
  NSMenuItem *clear = (NSMenuItem *)[menu itemWithTitle: @"Clear Menu"];
  [NSApp sendAction: [clear action] to: [clear target] from: clear];
  testAssert ([[controller recentDocumentURLs] count] == 0 &&
                  [menu numberOfItems] == 1
                  && ![[menu itemAtIndex: 0] isEnabled],
              @"Clear Menu clears recent history and disables itself");
#ifdef GNUSTEP
  {
    NSEnumerator *urlEnumerator = [saved objectEnumerator];
    NSURL *url;
    while ((url = [urlEnumerator nextObject]) != nil)
      [controller noteNewRecentDocumentURL: url];
  }
#else
  {
    NSEnumerator *urlEnumerator = [saved reverseObjectEnumerator];
    NSURL *url;
    while ((url = [urlEnumerator nextObject]) != nil)
      [controller noteNewRecentDocumentURL: url];
  }
#endif
  [menu update];
  [saved release];
}

void
testSaveActiveFile (YCodeProject *project, NSString *directory)
{
  YCodeEditorController *editor = [project editorController];
  NSString *firstPath =
      [directory stringByAppendingPathComponent: @"Save First.m"];
  NSString *secondPath =
      [directory stringByAppendingPathComponent: @"Save Second.m"];
  NSString *original = @"// original\n";
  [original writeToFile: firstPath
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  [original writeToFile: secondPath
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  testAssert ([editor openFile: firstPath] && [editor openFile: secondPath],
              @"Open source files for Save regression");
  YCodeEditorDocument *first = [editor documentForFilePath: firstPath];
  YCodeEditorDocument *second = [editor documentForFilePath: secondPath];
  [first insertText: @"// first edit\n" atLocation: 0];
  [second insertText: @"// second edit\n" atLocation: 0];
  [editor setCurrentDocument: first];
  YCodeWindowController *window =
      [[project windowControllers] objectAtIndex: 0];
  [[window window] makeKeyAndOrderFront: nil];
  testAssert ([[NSDocumentController sharedDocumentController] currentDocument]
                  == project,
              @"Save resolves the project belonging to the active window");
  NSString *projectFile = [[project projectPath]
      stringByAppendingPathComponent: @"project.pbxproj"];
  NSData *projectBefore = [NSData dataWithContentsOfFile: projectFile];
  [project updateChangeCount: NSChangeDone];
  NSMenuItem *save = (NSMenuItem *)[[[[NSApp mainMenu] itemWithTitle: @"File"]
      submenu] itemWithTitle: @"Save"];
  testAssert (save != nil && [[save keyEquivalent] isEqual: @"s"]
                  && sel_isEqual ([save action], @selector (saveDocument:)),
              @"File Save and its shortcut invoke the same action");
  [NSApp sendAction: [save action] to: [save target] from: save];
  NSString *written = [NSString stringWithContentsOfFile: firstPath
                                                encoding: NSUTF8StringEncoding
                                                   error: NULL];
  testAssert (
      [written isEqual: [first content]] && ![first isModified],
      @"File Save writes the active editor contents and clears its modified flag");
  testAssert ([[NSString stringWithContentsOfFile: secondPath
                                         encoding: NSUTF8StringEncoding
                                            error: NULL] isEqual: original]
                  && [second isModified],
              @"Saving one source tab leaves the other tab's edits unsaved");
  testAssert (
      [projectBefore isEqual: [NSData dataWithContentsOfFile: projectFile]] &&
          [project isDocumentEdited],
      @"Saving a source file does not save or clear pending project changes");
  [editor setCurrentDocument: second];
  [NSApp sendAction: [save action] to: [save target] from: save];
  testAssert (
      [[NSString stringWithContentsOfFile: secondPath
                                 encoding: NSUTF8StringEncoding
                                    error: NULL] isEqual: [second content]]
          && ![second isModified],
      @"Save follows the selected source tab");
  // Keep cleanup independent of a failed Save assertion, without opening a modal prompt.
  [first setModified: NO];
  [second setModified: NO];
  RETAIN (first);
  [editor closeFile: firstPath];
  testAssert ([first editorController] == nil,
              @"A closed tab clears its non-owning editor reference");
  RELEASE (first);
  [editor closeFile: secondPath];
  [project updateChangeCount: NSChangeCleared];
}

static NSUInteger
buildReferenceCount (YCodeProject *project, PBXFileReference *reference)
{
  NSUInteger count = 0;
  {
    NSEnumerator *targetEnumerator =
        [[[project project] targets] objectEnumerator];
    PBXTarget *target;
    while ((target = [targetEnumerator nextObject]) != nil)
      {
        NSEnumerator *phaseEnumerator =
            [[target buildPhases] objectEnumerator];
        PBXBuildPhase *phase;
        while ((phase = [phaseEnumerator nextObject]) != nil)
          {
            NSEnumerator *fileEnumerator = [[phase files] objectEnumerator];
            PBXBuildFile *file;
            while ((file = [fileEnumerator nextObject]) != nil)
              if ([file fileRef] == reference)
                count++;
          }
      }
  }
  return count;
}

@interface YCodeProjectNavigatorController (RemovalTesting)
- (BOOL) canRemoveItem: (YCodeProjectNavigatorItem *)item;
- (NSString *) trashPathForItem: (YCodeProjectNavigatorItem *)item;
- (BOOL) isFilesystemItem: (YCodeProjectNavigatorItem *)item;
- (BOOL) movePathToDesktopTrash: (NSString *)path error: (NSString **)error;
@end

@interface YCodeTrashTestNavigator : YCodeProjectNavigatorController
{
@public
  NSString *trashExecutable;
}

@end

@implementation YCodeTrashTestNavigator
- (NSString *) gioTrashExecutable
{
  return trashExecutable;
}

@end

void
testDesktopTrash (NSString *directory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  YCodeTrashTestNavigator *navigator
      = AUTORELEASE ([[YCodeTrashTestNavigator alloc] init]);
  NSString *error = nil;
  testAssert (![navigator movePathToDesktopTrash: @"unused" error: &error] &&
                  [error length] > 0,
              @"Missing trash service reports an actionable error");
  NSString *script = [directory stringByAppendingPathComponent: @"fake gio"];
  navigator->trashExecutable = script;
  NSString *source
      = @"#!/bin/sh\n[ \"$#\" = 3 ] && [ \"$1\" = trash ] && [ \"$2\" = -- ] && [ \"$3\" = 'file with spaces; $literal' ]\n";
  [source writeToFile: script
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  [[NSFileManager defaultManager]
      setAttributes: [NSDictionary
                        dictionaryWithObject: [NSNumber numberWithInt: 0700]
                                      forKey: NSFilePosixPermissions]
       ofItemAtPath: script
              error: NULL];
  testAssert ([navigator movePathToDesktopTrash: @"file with spaces; $literal"
                                          error: &error],
              @"Trash passes paths literally as a single argument");
  [@"#!/bin/sh\nprintf 'Trash permission denied' >&2\nexit 1\n"
      writeToFile: script
       atomically: NO
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert (![navigator movePathToDesktopTrash: @"unused" error: &error] &&
                  [error rangeOfString: @"Trash permission denied"].location
                      != NSNotFound,
              @"Failed trash command preserves its diagnostic");
  [[NSFileManager defaultManager] removeItemAtPath: script error: NULL];
}

void
testGroupRemoval (NSString *directory)
{
  NSString *folder =
      [directory stringByAppendingPathComponent: @"Group With Spaces"];
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: folder
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *path = [folder stringByAppendingPathComponent: @"Keep.m"];
  [@"int keep;" writeToFile: path
                 atomically: YES
                   encoding: NSUTF8StringEncoding
                      error: NULL];
  YCodeProject *document = AUTORELEASE ([YCodeProject new]);
  [document
      setProjectPath: [directory
                         stringByAppendingPathComponent: @"Removal.xcodeproj"]];
  PBXProject *project = AUTORELEASE ([PBXProject new]);
  PBXGroup *root = AUTORELEASE ([PBXGroup new]);
  PBXGroup *group = AUTORELEASE ([PBXGroup new]);
  PBXGroup *nested = AUTORELEASE ([PBXGroup new]);
  PBXGroup *products = AUTORELEASE ([PBXGroup new]);
  PBXFileReference *file
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"Keep.m"]);
  PBXFileReference *shared
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"Shared.m"]);
  [group setPath: @"Group With Spaces"];
  [nested setChildren: [NSMutableArray arrayWithObjects: file, shared, nil]];
  [group setChildren: [NSMutableArray arrayWithObject: nested]];
  [root setChildren: [NSMutableArray
                        arrayWithObjects: group, products, shared, nil]];
  [project setMainGroup: root];
  [project setProductRefGroup: products];
  PBXNativeTarget *target = AUTORELEASE ([PBXNativeTarget new]);
  PBXSourcesBuildPhase *phase = AUTORELEASE ([PBXSourcesBuildPhase new]);
  PBXBuildFile *buildFile = AUTORELEASE ([PBXBuildFile new]);
  PBXBuildFile *sharedBuildFile = AUTORELEASE ([PBXBuildFile new]);
  [buildFile setFileRef: file];
  [sharedBuildFile setFileRef: shared];
  [phase setFiles: [NSMutableArray
                      arrayWithObjects: buildFile, sharedBuildFile, nil]];
  [target setBuildPhases: [NSMutableArray arrayWithObject: phase]];
  [target
      setFileSystemSynchronizedGroups: [NSMutableArray arrayWithObject: nested]];
  [project setTargets: [NSMutableArray arrayWithObject: target]];
  [document setProject: project];
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  [navigator projectDidChange];
  YCodeProjectNavigatorItem *item = [navigator itemForObject: group];
  testAssert ([navigator canRemoveItem: item],
              @"Ordinary groups support removal");
  testAssert ([[navigator trashPathForItem: item] isEqual: folder],
              @"Trash uses the group's directory including spaces");
  testAssert ([navigator trashPathForItem: [navigator itemForObject: nested]]
                  == nil,
              @"Pathless groups never trash their parent directory");
  testAssert (
      ![navigator canRemoveItem: [navigator itemForObject: root]]
          && ![navigator canRemoveItem: [navigator itemForObject: products]],
      @"Root and Products groups are protected");
  [group setPath: @"."];
  testAssert ([navigator trashPathForItem: item] == nil,
              @"Project directory cannot be trashed through a group");
  [group setPath: @"Group With Spaces"];
  NSOutlineView *outline
      = AUTORELEASE ([[NSClassFromString (@"YCodeNavigatorOutlineView") alloc]
          initWithFrame: NSMakeRect (0, 0, 300, 300)]);
  NSTableColumn *column
      = AUTORELEASE ([[NSTableColumn alloc] initWithIdentifier: @"name"]);
  [outline addTableColumn: column];
  [outline setOutlineTableColumn: column];
  [navigator setOutlineView: outline];
  [outline reloadData];
  [outline expandItem: nil expandChildren: YES];
  NSInteger row = [outline rowForItem: [navigator itemForObject: group]];
  testAssert (row >= 0, @"Group is available for keyboard removal");
  if (row >= 0)
    {
      [outline selectRowIndexes: [NSIndexSet indexSetWithIndex: row]
           byExtendingSelection: NO];
      answerCloseAlert (NSAlertSecondButtonReturn);
      [outline performSelector: @selector (delete:) withObject: nil];
      testAssert ([[root children] containsObject: group] &&
                      [manager fileExistsAtPath: path],
                  @"Cancel preserves the group and its directory");
      answerCloseAlert (NSAlertFirstButtonReturn);
      [outline performSelector: @selector (delete:) withObject: nil];
    }
  [navigator setOutlineView: nil];
  testAssert (
      ![[root children] containsObject: group] && [document isDocumentEdited],
      @"Removing a group detaches its subtree and marks the project changed");
  testAssert (
      [[phase files] count] == 1 &&
          [[phase files] containsObject: sharedBuildFile],
      @"Group removal cleans nested build entries and preserves shared references");
  testAssert ([[target fileSystemSynchronizedGroups] count] == 0,
              @"Group removal clears target synchronized-group membership");
  testAssert ([manager fileExistsAtPath: path],
              @"Removing a directory-backed group preserves files on disk");
  [document updateChangeCount: NSChangeCleared];
  [document removeGroupFromProject: group];
  [document removeGroupFromProject: root];
  [document removeGroupFromProject: products];
  testAssert (![document isDocumentEdited],
              @"Repeated and protected group removals are no-ops");
}

void
testProjectFileMembership (YCodeProject *project, NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *source =
      [directory stringByAppendingPathComponent: @"Added Source.cc"];
  NSString *nestedDirectory =
      [directory stringByAppendingPathComponent: @"Nested Folder"];
  NSString *nestedSource =
      [nestedDirectory stringByAppendingPathComponent: @"Added Source.cc"];
  [manager createDirectoryAtPath: nestedDirectory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"int value;\n" writeToFile: source
                    atomically: YES
                      encoding: NSUTF8StringEncoding
                         error: NULL];
  [@"int nestedValue;\n" writeToFile: nestedSource
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
  PBXGroup *mainGroup = [[project project] mainGroup];
  NSUInteger originalCount = [[mainGroup children] count];
  [project addFilesToProject: [NSArray arrayWithObjects: source, source, nil]];
  testAssert (
      [project isDocumentEdited] &&
          [[mainGroup children] count] == originalCount + 1,
      @"Adding a file marks the project modified and avoids duplicates in one operation");
  PBXFileReference *reference = [[[mainGroup children] lastObject] retain];
  testAssert (
      [[reference path] isEqual: @"Added Source.cc"] &&
          [[reference sourceTree] isEqual: @"SOURCE_ROOT"],
      @"Files inside the project use portable source-root-relative references");
  testAssert (buildReferenceCount (project, reference) > 0,
              @"Added C++ files enter the sources build phase");
  [project updateChangeCount: NSChangeCleared];
  [project addFilesToProject: [NSArray arrayWithObject: @"./Added Source.cc"]];
  testAssert (
      ![project isDocumentEdited] &&
          [[mainGroup children] count] == originalCount + 1,
      @"Adding the same file through a relative path is a clean no-op");
  testAssert ([project addGroupToProject: @"Membership Group"] &&
                  [project isDocumentEdited],
              @"Adding a group also marks the project modified");
  PBXGroup *nested = [[mainGroup children] lastObject];
  [nested setPath: @"Nested Folder"];
  [nested setSourceTree: @"SOURCE_ROOT"];
  PBXFileReference *nestedReference = AUTORELEASE (
      [[PBXFileReference alloc] initWithPath: @"Added Source.cc"]);
  [nested setChildren: [NSMutableArray arrayWithObject: nestedReference]];
  // The same reference may appear in several build phases; removal must clean all of them.
  PBXTarget *target = [[[project project] targets] objectAtIndex: 0];
  {
    NSEnumerator *phaseEnumerator = [[target buildPhases] objectEnumerator];
    PBXBuildPhase *phase;
    while ((phase = [phaseEnumerator nextObject]) != nil)
      {
        if (![phase files])
          [phase setFiles: [NSMutableArray array]];
        PBXBuildFile *file = AUTORELEASE ([[PBXBuildFile alloc] init]);
        [file setFileRef: nestedReference];
        [[phase files] addObject: file];
      }
  }
  testAssert ([project saveProjectToPath: [project projectPath]]
                  && ![project isDocumentEdited],
              @"Successful project save clears the project modified state");
  YCodeProject *reopened = [YCodeProject new];
  testAssert ([reopened readFromURL: [project fileURL]
                             ofType: @"YCodeXcodeProjectType"
                              error: NULL],
              @"Reopen the project after adding files");
  PBXFileReference *savedReference =
      [[[[reopened project] mainGroup] children] objectAtIndex: originalCount];
  testAssert ([[savedReference path] isEqual: @"Added Source.cc"]
                  && buildReferenceCount (reopened, savedReference) > 0,
              @"Added file and its build membership survive save and reload");
  [reopened close];
  [reopened release];
  [project removeFilesFromProject:
               [NSArray arrayWithObject: @"Nested Folder/Added Source.cc"]];
  testAssert (
      [project isDocumentEdited] && [[nested children] count] == 0
          && buildReferenceCount (project, nestedReference) == 0,
      @"Removing a nested file updates its group and every build phase");
  testAssert (
      [[mainGroup children] containsObject: reference] &&
          [manager fileExistsAtPath: nestedSource],
      @"Removal preserves the source on disk and same-named files in other groups");
  NSString *badDestination =
      [directory stringByAppendingPathComponent: @"Not A Directory.xcodeproj"];
  [@"blocked" writeToFile: badDestination
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: NULL];
  testAssert (![project saveProjectToPath: badDestination] &&
                  [project isDocumentEdited],
              @"Failed project saves retain the modified state");
  YCodeProjectNavigatorController *navigator = [project navigatorController];
  [navigator expandItem: [navigator itemForObject: mainGroup]];
  [navigator selectItem: [navigator itemForObject: reference]];
  answerCloseAlert (NSAlertFirstButtonReturn);
  [navigator deleteItem: nil];
  testAssert (
      ![[mainGroup children] containsObject: reference] &&
          [manager fileExistsAtPath: source],
      @"Navigator Remove File changes the project without deleting the disk file");
  NSMenuItem *saveProject
      = (NSMenuItem *)[[[[NSApp mainMenu] itemWithTitle: @"File"] submenu]
          itemWithTitle: @"Save Project"];
  testAssert (
      saveProject != nil,
      @"A separate Save Project action is available with an editor tab open");
  [NSApp sendAction: [saveProject action]
                 to: [saveProject target]
               from: saveProject];
  testAssert (
      ![project isDocumentEdited],
      @"Save Project persists membership changes while a source tab is open");
  reopened = [YCodeProject new];
  testAssert ([reopened readFromURL: [project fileURL]
                             ofType: @"YCodeXcodeProjectType"
                              error: NULL],
              @"Reopen project after removal");
  NSDictionary *archive = [NSDictionary
      dictionaryWithContentsOfFile:
          [[project projectPath]
              stringByAppendingPathComponent: @"project.pbxproj"]];
  {
    NSEnumerator *objectEnumerator =
        [[[archive objectForKey: @"objects"] allValues] objectEnumerator];
    NSDictionary *object;
    while ((object = [objectEnumerator nextObject]) != nil)
      testAssert (
          ![[object objectForKey: @"path"] isEqual: @"Added Source.cc"],
          @"Removed file references are absent from the serialized project");
  }
  [reopened close];
  [reopened release];
  [project removeFilesFromProject: [NSArray arrayWithObject: source]];
  testAssert (![project isDocumentEdited],
              @"Removing a missing project reference is a clean no-op");
  [reference release];
}
