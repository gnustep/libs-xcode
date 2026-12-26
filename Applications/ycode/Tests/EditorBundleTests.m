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
testEditorBundles (void)
{
  NSString *resources = [[NSBundle mainBundle] pathForResource: @"Editors"
                                                        ofType: nil];
  testAssert (resources != nil, @"Editor bundles are packaged with the host");
  YCodeEditorRegistry *registry = [[YCodeEditorRegistry alloc]
      initWithSearchPaths: resources ? [NSArray arrayWithObject: resources]
                                    : [NSArray array]];
  testAssert (
      [[registry editorIdentifiers]
          isEqual: [NSArray arrayWithObjects: @"buildtool", @"image", @"model",
                                            @"sound", @"text", nil]],
      @"Discover the independently loaded editor bundles");
  Class text = [registry editorClassForFilePath: @"Source.m"];
  Class image = [registry editorClassForFilePath: @"Picture.PNG"];
  Class sound = [registry editorClassForFilePath: @"Audio.WAV"];
  testAssert (
      [[text editorIdentifier] isEqual: @"text"] &&
          [[image editorIdentifier] isEqual: @"image"] &&
          [[sound editorIdentifier] isEqual: @"sound"],
      @"Specialized editors beat the text fallback, including uppercase extensions");
  testAssert ([registry editorClassForFilePath: @"Untitled-1"] == text &&
                  [registry editorClassForFilePath: @"README.unknown"] == text,
              @"Untitled and unrecognized files use the text editor");
  testAssert (
      [registry editorClassForFilePath: nil] == Nil
          && ![registry loadBundleAtPath: @"/nonexistent/YcodeEditor.bundle"],
      @"Missing paths and invalid bundles fail safely");
  testAssert (
      [[[NSBundle bundleForClass: text] bundlePath] hasSuffix: @"Text.bundle"] &&
          [[[NSBundle bundleForClass: image] bundlePath]
              hasSuffix: @"Image.bundle"]
          && [[[NSBundle bundleForClass: sound] bundlePath]
              hasSuffix: @"Sound.bundle"],
      @"Editor implementations reside in loadable bundles");
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: @"Picture.PNG"];
  testAssert (
      [document class] == image && [document textView] == nil
          && ![document isEditable] && [document editorView] != nil,
      @"The document factory creates a media view without a temporary text editor");
  [document setModified: YES];
  testAssert (![document isModified],
              @"Read-only editor documents never become dirty");
  [document release];
  [registry release];
  registry = [[YCodeEditorRegistry alloc] initWithSearchPaths: [NSArray array]];
  testAssert (
      [registry editorClassForFilePath: @"Source.m"] == Nil,
      @"An empty registry does not silently create a hard-coded editor");
  [registry release];
}

/* Bundle API declarations let these tests exercise the dynamically loaded editor. */
@interface YCodeEditorDocument (BuildtoolTesting)
- (BOOL) setBuildtoolValue: (id)value
                   forKey: (NSString *)key
                    scope: (NSString *)scope
                    error: (NSString **)error;
- (BOOL) commitDraft;
- (BOOL) commitSource;
- (void) changeMode: (id)sender;
- (void) changeScope: (id)sender;
- (void) choiceChanged: (id)sender;
- (void) resetEntry: (id)sender;
- (void) filterSettings: (id)sender;
- (void) controlTextDidChange: (NSNotification *)notification;
@end

void
testBuildtoolEditor (NSString *directory)
{
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *path =
      [directory stringByAppendingPathComponent: @"buildtool.plist"];
  [@"all:\n\t@true\n"
      writeToFile: [directory stringByAppendingPathComponent: @"GNUmakefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  YCodeProject *project = AUTORELEASE ([[YCodeProject alloc] init]);
  testAssert (
      [project readFromURL: [NSURL fileURLWithPath: directory]
                    ofType: @"YCodeMakeProjectType"
                     error: NULL]
          && [project createBuildtoolConfiguration: NULL] &&
          [[NSDictionary dictionaryWithContentsOfFile: path] count] == 0,
      @"Create an empty buildtool configuration in the project folder");
  NSData *created = [NSData dataWithContentsOfFile: path];
  testAssert (![project createBuildtoolConfiguration: NULL] &&
                  [[NSData dataWithContentsOfFile: path] isEqual: created],
              @"Creating a configuration never replaces an existing file");
  YCodeProject *unsaved = AUTORELEASE ([[YCodeProject alloc] init]);
  testAssert (![unsaved createBuildtoolConfiguration: NULL],
              @"An unsaved project cannot create a buildtool configuration");
  NSString *fixture
      = @"{ buildType = linear; headerPaths = (\"/path with spaces\"); additional = (\"-lparent\"); App = { additional = (\"-lchild\"); }; \"# Comment\" = \"Keep me\"; custom = { nested = (one, two); }; copylibs = YES; }";
  [fixture writeToFile: path
            atomically: YES
              encoding: NSUTF8StringEncoding
                 error: NULL];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id oldSourcePreference =
      [[defaults objectForKey: @"YCodeBuildtoolSourceEnabled"] retain];
  [defaults removeObjectForKey: @"YCodeBuildtoolSourceEnabled"];
  testAssert (![YCodePreferences buildtoolSourceEnabled],
              @"Buildtool Source preference defaults to off");
  AppController *preferences = [AppController new];
  [preferences showPrefPanel: nil];
  NSPopUpButton *groups =
      [preferences valueForKeyPath: @"_preferencesController.preferencesGroup"];
  [groups selectItemWithTitle: @"Editor"];
  [groups sendAction: [groups action] to: [groups target]];
  NSButton *sourceCheckbox = [preferences
      valueForKeyPath: @"_preferencesController.buildtoolSourceCheckbox"];
  testAssert ([sourceCheckbox state] == NSOffState,
              @"Source preference checkbox starts unchecked");
  [sourceCheckbox performClick: nil];
  testAssert ([YCodePreferences buildtoolSourceEnabled],
              @"Source preference checkbox persists the enabled setting");
  [preferences showPrefPanel: nil];
  testAssert ([sourceCheckbox state] == NSOnState,
              @"Reopened preferences reflect the saved Source setting");
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--buildtool-editor-screenshot"])
    {
      NSView *view = [[preferences
          valueForKeyPath: @"_preferencesController.preferencesPanel"]
          contentView];
      [view display];
      NSBitmapImageRep *bitmap =
          [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
      [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: @"/tmp/ycode-buildtool-preferences.png"
           atomically: YES];
    }
  [[preferences valueForKeyPath: @"_preferencesController.preferencesPanel"]
      orderOut: nil];
  [preferences release];
  YCodeEditorDocument *sourceDocument =
      [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert (
      [sourceDocument loadFromFile] &&
          [[sourceDocument valueForKey: @"mode"] indexOfSelectedItem] == 1
          && ![sourceDocument isModified] &&
          [[sourceDocument content] rangeOfString: @"buildType"].location
              != NSNotFound,
      @"Enabled preference opens a clean buildtool editor in Source");
  [sourceDocument release];
  [YCodePreferences setBuildtoolSourceEnabled: NO];
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert (
      [[[document class] editorIdentifier] isEqual: @"buildtool"] &&
          [document loadFromFile] && [document isEditable]
          && ![document isModified],
      @"buildtool.plist opens in the structured editor without changing the file");
  testAssert (
      [[[[YCodeEditorRegistry sharedRegistry]
          editorClassForFilePath: @"Other.plist"] editorIdentifier]
          isEqual: @"text"],
      @"The specialized editor does not capture unrelated property lists");
  testAssert ([[document valueForKey: @"mode"] indexOfSelectedItem] == 0,
              @"Disabled Source preference opens the buildtool form");
  NSView *root = [document editorView];
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 920, 680)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setContentView: root];
  [window orderFront: nil];
  [window display];
  NSPopUpButton *choices = [document valueForKey: @"choices"];
  [choices selectItemWithTitle: @"parallel"];
  [document choiceChanged: choices];
  testAssert ([document isModified] && [document saveToFile],
              @"The build-mode popup changes and saves the setting");
  NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile: path];
  testAssert (
      [[saved objectForKey: @"buildType"] isEqual: @"parallel"] &&
          [[[saved objectForKey: @"headerPaths"] objectAtIndex: 0]
              isEqual: @"/path with spaces"]
          && [[saved objectForKey: @"# Comment"] isEqual: @"Keep me"] &&
          [[saved objectForKey: @"custom"]
              isEqual: [NSDictionary
                          dictionaryWithObject: [NSArray
                                                   arrayWithObjects: @"one",
                                                                    @"two",
                                                                    nil]
                                        forKey: @"nested"]]
          && [[saved objectForKey: @"copylibs"] isEqual: @"YES"],
      @"Form saves preserve paths, unknown dictionaries, comment entries and unsupported keys");
  NSString *error = nil;
  testAssert (![document setBuildtoolValue: @"0"
                                    forKey: @"maxConcurrentOperationCount"
                                     scope: @""
                                     error: &error]
                  && error != nil,
              @"A nonpositive parallel worker limit is rejected");
  testAssert (
      ![document setBuildtoolValue: @"distributed"
                            forKey: @"buildType"
                             scope: @""
                             error: NULL]
          && ![document setBuildtoolValue: @"parallel"
                                   forKey: @"buildType"
                                    scope: @"App"
                                    error: NULL],
      @"Unsupported build modes and ineffective target overrides are rejected");
  testAssert (
      ![document
          setBuildtoolValue: [NSDictionary dictionaryWithObject: @"replacement"
                                                        forKey: @"["]
                     forKey: @"searchReplace"
                      scope: @""
                      error: NULL],
      @"Invalid script replacement regular expressions are rejected");
  testAssert ([document setBuildtoolValue: [NSArray arrayWithObject: @"-lnew"]
                                   forKey: @"additional"
                                    scope: @"App"
                                    error: NULL]
                  && [document saveToFile],
              @"Linker values can be overridden for a target");
  saved = [NSDictionary dictionaryWithContentsOfFile: path];
  testAssert (
      [[saved objectForKey: @"additional"]
          isEqual: [NSArray arrayWithObject: @"-lparent"]]
          && [[[saved objectForKey: @"App"] objectForKey: @"additional"]
              isEqual: [NSArray arrayWithObject: @"-lnew"]],
      @"Target edits replace the local list without altering project values");
  testAssert (
      [document setBuildtoolValue: nil
                           forKey: @"additional"
                            scope: @"App"
                            error: NULL]
          && [document saveToFile] &&
          [[[NSDictionary dictionaryWithContentsOfFile: path]
              objectForKey: @"App"] objectForKey: @"additional"]
              == nil,
      @"Use project value removes the override instead of copying inherited values");
  // Scope filtering and empty searches must not crash or create empty keys.
  NSComboBox *scope = [document valueForKey: @"scopeField"];
  [scope setStringValue: @"App"];
  [document changeScope: scope];
  NSArray *visible = [document valueForKey: @"visibleSettings"];
  testAssert (
      [visible count] == 5,
      @"Target scope exposes only the five implemented linker overrides");
  [scope setStringValue: @""];
  [document changeScope: scope];
  [[document valueForKey: @"settingsTable"]
          selectRowIndexes: [NSIndexSet indexSetWithIndex: 0]
      byExtendingSelection: NO];
  [document resetEntry: nil];
  testAssert ([document saveToFile] &&
                  [[NSDictionary dictionaryWithContentsOfFile: path]
                      objectForKey: @"buildType"]
                      == nil,
              @"Use default removes an explicit value");
  NSTextField *search = [document valueForKey: @"search"];
  [search setStringValue: @"no-such-setting"];
  [document filterSettings: search];
  testAssert (
      [[document valueForKey: @"visibleSettings"] count] == 0 &&
          [document saveToFile],
      @"An empty search leaves the document valid and creates no entries");
  [search setStringValue: @""];
  [document filterSettings: search];
  NSData *before = [NSData dataWithContentsOfFile: path];
  [document setContent: @"{ buildType = parallel; headerPaths = wrong; }"];
  testAssert (
      ![document writeContentsToFile] &&
          [[NSData dataWithContentsOfFile: path] isEqual: before],
      @"Invalid known value types in Source cannot overwrite the file");
  [document setContent: @"{ unfinished = "];
  testAssert (![document writeContentsToFile] &&
                  [[NSData dataWithContentsOfFile: path] isEqual: before],
              @"Malformed source cannot overwrite a valid file");
  [document
      setContent:
          @"{ buildType = parallel; maxConcurrentOperationCount = 3; substitutions = { \"-lremove\" = \"\"; }; }"];
  testAssert ([document saveToFile] && ![document isModified],
              @"Valid source edits save and clear the dirty state");
  [fixture writeToFile: path
            atomically: YES
              encoding: NSUTF8StringEncoding
                 error: NULL];
  [document checkForExternalChanges];
  testAssert (
      [document hasExternalChanges],
      @"External changes are detected even within one timestamp interval");
  testAssert (
      [document loadFromFile] && [document editorView] == root
          && ![document hasExternalChanges],
      @"Reload keeps the editor view stable and clears the external-change state");
  NSPopUpButton *mode = [document valueForKey: @"mode"];
  [mode selectItemAtIndex: 0];
  [document changeMode: mode];
  // Exercise pending invalid form input, rather than just the validation helper.
  NSTableView *settingsTable = [document valueForKey: @"settingsTable"];
  [settingsTable selectRowIndexes: [NSIndexSet indexSetWithIndex: 2]
             byExtendingSelection: NO];
  NSComboBox *field = [document valueForKey: @"field"];
  [field setStringValue: @"-2"];
  [document controlTextDidChange:
                [NSNotification
                    notificationWithName: NSControlTextDidChangeNotification
                                  object: field]];
  before = [NSData dataWithContentsOfFile: path];
  testAssert (
      ![document writeContentsToFile] &&
          [[NSData dataWithContentsOfFile: path] isEqual: before],
      @"Pending invalid form edits block saving without losing the draft");
  [field setStringValue: @"4"];
  testAssert ([document saveToFile] &&
                  [[[NSDictionary dictionaryWithContentsOfFile: path]
                      objectForKey: @"maxConcurrentOperationCount"] intValue]
                      == 4,
              @"Correcting an invalid form value allows saving");
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--buildtool-editor-screenshot"])
    {
      [window display];
      NSBitmapImageRep *bitmap =
          [root bitmapImageRepForCachingDisplayInRect: [root bounds]];
      [root cacheDisplayInRect: [root bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: @"/tmp/ycode-buildtool-editor.png"
           atomically: YES];
    }
  [@"{ broken = " writeToFile: path
                   atomically: YES
                     encoding: NSUTF8StringEncoding
                        error: NULL];
  testAssert (
      [document loadFromFile] && [[document content] isEqual: @"{ broken = "]
          && ![document writeContentsToFile],
      @"A malformed plist opens in Source for repair and is not silently replaced");
  [document setContent: @"{}"];
  testAssert ([document saveToFile],
              @"Malformed files can be repaired in Source");
  // Unknown typed values must survive both form saves and Source previews.
  NSDictionary *typed = [NSDictionary
      dictionaryWithObjectsAndKeys: [NSNumber numberWithBool: YES],
                                   @"customFlag",
                                   [NSDate
                                       dateWithTimeIntervalSince1970: 12345],
                                   @"customDate",
                                   [@"opaque"
                                       dataUsingEncoding: NSUTF8StringEncoding],
                                   @"customData", nil];
  NSData *binary = [NSPropertyListSerialization
      dataWithPropertyList: typed
                    format: NSPropertyListBinaryFormat_v1_0
                   options: 0
                     error: NULL];
  [binary writeToFile: path atomically: YES];
  testAssert ([document loadFromFile],
              @"Binary property lists load in the editor");
  [mode selectItemAtIndex: 0];
  [document changeMode: mode];
  testAssert ([document setBuildtoolValue: @"parallel"
                                   forKey: @"buildType"
                                    scope: @""
                                    error: NULL]
                  && [document saveToFile],
              @"Form changes save binary property lists");
  NSPropertyListFormat format;
  NSDictionary *roundTrip = [NSPropertyListSerialization
      propertyListWithData: [NSData dataWithContentsOfFile: path]
                   options: NSPropertyListImmutable
                    format: &format
                     error: NULL];
  testAssert (
      format == NSPropertyListBinaryFormat_v1_0 &&
          [[roundTrip objectForKey: @"customDate"]
              isEqual: [typed objectForKey: @"customDate"]]
          && [[roundTrip objectForKey: @"customData"]
              isEqual: [typed objectForKey: @"customData"]]
          && [[roundTrip objectForKey: @"customFlag"]
              isKindOfClass: [NSNumber class]],
      @"Form saves retain binary format and unknown data, date and boolean types");
  [mode selectItemAtIndex: 1];
  [document changeMode: mode];
  [document setContent: [document content]];
  testAssert (
      [document saveToFile],
      @"The XML source preview preserves typed values when edited and saved");
  roundTrip = [NSPropertyListSerialization
      propertyListWithData: [NSData dataWithContentsOfFile: path]
                   options: NSPropertyListImmutable
                    format: NULL
                     error: NULL];
  testAssert (
      [[roundTrip objectForKey: @"customDate"]
          isEqual: [typed objectForKey: @"customDate"]]
          && [[roundTrip objectForKey: @"customData"]
              isEqual: [typed objectForKey: @"customData"]],
      @"Source round trips unknown date and data entries without coercion to strings");
  [window orderOut: nil];
  [window release];
  [document release];
  if (oldSourcePreference)
    [defaults setObject: oldSourcePreference
                 forKey: @"YCodeBuildtoolSourceEnabled"];
  else
    [defaults removeObjectForKey: @"YCodeBuildtoolSourceEnabled"];
  [defaults synchronize];
  [oldSourcePreference release];
}

void
testEditorBundleFiles (NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  NSString *path =
      [directory stringByAppendingPathComponent: @"Bundle Preview.PNG"];
  NSBitmapImageRep *bitmap =
      [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                              pixelsWide: 8
                                              pixelsHigh: 8
                                           bitsPerSample: 8
                                         samplesPerPixel: 4
                                                hasAlpha: YES
                                                isPlanar: NO
                                          colorSpaceName: NSDeviceRGBColorSpace
                                             bytesPerRow: 0
                                            bitsPerPixel: 0];
  memset ([bitmap bitmapData], 255,
          [bitmap bytesPerRow] * [bitmap pixelsHigh]);
  NSData *data = [bitmap representationUsingType: NSPNGFileType
                                      properties: [NSDictionary dictionary]];
  [data writeToFile: path atomically: YES];
  [bitmap release];
  YCodeEditorDocument *image =
      [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert (
      [image loadFromFile] && [image isImageDocument] && [image image] != nil
          && [image textView] == nil,
      @"The image bundle decodes images without exposing text editing");
  NSView *view = [image editorView];
  [image setContent: @"must not replace pixels"];
  [image insertText: @"text" atLocation: 0];
  [image setModified: YES];
  testAssert (![image isModified] && [image saveToFile] &&
                  [[NSData dataWithContentsOfFile: path] isEqual: data],
              @"Saving a preview preserves its bytes");
  testAssert ([image reloadFromFile] && [image editorView] == view,
              @"Image reload keeps the root view installed in its tab");
  [@"invalid" writeToFile: path
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: NULL];
  testAssert (![image loadFromFile] && [image textView] == nil,
              @"Invalid images fail without falling back to a text editor");
  [image release];
  path = [directory stringByAppendingPathComponent: @"Bundle Text.txt"];
  [@"original" writeToFile: path
                atomically: YES
                  encoding: NSUTF8StringEncoding
                     error: NULL];
  YCodeEditorDocument *text =
      [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert ([text loadFromFile] && [text isEditable] &&
                  [[text content] isEqual: @"original"],
              @"Text bundle loads UTF-8 files");
  [text setContent: @"changed"];
  [text setModified: YES];
  testAssert (
      [text isModified] && [text saveToFile] && ![text isModified] &&
          [[NSString stringWithContentsOfFile: path
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"changed"],
      @"Text bundle saves changes and clears its dirty state");
  [text release];
}

void
testEditorTabOverflow (void)
{
  NSWindow *window =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 360, 220)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  YCodeEditorTabView *tabs =
      [[YCodeEditorTabView alloc] initWithFrame: NSMakeRect (0, 0, 360, 220)];
  NSUInteger i;
  [window setContentView: tabs];
  for (i = 0; i < 8; i++)
    {
      NSTabViewItem *item = [[NSClassFromString (@"YCodeEditorTabItem") alloc]
          initWithIdentifier: [NSString stringWithFormat: @"file-%lu",
                                                        (unsigned long)i]];
      [item setLabel: [NSString stringWithFormat: @"SourceFile%lu.m",
                                                (unsigned long)i]];
      [tabs addTabViewItem: item];
      RELEASE (item);
    }
  [tabs selectFirstTabViewItem: nil];
  [tabs display];
  NSButton *left = [tabs valueForKey: @"_previousTabsButton"];
  NSButton *right = [tabs valueForKey: @"_nextTabsButton"];
  NSTabViewItem *first = [tabs tabViewItemAtIndex: 0];
  NSTabViewItem *last = [tabs tabViewItemAtIndex: 7];
  testAssert (
      ![left isHidden] && ![right isHidden] && ![left isEnabled] &&
          [right isEnabled],
      @"Overflow tabs show both arrows, with only forward navigation enabled initially");
  testAssert (![[first closeButton] isHidden] && [[last closeButton] isHidden],
              @"Only visible tabs expose their close buttons");
  for (i = 0; i < 8 && [right isEnabled]; i++)
    {
      [right performClick: nil];
      [tabs display];
    }
  testAssert (
      ![right isEnabled] && [left isEnabled] && ![[last closeButton] isHidden]
          && [tabs selectedTabViewItem] == first,
      @"Scrolling reaches the last tab without switching the active file");
  NSRect closeRect = [[last closeButton] frame];
  testAssert ([tabs tabViewItemAtPoint: NSMakePoint (NSMinX (closeRect) - 5,
                                                    NSMidY (closeRect))]
                  == last,
              @"Scrolled tabs remain selectable at their displayed position");
  [left performClick: nil];
  [tabs display];
  testAssert ([right isEnabled],
              @"Left arrow scrolls back toward earlier tabs");
  [tabs selectFirstTabViewItem: nil];
  [tabs display];
  testAssert (![[first closeButton] isHidden] && ![left isEnabled],
              @"Selecting an offscreen file reveals its tab");
  [tabs selectLastTabViewItem: nil];
  [tabs display];
  testAssert (![[last closeButton] isHidden],
              @"Selecting the last file reveals its tab");
  [window setContentSize: NSMakeSize (1800, 220)];
  [tabs display];
  testAssert ([left isHidden] && [right isHidden]
                  && ![[first closeButton] isHidden]
                  && ![[last closeButton] isHidden],
              @"Widening the editor hides navigation and restores all tabs");
  [window setContentSize: NSMakeSize (180, 220)];
  [tabs display];
  testAssert (![right isHidden] && ![[last closeButton] isHidden],
              @"Narrowing the editor keeps the selected tab visible");
  while ([tabs numberOfTabViewItems] > 1)
    [tabs removeTabViewItem: [tabs tabViewItemAtIndex: 0]];
  [tabs display];
  testAssert ([left isHidden] && [right isHidden],
              @"Closing tabs removes arrows when the remaining tabs fit");
  [tabs removeTabViewItem: [tabs tabViewItemAtIndex: 0]];
  [tabs display];
  testAssert ([left isHidden] && [right isHidden],
              @"An empty editor has no tab navigation arrows");
  RELEASE (tabs);
  RELEASE (window);
}

void
testEditorFiles (NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *package =
      [directory stringByAppendingPathComponent: @"Nested.xcodeproj"];
  NSString *sources =
      [directory stringByAppendingPathComponent: @"Sources With Spaces/Nested"];
  NSString *first = [sources stringByAppendingPathComponent: @"Example.h"];
  NSString *second = [directory stringByAppendingPathComponent: @"Example.h"];
  NSString *contents
      = @"{ objects = {"
        @" ROOT = { isa = PBXProject; mainGroup = MAIN; };"
        @" MAIN = { isa = PBXGroup; children = (GROUP); sourceTree = \"<group>\"; };"
        @" GROUP = { isa = PBXGroup; path = \"Sources With Spaces\"; children = (VIRTUAL, MODULE); sourceTree = \"<group>\"; };"
        @" MODULE = { isa = PBXGroup; path = \"Sources With Spaces/Nested\"; children = (SWIFT); sourceTree = SOURCE_ROOT; };"
        @" SWIFT = { isa = PBXFileReference; path = Node.swift; sourceTree = \"<group>\"; };"
        @" VIRTUAL = { isa = PBXGroup; name = Logical; children = (NESTED); sourceTree = \"<group>\"; };"
        @" NESTED = { isa = PBXGroup; path = Nested; children = (FILE, ROOTFILE, ABSOLUTE, SDK); sourceTree = \"<group>\"; };"
        @" FILE = { isa = PBXFileReference; path = Example.h; sourceTree = \"<group>\"; };"
        @" ROOTFILE = { isa = PBXFileReference; path = Example.h; sourceTree = SOURCE_ROOT; };"
        @" ABSOLUTE = { isa = PBXFileReference; path = \"/tmp/Ycode-absolute.h\"; sourceTree = \"<absolute>\"; };"
        @" SDK = { isa = PBXFileReference; path = Example.h; sourceTree = SDKROOT; };"
        @" }; rootObject = ROOT; }";
  [manager createDirectoryAtPath: package
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager createDirectoryAtPath: sources
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [contents
      writeToFile: [package stringByAppendingPathComponent: @"project.pbxproj"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [@"// Author: Stefan Böhringer\n" writeToFile: first
                                     atomically: YES
                                       encoding: NSISOLatin1StringEncoding
                                          error: NULL];
  [@"// UTF-8 source: 日本語\n" writeToFile: second
                                 atomically: YES
                                   encoding: NSUTF8StringEncoding
                                      error: NULL];

  YCodeProject *document = [[YCodeProject alloc] init];
  NSError *error = nil;
  testAssert ([document readFromURL: [NSURL fileURLWithPath: package]
                             ofType: @"YCodeXcodeProjectType"
                              error: &error],
              @"Load nested file fixture");
  [document makeWindowControllers];
  [document showWindows];
  YCodeProjectNavigatorController *navigator = [document navigatorController];
  YCodeEditorController *editor = [document editorController];
  NSDictionary *objects = [[document container] objects];
  testAssert (
      [[navigator
          resolvedFilePathForNavigatorItem:
              [navigator itemForObject: [objects objectForKey: @"SWIFT"]]]
          isEqual: [sources stringByAppendingPathComponent: @"Node.swift"]],
      @"A SOURCE_ROOT group does not repeat its parent directory");
  YCodeProjectNavigatorItem *nested =
      [navigator itemForObject: [objects objectForKey: @"FILE"]];
  YCodeProjectNavigatorItem *root =
      [navigator itemForObject: [objects objectForKey: @"ROOTFILE"]];
  testAssert (
      [[navigator resolvedFilePathForNavigatorItem: nested] isEqual: first],
      @"Resolve nested groups, spaces, and logical groups without paths");
  testAssert (
      [[navigator resolvedFilePathForNavigatorItem: root] isEqual: second],
      @"SOURCE_ROOT ignores parent group paths and duplicate basenames");
  testAssert (
      [[navigator
          resolvedFilePathForNavigatorItem:
              [navigator itemForObject: [objects objectForKey: @"ABSOLUTE"]]]
          isEqual: @"/tmp/Ycode-absolute.h"],
      @"Keep absolute file paths");
  testAssert (
      [navigator resolvedFilePathForNavigatorItem:
                     [navigator itemForObject: [objects objectForKey: @"SDK"]]]
          == nil,
      @"Do not open a project file for an unresolved SDK reference");

  // Repeated failed reads used to release the project's editor controller.
  NSUInteger index;
  for (index = 0; index < 3; index++)
    testAssert (
        ![editor
            openFile: [directory stringByAppendingPathComponent: @"Missing.h"]],
        @"Missing file returns failure without destroying the editor");
  testAssert ([[editor openDocuments] count] == 0,
              @"Failed reads create no tabs");
  [[navigator outlineView] expandItem: [[navigator rootItems] objectAtIndex: 0]
                       expandChildren: YES];
  testAssert ([[navigator outlineView] rowForItem: nested] >= 0,
              @"Nested file is visible for selection");
  [navigator selectItem: nested];
  testAssert ([[[editor currentDocument] content]
                  isEqual: @"// Author: Stefan Böhringer\n"],
              @"Selecting a nested source displays its contents");
  [navigator selectItem: root];
  testAssert ([[[editor currentDocument] content]
                  isEqual: @"// UTF-8 source: 日本語\n"],
              @"Selecting another source displays its own contents");
  [navigator selectItem: nested];
  testAssert ([[editor openDocuments] count] == 2,
              @"Repeated selection reuses open tabs");
  NSOutlineView *outline = [navigator outlineView];
  for (index = 0; index < 4; index++)
    {
      YCodeProjectNavigatorItem *item = index % 2 ? nested : root;
      NSInteger row = [outline rowForItem: item];
      [outline scrollRowToVisible: row];
      NSRect cell = [outline frameOfCellAtColumn: 0 row: row];
      NSPoint point = NSMakePoint (NSMidX (cell), NSMidY (cell));
      [NSApp postEvent: modelMouseEvent (outline, NSLeftMouseUp, point)
               atStart: YES];
      [outline mouseDown: modelMouseEvent (outline, NSLeftMouseDown, point)];
      testAssert ([[[editor currentDocument] filePath]
                      isEqual: index % 2 ? first : second],
                  @"Mouse selection switches to the clicked source");
      testAssert ([[[editor currentDocument] editorView] superview] ==
                      [editor tabView],
                  @"Mouse selection attaches the selected editor view");
    }
  YCodeEditorDocument *latinDocument = [editor currentDocument];
  NSData *originalBytes = [NSData dataWithContentsOfFile: first];
  testAssert (
      [latinDocument saveToFile] &&
          [[NSData dataWithContentsOfFile: first] isEqual: originalBytes],
      @"Saving a Latin-1 source preserves its original bytes");
  NSString *external = @"// External edit: Böhringer\n";
  [external writeToFile: first
             atomically: YES
               encoding: NSISOLatin1StringEncoding
                  error: NULL];
  [latinDocument checkForExternalChanges];
  testAssert ([[latinDocument content] isEqual: external]
                  && ![latinDocument hasExternalChanges]
                  && ![latinDocument isModified],
              @"External Latin-1 edits reload without a spurious conflict");
  NSString *edited =
      [external stringByAppendingString: @"// Local edit: café\n"];
  [latinDocument setContent: edited];
  [latinDocument setModified: YES];
  testAssert (
      [latinDocument saveToFile] &&
          [[NSData dataWithContentsOfFile: first]
              isEqual: [edited dataUsingEncoding: NSISOLatin1StringEncoding]],
      @"Edited Latin-1 sources retain their encoding on save");
  testAssert ([latinDocument reloadFromFile] &&
                  [[latinDocument content] isEqual: edited],
              @"Explicit reload decodes Latin-1 sources");
  [latinDocument setContent: @"// Not representable in Latin-1: 日本語\n"];
  [latinDocument setModified: YES];
  testAssert (
      ![latinDocument saveToFile] && [latinDocument isModified] &&
          [[NSData dataWithContentsOfFile: first]
              isEqual: [edited dataUsingEncoding: NSISOLatin1StringEncoding]],
      @"Unrepresentable edits fail without overwriting Latin-1 bytes");
  [latinDocument setContent: edited];
  [latinDocument setModified: NO];
  NSMutableString *longText = [NSMutableString string];
  for (index = 0; index < 200; index++)
    [longText
        appendString:
            @"A long source line that must remain reachable when scrolling through the editor.\n"];
  [longText appendString: [@"wide " stringByPaddingToLength: 2000
                                                withString: @"wide "
                                           startingAtIndex: 0]];
  [[editor currentDocument] setContent: longText];
  NSTextView *scrollingText = [[editor currentDocument] textView];
  NSScrollView *editorScroll = [[editor currentDocument] scrollView];
  testAssert ([[editorScroll horizontalRulerView]
                  isKindOfClass: [YCEditorRulerView class]]
                  && [[editorScroll verticalRulerView]
                      isKindOfClass: [YCEditorRulerView class]],
              @"Both editor rulers use text coordinates");
  [[scrollingText window] display];
  [[scrollingText layoutManager]
      ensureLayoutForTextContainer: [scrollingText textContainer]];
  [[scrollingText window] display];
  testAssert (NSHeight ([scrollingText frame])
                  > NSHeight ([editorScroll documentVisibleRect]),
              @"Long files extend beyond the editor viewport");
  testAssert (
      NSWidth ([scrollingText frame])
          > NSWidth ([editorScroll documentVisibleRect]),
      @"Long source lines extend horizontally beyond the editor viewport");
  [scrollingText scrollRangeToVisible: NSMakeRange ([longText length], 0)];
  testAssert (NSMinY ([editorScroll documentVisibleRect]) > 0,
              @"Can scroll to the end of a long file");
  testAssert (NSMinX ([editorScroll documentVisibleRect]) > 0,
              @"Can scroll to the end of a long line");
  testAssert (
      NSEqualRects ([editorScroll frame], [[editor tabView] contentRect]),
      @"Editor scroll view fills the selected tab");
  NSWindow *editorWindow = [scrollingText window];
  [editorWindow setContentSize: NSMakeSize (1100, 760)];
  testAssert (
      NSEqualRects ([editorScroll frame], [[editor tabView] contentRect]),
      @"Editor scroll view fills the tab after resizing the window");
  [scrollingText scrollRangeToVisible: NSMakeRange (0, 0)];
  testAssert (NSMinY ([editorScroll documentVisibleRect]) == 0,
              @"Can scroll back to the start after resizing");
  [editor setEditorFont: [NSFont userFixedPitchFontOfSize: 18.0]];
  [[editor currentDocument]
      setContent:
          @"0123456789012345678901234567890123456789\r\n\r\nUnicode: é 漢字\nLast line\n"];
  [editorWindow display];
  [[editor currentDocument] setContent: @"short source\n"];
  [editorWindow setContentSize: NSMakeSize (1500, 900)];
  [editorWindow display];
  NSClipView *editorClip = [editorScroll contentView];
  testAssert (
      NSWidth ([scrollingText frame]) >= NSWidth ([editorClip bounds])
          && NSHeight ([scrollingText frame])
                 >= NSHeight ([editorClip bounds]),
      @"Actual project editor fills the viewport after enlarging the window");
  testAssert (
      NSEqualRects ([editorScroll frame], [[editor tabView] contentRect]),
      @"Actual project scroll view fills the enlarged tab");
  // Switching away and back must size the formerly hidden editor as well.
  [editor openFile: second];
  [editorWindow setContentSize: NSMakeSize (1700, 1000)];
  [editor openFile: first];
  testAssert (NSWidth ([scrollingText frame]) >= NSWidth ([editorClip bounds]),
              @"Reselected source tab fills the window's new width");
  [[editor currentDocument] setContent: @"int ordinary = 42;"];
  [editor setBackgroundColor: [NSColor colorWithDeviceRed: 0.2
                                                   green: 0.4
                                                    blue: 0.7
                                                   alpha: 1.0]];
  NSTextView *textView = [[editor currentDocument] textView];
  testAssert (colorMatches ([[textView textStorage]
                                     attribute: NSForegroundColorAttributeName
                                       atIndex: 4
                                effectiveRange: NULL],
                            0.8, 0.6, 0.3),
              @"Background updates open documents");
  [editor setSyntaxHighlighting: NO];
  testAssert (colorMatches ([[textView textStorage]
                                     attribute: NSForegroundColorAttributeName
                                       atIndex: 15
                                effectiveRange: NULL],
                            0.8, 0.6, 0.3),
              @"Disabling syntax restores inverse color");
  [editor setSyntaxHighlighting: YES];
  testAssert (
      [[[textView textStorage] attribute: NSForegroundColorAttributeName
                                 atIndex: 15
                          effectiveRange: NULL]
          isEqual: [[[editor currentDocument] syntaxHighlighter] numberColor]],
      @"Enabling syntax restores token colors");
  [[editor currentDocument] setModified: NO];
  [[editor tabView] display];
  YCodeEditorDocument *selectedDocument = [editor currentDocument];
  NSString *backgroundPath =
      [[selectedDocument filePath] isEqual: first] ? second : first;
  NSTabViewItem *backgroundTab =
      [editor tabForDocument: [editor documentForFilePath: backgroundPath]];
  NSButton *closeButton = [backgroundTab closeButton];
  testAssert ([closeButton superview] == [editor tabView]
                  && ![closeButton isHidden],
              @"File tabs display a close button beside the label");
  [closeButton performClick: nil];
  testAssert ([[editor openDocuments] count] == 1 &&
                  [editor currentDocument] == selectedDocument &&
                  [editor documentForFilePath: backgroundPath] == nil,
              @"Closing a background tab preserves the selected document");
  NSTabViewItem *selectedTab = [editor tabForDocument: selectedDocument];
  [selectedDocument insertText: @"// changed\n" atLocation: 0];
  answerCloseAlert (NSAlertThirdButtonReturn);
  [[selectedTab closeButton] performClick: nil];
  testAssert ([[editor openDocuments] count] == 1 &&
                  [selectedDocument isModified],
              @"Cancel keeps the modified tab open");
  answerCloseAlert (NSAlertSecondButtonReturn);
  [[selectedTab closeButton] performClick: nil];
  testAssert ([[editor openDocuments] count] == 0 &&
                  [editor currentDocument] == nil &&
                  [[editor tabView] numberOfTabViewItems] == 0,
              @"Discard closes the last tab and clears the active editor");
  testAssert ([editor openFile: first], @"Reopen source after closing tabs");
  [editor openFile: second];
  [editor openFile: first];
  [[editor currentDocument] insertText: @"// changed\n" atLocation: 0];
  answerCloseAlert (NSAlertFirstButtonReturn);
  [[[editor tabForDocument: [editor currentDocument]] closeButton]
      performClick: nil];
  testAssert ([editor documentForFilePath: first] == nil &&
                  [[[editor currentDocument] filePath] isEqual: second],
              @"Save closes the selected tab and activates a remaining file");
  [editor closeFile: second];
  [editor openFile: first];
  [document close];
  [document release];

  // New project/document instances exercise restoration, not existing tabs.
  document = [[YCodeProject alloc] init];
  [document readFromURL: [NSURL fileURLWithPath: package]
                 ofType: @"YCodeXcodeProjectType"
                  error: NULL];
  [document makeWindowControllers];
  editor = [document editorController];
  testAssert ([[[editor currentDocument] filePath] isEqual: first] &&
                  [[editor openDocuments] count] == 1,
              @"Reopening a project restores its last source file");
  [editor openFile: second];
  [[editor tabView]
      selectTabViewItem: [editor
                            tabForDocument: [editor
                                               documentForFilePath: first]]];
  [document close];
  [document release];

  NSString *otherPackage =
      [directory stringByAppendingPathComponent: @"Other.xcodeproj"];
  [manager copyItemAtPath: package toPath: otherPackage error: NULL];
  document = [[YCodeProject alloc] init];
  [document readFromURL: [NSURL fileURLWithPath: otherPackage]
                 ofType: @"YCodeXcodeProjectType"
                  error: NULL];
  [document makeWindowControllers];
  testAssert ([[[document editorController] openDocuments] count] == 0,
              @"Source restoration is isolated to each project");
  [document close];
  [document release];

  document = [[YCodeProject alloc] init];
  [document readFromURL: [NSURL fileURLWithPath: package]
                 ofType: @"YCodeXcodeProjectType"
                  error: NULL];
  [document makeWindowControllers];
  editor = [document editorController];
  testAssert (
      [[[editor currentDocument] filePath] isEqual: first],
      @"Restoration follows the selected tab rather than the last file opened");
  [editor closeFile: first];
  [document close];
  [document release];

  document = [[YCodeProject alloc] init];
  [document readFromURL: [NSURL fileURLWithPath: package]
                 ofType: @"YCodeXcodeProjectType"
                  error: NULL];
  [document makeWindowControllers];
  testAssert ([[[document editorController] openDocuments] count] == 0,
              @"Explicitly closing the last source tab clears restoration");
  [[document editorController] openFile: first];
  [document close];
  [document release];
  [manager removeItemAtPath: first error: NULL];

  document = [[YCodeProject alloc] init];
  [document readFromURL: [NSURL fileURLWithPath: package]
                 ofType: @"YCodeXcodeProjectType"
                  error: NULL];
  [document makeWindowControllers];
  testAssert (
      [[[document editorController] openDocuments] count] == 0,
      @"A deleted remembered source file does not create an empty tab or block project loading");
  [document close];
  [document release];
}
