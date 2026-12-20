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

@interface YCodeThumbnailTestNavigator : YCodeProjectNavigatorController
{
  NSUInteger _thumbnailRequests;
}

- (NSUInteger) thumbnailRequests;
@end

@implementation YCodeThumbnailTestNavigator
- (void) updateThumbnailForItem: (YCodeProjectNavigatorItem *)item
{
  _thumbnailRequests++;
  [super updateThumbnailForItem: item];
}

- (NSUInteger) thumbnailRequests
{
  return _thumbnailRequests;
}

@end

void
testNavigatorFolderOrder (void)
{
  YCodeProject *document = [[YCodeProject alloc] init];
  PBXProject *project = AUTORELEASE ([PBXProject new]);
  PBXGroup *root = AUTORELEASE ([PBXGroup new]);
  PBXGroup *first = AUTORELEASE ([PBXGroup new]);
  PBXGroup *second = AUTORELEASE ([PBXGroup new]);
  PBXGroup *nested = AUTORELEASE ([PBXGroup new]);
  PBXFileReference *a
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"a.c"]);
  PBXFileReference *b
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"b.c"]);
  PBXFileReference *c
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"c.c"]);
  [first setName: @"Z Sources"];
  [second setName: @"Y Resources"];
  [nested setName: @"Nested"];
  NSMutableArray *original =
      [NSMutableArray arrayWithObjects: a, first, b, second, nil];
  [root setChildren: original];
  [first setChildren: [NSMutableArray arrayWithObjects: c, nested, nil]];
  [project setMainGroup: root];
  [document setProject: project];
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  [navigator projectDidChange];
  NSArray *expected = [NSArray arrayWithObjects: first, second, a, b, nil];
  NSUInteger pass;
  for (pass = 0; pass < 2; pass++)
    {
      NSArray *items = [[navigator itemForObject: root] children];
      testAssert (
          [[items valueForKey: @"representedObject"] isEqual: expected],
          @"Navigator puts folders before files and preserves order within each kind");
      testAssert ([[[[navigator itemForObject: first] children]
                      valueForKey: @"representedObject"]
                      isEqual: [NSArray arrayWithObjects: nested, c, nil]],
                  @"Navigator puts folders first inside nested groups too");
      testAssert (
          [[root children]
              isEqual: [NSArray arrayWithObjects: a, first, b, second, nil]],
          @"Navigator sorting does not reorder the stored project");
      [navigator projectDidChange];
    }
  [navigator setProject: nil];
  [document release];
}

void
testNavigatorContextMenu (YCodeProject *project)
{
  YCodeProjectNavigatorController *navigator = [project navigatorController];
  NSMenu *menu = [[navigator outlineView] menu];
  BOOL current = menu != nil && menu == [navigator contextMenu];
  testAssert (current,
              @"Navigator context menu follows the project's controller");
  if (!current)
    return; // Do not message a stale menu's deallocated targets.
  NSEnumerator *items = [[menu itemArray] objectEnumerator];
  NSMenuItem *item;
  while ((item = [items nextObject]) != nil)
    {
      if (![item isSeparatorItem])
        testAssert ([item target] == navigator,
                    @"Navigator menu actions target the live controller");
    }
  [menu update];
  testAssert (
      [[menu itemAtIndex: 0] isEnabled] == [project isDirectoryProject],
      @"Context menu validates Refresh Folder against the current project");
}

void
testMakefileOpening (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  YCodeDocumentController *controller =
      [YCodeDocumentController sharedDocumentController];
  NSEnumerator *names =
      [[NSArray arrayWithObjects: @"GNUmakefile", @"makefile", @"Makefile", nil]
          objectEnumerator];
  NSString *name;
  while ((name = [names nextObject]) != nil)
    {
      NSString *directory = [temporaryDirectory
          stringByAppendingPathComponent: [@"Direct Makefile With Spaces "
                                             stringByAppendingString: name]];
      [manager createDirectoryAtPath: directory
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
      NSString *path = [directory stringByAppendingPathComponent: name];
      NSString *contents = @"all:\n\t@echo direct-makefile-build\n";
      [contents writeToFile: path
                 atomically: YES
                   encoding: NSUTF8StringEncoding
                      error: NULL];
      NSError *error = nil;
      NSURL *url = [NSURL fileURLWithPath: path];
      NSURL *folderURL = [NSURL fileURLWithPath: directory];
      YCodeProject *project =
          [controller openDocumentWithContentsOfURL: url
                                            display: YES
                                              error: &error];
      testAssert (project != nil && error == nil &&
                      [project isDirectoryProject],
                  @"Open a makefile directly as a directory project");
      if (project == nil)
        continue;
      testAssert (
          [[project fileURL] isEqual: folderURL] &&
              [[project projectDirectoryPath] isEqual: directory] &&
              [[project windowControllers] count] > 0,
          @"Direct makefile opening displays a window rooted at the containing folder");
      testAssert ([controller openDocumentWithContentsOfURL: folderURL
                                                    display: YES
                                                      error: &error]
                          == project
                      && [controller openDocumentWithContentsOfURL: url
                                                           display: YES
                                                             error: &error]
                             == project,
                  @"Opening the folder and makefile reuses the same project");
      YCodeBuildSystem *build = [project buildSystem];
      testAssert ([build build],
                  @"Start a build after opening a makefile directly");
      waitForBuild (build, NO);
      testAssert (
          [[build buildOutput] rangeOfString: @"direct-makefile-build"].location
              != NSNotFound,
          @"Direct makefile project builds in its containing directory");
      testAssert ([[NSString stringWithContentsOfFile: path
                                             encoding: NSUTF8StringEncoding
                                                error: NULL] isEqual: contents],
                  @"Opening and building preserves the original makefile");
      [project close];
    }
  NSString *unsupported =
      [temporaryDirectory stringByAppendingPathComponent: @"Not A Project.txt"];
  [@"plain text" writeToFile: unsupported
                  atomically: YES
                    encoding: NSUTF8StringEncoding
                       error: NULL];
  NSError *error = nil;
  testAssert (
      [controller
          openDocumentWithContentsOfURL: [NSURL fileURLWithPath: unsupported]
                                display: YES
                                  error: &error]
              == nil
          && error != nil,
      @"Unsupported project selections report an error");
}

static YCodeProjectNavigatorItem *
directoryItem (YCodeProjectNavigatorController *navigator,
               YCodeProjectNavigatorItem *parent, NSString *path)
{
  if ([[navigator resolvedPathForNavigatorItem: parent] isEqual: path])
    return parent;
  NSEnumerator *children = [[parent children] objectEnumerator];
  YCodeProjectNavigatorItem *child;
  while ((child = [children nextObject]) != nil)
    {
      YCodeProjectNavigatorItem *found
          = directoryItem (navigator, child, path);
      if (found)
        return found;
    }
  return nil;
}

void
testSynchronizedNavigator (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [temporaryDirectory
      stringByAppendingPathComponent: @"Synchronized Project"];
  NSString *package =
      [root stringByAppendingPathComponent: @"Example.xcodeproj"];
  NSString *sources = [root stringByAppendingPathComponent: @"Sources/Nested"];
  [manager createDirectoryAtPath: package
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager createDirectoryAtPath: sources
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *source = [sources stringByAppendingPathComponent: @"Example.m"];
  [@"int example;\n" writeToFile: source
                      atomically: YES
                        encoding: NSUTF8StringEncoding
                           error: NULL];
  NSString *projectFile =
      [package stringByAppendingPathComponent: @"project.pbxproj"];
  [@"{ archiveVersion = 1; objectVersion = 77; objects = { ROOT = { isa = PBXProject; mainGroup = MAIN; targets = (); }; MAIN = { isa = PBXGroup; children = (SYNC); sourceTree = \"<group>\"; }; SYNC = { isa = PBXFileSystemSynchronizedRootGroup; path = Sources; sourceTree = SOURCE_ROOT; }; }; rootObject = ROOT; }"
      writeToFile: projectFile
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  NSString *workingDirectory = [manager currentDirectoryPath];
  YCodeProject *document = [[YCodeProject alloc] init];
  testAssert (
      [document readFromURL: [NSURL fileURLWithPath: package]
                     ofType: @"YCodeXcodeProjectType"
                      error: NULL],
      @"Load filesystem-synchronized Xcode project from another working directory");
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  [navigator projectDidChange];
  YCodeProjectNavigatorItem *tree = [[navigator rootItems] objectAtIndex: 0];
  YCodeProjectNavigatorItem *item = directoryItem (navigator, tree, source);
  testAssert (
      item != nil &&
          [[item representedObject] isKindOfClass: [PBXFileReference class]],
      @"Synchronized folders expose nested source references in the navigator");
  testAssert ([[document editorController]
                  openFile: [navigator resolvedFilePathForNavigatorItem: item]],
              @"Synchronized source opens using its project-relative path");
  testAssert (
      [[manager currentDirectoryPath] isEqual: workingDirectory],
      @"Loading synchronized folders leaves the process working directory unchanged");
  PBXGroup *group =
      [[[[document project] mainGroup] children] objectAtIndex: 0];
  testAssert (
      [[[navigator itemForObject: group] displayName] isEqual: @"Sources"],
      @"Unnamed synchronized folder displays its directory name");
  testAssert (
      [[group children] count] == 0,
      @"Navigator discovery does not add references to the serialized group");
  NSString *added = [sources stringByAppendingPathComponent: @"Added.h"];
  [@"/* added */" writeToFile: added
                   atomically: YES
                     encoding: NSUTF8StringEncoding
                        error: NULL];
  [manager removeItemAtPath: source error: NULL];
  [navigator projectDidChange];
  tree = [[navigator rootItems] objectAtIndex: 0];
  testAssert (
      directoryItem (navigator, tree, added) != nil
          && directoryItem (navigator, tree, source) == nil,
      @"Refreshing synchronized navigator discovers additions and removals");
  testAssert ([document saveProjectToPath: package],
              @"Save synchronized project");
  NSDictionary *saved =
      [NSDictionary dictionaryWithContentsOfFile: projectFile];
  NSEnumerator *objects =
      [[[saved objectForKey: @"objects"] allValues] objectEnumerator];
  NSDictionary *object;
  BOOL found = NO;
  while ((object = [objects nextObject]) != nil)
    {
      if ([[object objectForKey: @"isa"]
              isEqual: @"PBXFileSystemSynchronizedRootGroup"])
        {
          found = YES;
          testAssert (
              [[object objectForKey: @"path"] isEqual: @"Sources"] &&
                  [[object objectForKey: @"children"] count] == 0,
              @"Saving preserves the dynamic folder and its relative path");
        }
      testAssert (![[object objectForKey: @"path"] isEqual: @"Added.h"],
                  @"Saving does not serialize discovered navigator files");
    }
  testAssert (found, @"Saved project retains its synchronized group type");
  [document close];
  [document release];
}

static YCodeProjectNavigatorItem *
waitForDirectoryItem (YCodeProject *project, NSString *path, BOOL present)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 3];
  YCodeProjectNavigatorController *navigator = [project navigatorController];
  YCodeProjectNavigatorItem *item;
  do
    {
      item = directoryItem (navigator, [[navigator rootItems] objectAtIndex: 0],
                            path);
      if ((item != nil) == present)
        return item;
      [[NSRunLoop currentRunLoop]
          runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }
  while ([deadline timeIntervalSinceNow] > 0);
  return item;
}

void
testFileWatchingPreference (NSString *temporaryDirectory)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved = [[defaults objectForKey: @"YCodeFileWatchingEnabled"] retain];
  [defaults removeObjectForKey: @"YCodeFileWatchingEnabled"];
  testAssert ([YCodePreferences fileWatchingEnabled],
              @"File watching defaults to enabled");
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [temporaryDirectory
      stringByAppendingPathComponent: @"Watching Preference"];
  [manager createDirectoryAtPath: root
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *file = [root stringByAppendingPathComponent: @"existing.txt"];
  [@"original" writeToFile: file
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  YCodeProject *project = [YCodeProject new];
  [project readFromURL: [NSURL fileURLWithPath: root]
                ofType: @"YCodeMakeProjectType"
                 error: NULL];
  YCodeEditorController *editor = [project editorController];
  [editor openFile: file];
  testAssert ([[project valueForKey: @"directoryWatchers"] count] > 0 &&
                  [[editor valueForKeyPath: @"_monitor.fileWatchers"] count]
                      > 0,
              @"Default preference starts directory and editor watchers");
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPopUpButton *groups =
      [app valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [groups selectItemAtIndex: 1];
  [groups sendAction: [groups action] to: [groups target]];
  NSButton *checkbox =
      [app valueForKeyPath: @"_preferencesController._fileWatchingCheckbox"];
  testAssert ([checkbox state] == NSOnState
                  && ![[checkbox superview] isHidden],
              @"Editor preferences exposes file watching enabled by default");
  [checkbox performClick: nil];
  testAssert (
      ![YCodePreferences fileWatchingEnabled]
          && ![defaults boolForKey: @"YCodeFileWatchingEnabled"] &&
          [[project valueForKey: @"directoryWatchers"] count] == 0 &&
          [[editor valueForKeyPath: @"_monitor.fileWatchers"] count] == 0,
      @"Disabling file watching saves the setting and stops both kinds of watcher");
  NSString *added = [root stringByAppendingPathComponent: @"added.txt"];
  [@"new" writeToFile: added
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  [@"external" writeToFile: file
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.3]];
  testAssert (
      waitForDirectoryItem (project, added, NO) == nil &&
          [[[editor currentDocument] content] isEqual: @"original"],
      @"Disabled watchers leave the navigator and open file unchanged");
  YCodeProject *disabledProject = [YCodeProject new];
  [disabledProject readFromURL: [NSURL fileURLWithPath: root]
                        ofType: @"YCodeMakeProjectType"
                         error: NULL];
  [[disabledProject editorController] openFile: file];
  testAssert (
      waitForDirectoryItem (disabledProject, added, YES) != nil &&
          [[disabledProject valueForKey: @"directoryWatchers"] count] == 0 &&
          [[[disabledProject editorController]
              valueForKeyPath: @"_monitor.fileWatchers"] count]
              == 0,
      @"Projects opened with watching disabled still load files without creating watchers");
  [disabledProject close];
  [checkbox performClick: nil];
  testAssert (
      waitForDirectoryItem (project, added, YES) != nil &&
          [[[editor currentDocument] content] isEqual: @"external"] &&
          [[project valueForKey: @"directoryWatchers"] count] > 0 &&
          [[editor valueForKeyPath: @"_monitor.fileWatchers"] count] > 0,
      @"Reenabling watching catches up folder and editor changes immediately");
  testAssert ([[disabledProject valueForKey: @"directoryWatchers"] count] == 0
                  && [[[disabledProject editorController]
                         valueForKeyPath: @"_monitor.fileWatchers"] count]
                         == 0,
              @"Changing the preference does not restart closed projects");
  [disabledProject release];
  [project close];
  [project release];
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"] close];
  [app release];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeFileWatchingEnabled"];
  else
    [defaults removeObjectForKey: @"YCodeFileWatchingEnabled"];
  [saved release];
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeFileWatchingPreferencesDidChangeNotification
                    object: nil];
}

void
testDirectoryWatching (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root =
      [temporaryDirectory stringByAppendingPathComponent: @"Watched Folder"];
  NSString *nested = [root stringByAppendingPathComponent: @"Nested"];
  [manager createDirectoryAtPath: nested
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *existing = [nested stringByAppendingPathComponent: @"existing.txt"];
  [@"existing" writeToFile: existing
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  YCodeProject *project = [[YCodeProject alloc] init];
  testAssert ([project readFromURL: [NSURL fileURLWithPath: root]
                            ofType: @"YCodeMakeProjectType"
                             error: NULL],
              @"Open a directory without editor tabs for monitoring");
  YCodeProjectNavigatorController *navigator = [project navigatorController];
  NSOutlineView *outline =
      [[NSOutlineView alloc] initWithFrame: NSMakeRect (0, 0, 300, 400)];
  NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier: @"files"];
  [outline addTableColumn: column];
  [outline setOutlineTableColumn: column];
  [column release];
  [navigator setOutlineView: outline];
  [outline expandItem: [navigator itemForObject: [[project project] mainGroup]]];
  [outline expandItem: waitForDirectoryItem (project, nested, YES)];
  [navigator selectItem: waitForDirectoryItem (project, existing, YES)];
  NSString *added = [nested stringByAppendingPathComponent: @"added.txt"];
  [@"new" writeToFile: added
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  testAssert (
      waitForDirectoryItem (project, added, YES) != nil,
      @"Navigator automatically discovers additions in existing subfolders");
  testAssert (
      [outline isItemExpanded: waitForDirectoryItem (project, nested, YES)],
      @"Directory refresh preserves expanded folders");
  testAssert ([[navigator resolvedFilePathForNavigatorItem:
                              [outline itemAtRow: [outline selectedRow]]]
                  isEqual: existing],
              @"Directory refresh preserves the selected file");
  NSString *renamed = [nested stringByAppendingPathComponent: @"renamed.txt"];
  [manager moveItemAtPath: added toPath: renamed error: NULL];
  testAssert (waitForDirectoryItem (project, renamed, YES) != nil
                  && waitForDirectoryItem (project, added, NO) == nil,
              @"Navigator automatically reflects file renames");
  [manager removeItemAtPath: renamed error: NULL];
  testAssert (waitForDirectoryItem (project, renamed, NO) == nil,
              @"Navigator automatically removes deleted files");
  NSString *newFolder = [root stringByAppendingPathComponent: @"New Folder"];
  [manager createDirectoryAtPath: newFolder
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  testAssert (waitForDirectoryItem (project, newFolder, YES) != nil,
              @"Navigator discovers new folders");
  NSString *newFile = [newFolder stringByAppendingPathComponent: @"later.txt"];
  [@"later" writeToFile: newFile
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  testAssert (waitForDirectoryItem (project, newFile, YES) != nil,
              @"New folders are watched for subsequent additions");
  [manager removeItemAtPath: newFolder error: NULL];
  testAssert (waitForDirectoryItem (project, newFolder, NO) == nil,
              @"Navigator removes deleted folders");
  testAssert (![project isDocumentEdited],
              @"External directory changes do not dirty the project");
  [project close];
  testAssert ([[project valueForKey: @"directoryWatchers"] count] == 0,
              @"Closing a directory project stops all directory watchers");
  [navigator setOutlineView: nil];
  [outline release];
  [project release];
}

void
testLargeDirectoryWatching (NSString *temporaryDirectory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [temporaryDirectory
      stringByAppendingPathComponent: @"Large Watched Folder"];
  NSUInteger index;
  for (index = 0; index < 160; index++)
    {
      NSString *folder = [root
          stringByAppendingPathComponent: [NSString
                                             stringWithFormat: @"folder-%03lu",
                                                              (unsigned long)
                                                                  index]];
      [manager createDirectoryAtPath: folder
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
    }
  NSString *wide = [root stringByAppendingPathComponent: @"folder-000"];
  for (index = 0; index < 2000; index++)
    [manager
        createFileAtPath: [wide stringByAppendingPathComponent:
                                   [NSString
                                       stringWithFormat: @"file-%04lu.txt",
                                                        (unsigned long)index]]
                contents: [NSData data]
              attributes: nil];
  NSString *imagePath = [root stringByAppendingPathComponent: @"Preview.png"];
  NSBitmapImageRep *bitmap =
      [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                              pixelsWide: 1024
                                              pixelsHigh: 768
                                           bitsPerSample: 8
                                         samplesPerPixel: 4
                                                hasAlpha: YES
                                                isPlanar: NO
                                          colorSpaceName: NSDeviceRGBColorSpace
                                             bytesPerRow: 0
                                            bitsPerPixel: 0];
  memset ([bitmap bitmapData], 128,
          [bitmap bytesPerRow] * [bitmap pixelsHigh]);
  [[bitmap representationUsingType: NSPNGFileType
                        properties: [NSDictionary dictionary]]
      writeToFile: imagePath
       atomically: YES];
  [bitmap release];
  YCodeProject *project = [[YCodeProject alloc] init];
  testAssert (
      [project readFromURL: [NSURL fileURLWithPath: root]
                    ofType: @"YCodeMakeProjectType"
                     error: NULL],
      @"Open more directories than the usual Linux inotify instance limit");
#if defined(__linux__)
  NSDictionary *watchers = [project valueForKey: @"directoryWatchers"];
  testAssert ([watchers count] == 161 &&
                  [[NSSet setWithArray: [watchers allValues]] count] == 1,
              @"All project directories share a single Linux watcher");
#endif
  YCodeProjectNavigatorController *navigator = [project navigatorController];
  NSString *untouchedPath =
      [root stringByAppendingPathComponent: @"folder-000"];
  PBXGroup *untouched = [[waitForDirectoryItem (project, untouchedPath, YES)
      representedObject] retain];
  NSArray *listing = [[untouched children] retain];
  testAssert ([listing count] == 2000,
              @"Wide directories retain every file in the navigator");
  YCodeThumbnailTestNavigator *previews = [YCodeThumbnailTestNavigator new];
  [previews setProject: project];
  testAssert (
      [previews thumbnailRequests] == 0,
      @"Building a navigator does not load previews for undisplayed files");
  YCodeProjectNavigatorItem *preview = directoryItem (
      previews, [[previews rootItems] objectAtIndex: 0], imagePath);
  NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier: @"name"];
  NSCell *cell = [[NSCell alloc] initImageCell: nil];
  [previews outlineView: nil
        willDisplayCell: cell
         forTableColumn: column
                   item: preview];
  [previews outlineView: nil
        willDisplayCell: cell
         forTableColumn: column
                   item: preview];
  testAssert ([previews thumbnailRequests] == 1,
              @"Displaying a row loads its preview once per refresh");
  NSBitmapImageRep *pixels =
      [NSBitmapImageRep imageRepWithData: [[preview icon] TIFFRepresentation]];
  testAssert (
      [pixels pixelsWide] == 16 && [pixels pixelsHigh] == 12 &&
          [[pixels colorAtX: 8 y: 8] alphaComponent] > 0,
      @"Large previews retain only downsampled pixels with their original proportions");

  [cell release];
  [column release];
  [previews release];

  NSString *lastFolder = [root stringByAppendingPathComponent: @"folder-159"];
  NSString *added = [lastFolder stringByAppendingPathComponent: @"added.txt"];
  [@"new" writeToFile: added
           atomically: YES
             encoding: NSUTF8StringEncoding
                error: NULL];
  testAssert (waitForDirectoryItem (project, added, YES) != nil,
              @"Directories beyond the old watcher limit receive updates");
  testAssert (
      [waitForDirectoryItem (project, untouchedPath, YES) representedObject]
              == untouched
          && [untouched children] == listing,
      @"A change in another folder preserves the unchanged directory listing");
  YCodeProjectNavigatorItem *fileItem =
      [waitForDirectoryItem (project, added, YES) retain];
  NSString *second = [lastFolder stringByAppendingPathComponent: @"second.txt"];
  [@"second" writeToFile: second
              atomically: YES
                encoding: NSUTF8StringEncoding
                   error: NULL];
  testAssert (waitForDirectoryItem (project, second, YES) != nil
                  && waitForDirectoryItem (project, added, YES) == fileItem,
              @"Directory updates reuse navigator items for unchanged files");
  NSString *renamed = [root stringByAppendingPathComponent: @"Renamed Folder"];
  [manager moveItemAtPath: lastFolder toPath: renamed error: NULL];
  testAssert (waitForDirectoryItem (
                  project,
                  [renamed stringByAppendingPathComponent: @"added.txt"],
                  YES) != nil
                  && waitForDirectoryItem (project, lastFolder, NO) == nil,
              @"Renaming a watched directory updates its subtree");
  NSString *later = [renamed stringByAppendingPathComponent: @"later.txt"];
  [@"later" writeToFile: later
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  testAssert (waitForDirectoryItem (project, later, YES) != nil,
              @"A renamed directory continues receiving notifications");
  [fileItem release];
  [listing release];
  [untouched release];
  [project close];
  [navigator setOutlineView: nil];
  [project release];
}
