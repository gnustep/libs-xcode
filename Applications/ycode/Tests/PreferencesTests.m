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
testEditorColorPreferences (void)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id saved = [[defaults objectForKey: @"YCodeEditorColors"] retain];
  id savedRulers = [[defaults objectForKey: @"YCodeHideEditorRulers"] retain];
  [defaults removeObjectForKey: @"YCodeHideEditorRulers"];
  [YCodeSyntaxHighlighter resetColorPreferences];
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: @"Colors.m"
                                            content: @"int ordinary = 42;"];
  [document setModified: NO];
  testAssert (
      colorMatches ([[document textView] insertionPointColor], 1, 0, 0),
      @"Insertion cursor defaults to red");
  YCodeEditorController *existingEditor = [YCodeEditorController new];
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPanel *panel =
      [app valueForKeyPath: @"_preferencesController._preferencesPanel"];
  NSArray *wells =
      [app valueForKeyPath: @"_preferencesController._editorColorWells"];
  NSArray *keys = [YCodeSyntaxHighlighter colorPreferenceKeys];
  testAssert (
      colorMatches ([[wells objectAtIndex: 0] color], 0, 0, 0)
          && colorMatches ([[wells objectAtIndex: 1] color], 1, 1, 1)
          && colorMatches ([[document textView] backgroundColor], 0, 0, 0)
          && colorMatches ([[[document textView] textStorage]
                                    attribute: NSForegroundColorAttributeName
                                      atIndex: 4
                               effectiveRange: NULL],
                           1, 1, 1),
      @"Default preferences and editor both use white text on black regardless of the system theme");
  testAssert (
      [panel isVisible] && [wells count] == 11,
      @"Preferences exposes background, plain text, cursor and all eight syntax colors");
  NSUInteger i;
  for (i = 0; i < [wells count]; i++)
    {
      NSColorWell *well = [wells objectAtIndex: i];
      testAssert (NSContainsRect ([[panel contentView] bounds], [well frame]),
                  @"Color controls fit within the preferences panel");
      [well setColor: [NSColor colorWithDeviceRed: 0.1 + i * 0.04
                                           green: 0.2
                                            blue: 0.3
                                           alpha: 1]];
      [well sendAction: [well action] to: [well target]];
      testAssert (
          colorMatches ([YCodeSyntaxHighlighter
                            preferredColorForKey: [keys objectAtIndex: i]],
                        0.1 + i * 0.04, 0.2, 0.3),
          @"Color wells save each chosen color");
      if ([[keys objectAtIndex: i] isEqual: @"cursor"])
        {
          testAssert (
              colorMatches ([[document textView] insertionPointColor], 0.5,
                            0.2, 0.3),
              @"Cursor preference updates the open editor immediately");
        }
      else if (i >= 2)
        {
          NSString *property =
              [[keys objectAtIndex: i] stringByAppendingString: @"Color"];
          testAssert (
              colorMatches (
                  [[document syntaxHighlighter] valueForKey: property],
                  0.1 + i * 0.04, 0.2, 0.3),
              @"Open highlighters update every syntax category immediately");
        }
    }
  testAssert (
      colorMatches ([[document textView] backgroundColor], 0.1, 0.2, 0.3)
          && colorMatches ([[[document textView] textStorage]
                                    attribute: NSForegroundColorAttributeName
                                      atIndex: 4
                               effectiveRange: NULL],
                           0.14, 0.2, 0.3)
          && ![document isModified],
      @"Live background and plain text updates do not mark source files modified");
  NSPopUpButton *groups =
      [app valueForKeyPath: @"_preferencesController._preferencesGroup"];
  NSView *colorsGroup =
      [app valueForKeyPath: @"_preferencesController._colorPreferencesView"];
  NSView *editorGroup =
      [app valueForKeyPath: @"_preferencesController._editorPreferencesView"];
  NSButton *rulers =
      [app valueForKeyPath: @"_preferencesController._showEditorRulers"];
  testAssert ([groups numberOfItems] == 8 &&
                  [[groups itemTitleAtIndex: 7] isEqual: @"Run"] &&
                  [groups indexOfSelectedItem] == 0 && ![colorsGroup isHidden]
                  && [editorGroup isHidden],
              @"Preferences starts with the color group selected");
  [groups selectItemAtIndex: 1];
  [groups sendAction: [groups action] to: [groups target]];
  testAssert (
      [colorsGroup isHidden] && ![editorGroup isHidden] &&
          [rulers state] == NSOnState,
      @"Selecting Editor exposes ruler preferences with rulers enabled by default");
  [rulers setState: NSOffState];
  [rulers sendAction: [rulers action] to: [rulers target]];
  testAssert (
      ![[document scrollView] rulersVisible] && ![document isModified] &&
          [defaults boolForKey: @"YCodeHideEditorRulers"],
      @"Turning rulers off updates open editors and saves the preference without modifying source");
  YCodeEditorDocument *newDocument =
      [[YCodeEditorDocument alloc] initWithFilePath: @"NewColors.m"
                                            content: @"int value;"];
  testAssert (![[newDocument scrollView] rulersVisible],
              @"New editors respect the saved ruler preference");
  NSString *reopenedPath = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[[NSProcessInfo processInfo]
                                         globallyUniqueString]
                                         stringByAppendingPathExtension: @"m"]];
  [@"int ordinary = 42;" writeToFile: reopenedPath
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
  testAssert (
      [existingEditor openFile: reopenedPath]
          && colorMatches (
              [[[existingEditor currentDocument] textView] backgroundColor],
              0.1, 0.2, 0.3)
          && ![[[existingEditor currentDocument] scrollView] rulersVisible],
      @"Existing controllers open files with the updated palette and ruler settings");
  NSTask *reader = [NSTask new];
  [reader
      setLaunchPath: [[[NSProcessInfo processInfo] arguments] objectAtIndex: 0]];
  [reader setArguments: [NSArray arrayWithObjects: @"--check-editor-preferences",
                                                 reopenedPath, nil]];
  [reader launch];
  [reader waitUntilExit];
  testAssert (
      [reader terminationStatus] == 0,
      @"A separate process reloads saved colors and ruler settings when opening a source file");
  [reader release];
  [existingEditor closeFile: reopenedPath];
  [existingEditor release];
  [[NSFileManager defaultManager] removeItemAtPath: reopenedPath error: NULL];
  [rulers setState: NSOnState];
  [rulers sendAction: [rulers action] to: [rulers target]];
  testAssert ([[document scrollView] rulersVisible] &&
                  [[newDocument scrollView] rulersVisible],
              @"Turning rulers back on restores them in all open editors");
  [groups selectItemAtIndex: 0];
  [groups sendAction: [groups action] to: [groups target]];
  testAssert (![colorsGroup isHidden] && [editorGroup isHidden],
              @"Returning to Colors restores its controls");
  testAssert (
      colorMatches ([[newDocument textView] backgroundColor], 0.1, 0.2, 0.3)
          && colorMatches ([[newDocument syntaxHighlighter] keywordColor],
                           0.18, 0.2, 0.3)
          && [[defaults dictionaryForKey: @"YCodeEditorColors"] count] == 11,
      @"New editors inherit the persisted palette");
  testAssert (colorMatches ([[newDocument textView] insertionPointColor], 0.5,
                            0.2, 0.3),
              @"New editors inherit the saved cursor color");
  [YCodeSyntaxHighlighter resetColorPreferences];
  testAssert (
      [defaults objectForKey: @"YCodeEditorColors"] == nil
          && colorMatches ([[document syntaxHighlighter] keywordColor], 0.67,
                           0.20, 0.89),
      @"Restoring defaults clears saved overrides and recolors open editors");
  testAssert (colorMatches ([[document textView] insertionPointColor], 1, 0, 0)
                  && ![document isModified],
              @"Reset restores a red cursor without modifying the document");
  [panel close];
  [app release];
  [newDocument release];
  [document release];
  if (savedRulers)
    [defaults setObject: savedRulers forKey: @"YCodeHideEditorRulers"];
  else
    [defaults removeObjectForKey: @"YCodeHideEditorRulers"];
  [savedRulers release];
  if (saved)
    [defaults setObject: saved forKey: @"YCodeEditorColors"];
  [saved release];
  [defaults synchronize];
}

@interface YCodeTestSound : NSSound
{
  BOOL _playing;
}

@end
@implementation YCodeTestSound
- (NSTimeInterval) duration
{
  return 1;
}

- (NSTimeInterval) currentTime
{
  return 0.25;
}

- (BOOL) play
{
  _playing = YES;
  return YES;
}

- (BOOL) pause
{
  _playing = NO;
  return YES;
}

- (BOOL) resume
{
  _playing = YES;
  return YES;
}

- (BOOL) stop
{
  _playing = NO;
  return YES;
}

- (BOOL) isPlaying
{
  return _playing;
}

@end

void
testSoundInspector (NSString *directory)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedInspectorHidden =
      [[defaults objectForKey: @"YCodeInspectorHidden"] retain];
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  [@"all:\n\t@true\n"
      writeToFile: [directory stringByAppendingPathComponent: @"Makefile"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  unsigned char header[]
      = { 'R', 'I', 'F',  'F',  0xa4, 0x3e, 0,    0,    'W',  'A', 'V',
          'E', 'f', 'm',  't',  ' ',  16,   0,    0,    0,    1,   0,
          1,   0,   0x40, 0x1f, 0,    0,    0x80, 0x3e, 0,    0,   2,
          0,   16,  0,    'd',  'a',  't',  'a',  0x80, 0x3e, 0,   0 };
  NSMutableData *wave = [NSMutableData dataWithBytes: header
                                              length: sizeof (header)];
  NSUInteger i;
  for (i = 0; i < 8000; i++)
    {
      unsigned char sample[] = { 0, i % 2 ? 0x40 : 0xc0 };
      [wave appendBytes: sample length: 2];
    }
  NSString *path = [directory stringByAppendingPathComponent: @"Tone.WAV"];
  [wave writeToFile: path atomically: YES];
  YCodeProject *project = [YCodeProject new];
  [project readFromURL: [NSURL fileURLWithPath: directory]
                ofType: @"YCodeMakeProjectType"
                 error: NULL];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  [[window window] setContentSize: NSMakeSize (1200, 760)];
  [[window window] makeKeyAndOrderFront: nil];
  [window setInspectorVisible: NO];
  testAssert ([[project editorController] openFile: path],
              @"Sound files open as project resources");
  YCodeEditorDocument *document = [[project editorController] currentDocument];
  testAssert ([document isSoundDocument] && [document textView] == nil
                  && ![document isModified],
              @"Sound previews are read-only, not binary text editors");
  NSTabView *tabs = [window valueForKeyPath: @"_inspectors._inspectorTabView"];
  testAssert ([[[tabs selectedTabViewItem] identifier] isEqual: @"sound"],
              @"Selecting sound files selects the Sound inspector");
  testAssert ([window isInspectorVisible]
                  && ![[window valueForKey: @"_inspectorView"] isHidden]
                  && NSWidth ([[window valueForKey: @"_inspectorView"] frame])
                         > 0,
              @"Opening a sound reveals the hidden inspector pane");
  YCSoundInspectorView *inspector = (id)[[tabs selectedTabViewItem] view];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 5];
  while (![inspector valueForKey: @"_peaks"] &&
         [deadline timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
#ifdef YCODE_HAVE_SNDFILE
  NSData *peaks = [inspector valueForKey: @"_peaks"];
  testAssert (
      [peaks length] == 1024 * sizeof (float)
          && fabs (((const float *)[peaks bytes])[100] - 0.5) < 0.01
          && fabs ([[inspector valueForKey: @"_duration"] doubleValue] - 1)
                 < 0.01,
      @"Waveform decodes actual PCM peaks and duration");
#endif
  [document saveToFile];
  testAssert ([[NSData dataWithContentsOfFile: path] isEqual: wave],
              @"Save never alters sound bytes");
  YCodeProjectNavigatorItem *item = [[YCodeProjectNavigatorItem alloc]
      initWithRepresentedObject: nil
                           type: YCodeNavigatorItemTypeFile];
  testAssert ([[item iconForFileExtension: @"WAV"] isValid] &&
                  [item iconForFileExtension: @"WAV"] ==
                      [item iconForFileExtension: @"flac"],
              @"Audio extensions share a dedicated sound icon");
  PBXFileReference *audioFile = [PBXFileReference new];
  [audioFile setPath: path];
  [item setRepresentedObject: audioFile];
  NSBitmapImageRep *iconPixels =
      [NSBitmapImageRep imageRepWithData: [[item icon] TIFFRepresentation]];
  testAssert (
      iconPixels != nil && [[item icon] isValid] &&
          [[iconPixels colorAtX: 8 y: 8] alphaComponent] > 0,
      @"Sound icon retains visible pixels after the navigator copies it");
  NSString *iconPath = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_TEST_ICON_PATH"];
  if (iconPath)[[iconPixels representationUsingType: NSPNGFileType
                                         properties: [NSDictionary dictionary]]
      writeToFile: iconPath
       atomically: YES]
    ;
  [audioFile release];
  [item release];
  NSSound *realSound = [[NSSound alloc] initWithContentsOfFile: path
                                                   byReference: YES];
  testAssert (realSound != nil && fabs ([realSound duration] - 1) < 0.01,
              @"System audio decodes the selected sound");
  [realSound setVolume: 0];
  testAssert ([realSound play],
              @"System audio can start muted preview playback");
  [[NSRunLoop currentRunLoop]
      runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
  [realSound stop];
  [realSound release];
  YCodeTestSound *sound = [YCodeTestSound new];
  [inspector setValue: sound forKey: @"_sound"];
  [inspector togglePlayback: nil];
  testAssert ([sound isPlaying] &&
                  [[[inspector valueForKey: @"_play"] title] isEqual: @"Pause"],
              @"Play starts audio and presents Pause");
  NSView *waveformView = [inspector valueForKey: @"_waveform"];
  testAssert (
      fabs ([[waveformView valueForKey: @"_playbackPosition"] doubleValue]
            - 0.25)
          < 0.001,
      @"Waveform cursor tracks the current playback time");
  NSString *waveformPath = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_TEST_WAVEFORM_PATH"];
  if ([waveformPath length])
    {
      [waveformView display];
      NSBitmapImageRep *bitmap = [waveformView
          bitmapImageRepForCachingDisplayInRect: [waveformView bounds]];
      [waveformView cacheDisplayInRect: [waveformView bounds]
                      toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: waveformPath
           atomically: YES];
    }
  [inspector togglePlayback: nil];
  testAssert (![sound isPlaying] &&
                  [[[inspector valueForKey: @"_play"] title] isEqual: @"Resume"],
              @"Pause presents Resume");
  [inspector togglePlayback: nil];
  testAssert ([sound isPlaying], @"Resume restarts paused playback");
  [inspector inspectDocument: nil];
  testAssert (![sound isPlaying]
                  && ![[inspector valueForKey: @"_play"] isEnabled],
              @"Changing selection stops playback and disables controls");
  testAssert ([[waveformView valueForKey: @"_playbackPosition"] doubleValue]
                  == 0,
              @"Changing selection resets the waveform cursor");
  [sound release];
  NSString *bad = [directory stringByAppendingPathComponent: @"Invalid.wav"];
  [@"not audio" writeToFile: bad
                 atomically: YES
                   encoding: NSUTF8StringEncoding
                      error: NULL];
  testAssert ([[project editorController] openFile: bad],
              @"Invalid audio still opens a safe read-only preview");
  [inspector togglePlayback: nil];
  testAssert ([[[inspector valueForKey: @"_status"] stringValue]
                  rangeOfString: @"Unable to play"]
                      .location
                  != NSNotFound,
              @"Unsupported or corrupt audio has a visible playback error");
  [inspector inspectDocument: document];
  YCodeTestSound *closingSound = [YCodeTestSound new];
  [inspector setValue: closingSound forKey: @"_sound"];
  [inspector togglePlayback: nil];
  [window close];
  testAssert (![closingSound isPlaying],
              @"Closing the project window stops preview playback");
  [closingSound release];
  [window setProject: nil];
  [window release];
  [project release];
  if (savedInspectorHidden)
    [defaults setObject: savedInspectorHidden forKey: @"YCodeInspectorHidden"];
  else
    [defaults removeObjectForKey: @"YCodeInspectorHidden"];
  [defaults synchronize];
  [savedInspectorHidden release];
}

void
testTabPreferences (NSString *directory)
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSArray *keys =
      [NSArray arrayWithObjects: @"YCodeTabWidth", @"YCodeUseTabCharacters",
                                @"YCodeIgnoreProjectIndentation",
                                @"YCodeControlIndentWidth", nil];
  NSMutableDictionary *saved = [NSMutableDictionary dictionary];
  NSEnumerator *e = [keys objectEnumerator];
  NSString *key;
  while ((key = [e nextObject]))
    {
      if ([defaults objectForKey: key])
        [saved setObject: [defaults objectForKey: key] forKey: key];
      [defaults removeObjectForKey: key];
    }
  testAssert ([YCodePreferences tabWidth] == 2 &&
                  [YCodePreferences useSpacesForTabs],
              @"Tabs default to two spaces");
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: [directory stringByAppendingPathComponent: @"Tabs.m"]
               content: @"\t{\n    {"];
  YCodeTextView *view = (YCodeTextView *)[document textView];
  [document setModified: NO];
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPopUpButton *group =
      [app valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [group selectItemWithTitle: @"Indentation"];
  [group sendAction: [group action] to: [group target]];
  testAssert (
      ![[app valueForKeyPath: @"_preferencesController._tabPreferencesView"]
          isHidden],
      @"Indentation group is available in Preferences");
  NSPopUpButton *controlWidth =
      [app valueForKeyPath: @"_preferencesController._controlIndentChoice"];
  testAssert ([controlWidth indexOfSelectedItem] == 1,
              @"Control indentation defaults to two spaces");
  [controlWidth selectItemAtIndex: 3];
  [controlWidth sendAction: [controlWidth action] to: [controlWidth target]];
  testAssert ([YCodePreferences controlIndentWidth] == 4 &&
                  [YCodePreferences tabWidth] == 2,
              @"Control indentation preference is independent of tab width");
  [controlWidth selectItemAtIndex: 1];
  [controlWidth sendAction: [controlWidth action] to: [controlWidth target]];
  NSPopUpButton *width =
      [app valueForKeyPath: @"_preferencesController._tabWidthChoice"];
  [width selectItemAtIndex: 3];
  [width sendAction: [width action] to: [width target]];
  testAssert ([view editorTabWidth] == 4 && [view editorIndentWidth] == 4,
              @"Preference changes update open editors immediately");
  testAssert (
      ![document isModified] && [[view string] isEqual: @"\t{\n    {"],
      @"Tab preferences preserve source whitespace and modified state");
  NSLayoutManager *layout = [view layoutManager];
  NSRect tabBrace = [layout
      boundingRectForGlyphRange: [layout
                                    glyphRangeForCharacterRange: NSMakeRange (1,
                                                                             1)
                                           actualCharacterRange: NULL]
                inTextContainer: [view textContainer]];
  NSRect spaceBrace = [layout
      boundingRectForGlyphRange: [layout
                                    glyphRangeForCharacterRange: NSMakeRange (7,
                                                                             1)
                                           actualCharacterRange: NULL]
                inTextContainer: [view textContainer]];
  testAssert (
      fabs (tabBrace.origin.x - spaceBrace.origin.x) < 0.1,
      @"A tab and four spaces align braces at the same displayed column");
  [document setContent: @""];
  [view insertTab: nil];
  testAssert ([[view string] isEqual: @"    "],
              @"Tab insertion uses the chosen space width");
  NSButton *spaces =
      [app valueForKeyPath: @"_preferencesController._spacesForTabs"];
  [spaces setState: NSOffState];
  [spaces sendAction: [spaces action] to: [spaces target]];
  [document setContent: @""];
  [view insertTab: nil];
  testAssert ([[view string] isEqual: @"\t"],
              @"Tabs preference can insert literal tabs");
  NSTask *reader = [NSTask new];
  [reader
      setLaunchPath: [[[NSProcessInfo processInfo] arguments] objectAtIndex: 0]];
  [reader setArguments: [NSArray arrayWithObject: @"--read-tab-preferences"]];
  [reader launch];
  [reader waitUntilExit];
  testAssert ([reader terminationStatus] == 0,
              @"Fresh process restores tab preferences");
  [reader release];
  [@"TabWidth: 8\nIndentWidth: 8\nUseTab: Never\n"
      writeToFile: [directory stringByAppendingPathComponent: @".clang-format"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  [view setFilePath: [document filePath]];
  testAssert ([view editorTabWidth] == 8 && ![view editorUsesTabs],
              @"Project formatting settings retain precedence by default");
  NSButton *project =
      [app valueForKeyPath: @"_preferencesController._projectIndentation"];
  [project setState: NSOffState];
  [project sendAction: [project action] to: [project target]];
  testAssert (
      [view editorTabWidth] == 4 && [view editorUsesTabs],
      @"Disabling project settings applies the user's choices to the open file");
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"] close];
  [app release];
  [document release];
  e = [keys objectEnumerator];
  while ((key = [e nextObject]))
    {
      if ([saved objectForKey: key])
        [defaults setObject: [saved objectForKey: key] forKey: key];
      else
        [defaults removeObjectForKey: key];
    }
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeTabsDidChange"
                    object: nil];
}

void
testFontAndSidebarPreferences (void)
{
  [NSApp activateIgnoringOtherApps: YES];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSArray *keys = [NSArray
      arrayWithObjects: @"YCodeFonts", @"YCodeNavigatorWidth",
                       @"YCodeInspectorWidth", @"YCodeNavigatorHidden",
                       @"YCodeInspectorHidden",
                       @"NSWindow Frame YCodeMainWindow", nil];
  NSMutableDictionary *saved = [NSMutableDictionary dictionary];
  NSEnumerator *e = [keys objectEnumerator];
  NSString *key;
  while ((key = [e nextObject]))
    if ([defaults objectForKey: key])
      [saved setObject: [defaults objectForKey: key] forKey: key];
  [defaults setBool: NO forKey: @"YCodeNavigatorHidden"];
  [defaults setBool: NO forKey: @"YCodeInspectorHidden"];
  YCodeProject *project = [YCodeProject new];
  [project setProjectPath: @"/tmp/FontPreferences.xcodeproj"];
  YCodeWindowController *window = [YCodeWindowController new];
  [window setProject: project];
  [[window window] setContentSize: NSMakeSize (1200, 800)];
  NSSplitView *main = [window valueForKey: @"_mainSplitView"];
  NSSplitView *content = [window valueForKey: @"_contentSplitView"];
  [main setPosition: 280 ofDividerAtIndex: 0];
  [content setPosition: NSWidth ([content bounds]) - [content dividerThickness]
                       - 210
      ofDividerAtIndex: 0];
  CGFloat navigatorWidth = [defaults doubleForKey: @"YCodeNavigatorWidth"];
  CGFloat inspectorWidth = [defaults doubleForKey: @"YCodeInspectorWidth"];
  testAssert (fabs (navigatorWidth - 280) < 2
                  && fabs (inspectorWidth - 210) < 2,
              @"Dragging sidebar dividers saves their widths");
  [window setNavigatorVisible: NO];
  [window setInspectorVisible: NO];
  testAssert (
      fabs ([defaults doubleForKey: @"YCodeNavigatorWidth"] - navigatorWidth)
              < 1
          && fabs ([defaults doubleForKey: @"YCodeInspectorWidth"]
                   - inspectorWidth)
                 < 1,
      @"Hiding sidebars preserves their expanded widths");
  YCodeEditorDocument *source =
      [[YCodeEditorDocument alloc] initWithFilePath: @"Fonts.m"
                                            content: @"int value;"];
  [source setModified: NO];
  YCodeBuildSystem *build = [project buildSystem];
  [window buildSystemDidStartBuild: build];
  [window buildSystem: build didReceiveOutput: @"\033[1;31mcolored\033[0m\n"];
  [window buildSystem: build didReceiveError: @"Fonts.m:1: error: message\n"];
  [window buildSystem: build didReceiveDebuggerOutput: @"debugger\n"];
  AppController *app = [AppController new];
  [app showPrefPanel: nil];
  NSPopUpButton *groups =
      [app valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [groups selectItemAtIndex: 2];
  [groups sendAction: [groups action] to: [groups target]];
  testAssert (
      ![[app valueForKeyPath: @"_preferencesController._fontPreferencesView"]
          isHidden],
      @"Fonts is an independent preference group");
  NSArray *choices =
      [app valueForKeyPath: @"_preferencesController._fontChoices"];
  NSUInteger i;
  for (i = 0; i < 4; i++)
    {
      NSButton *choice = [choices objectAtIndex: i];
      [choice performClick: nil];
      NSFontManager *manager = [NSFontManager sharedFontManager];
      testAssert (
          [[choice window] firstResponder] == choice &&
              [[manager fontPanel: NO] isVisible],
          @"Each preference opens the font panel with its button as font responder");
      NSFont *selected = [NSFont fontWithName: @"DejaVuSerif" size: 18 + i];
      if (!selected)
        selected = [NSFont userFontOfSize: 18 + i];
      [[manager fontPanel: NO] setPanelFont: selected isMultiple: NO];
      [[manager fontPanel: NO] makeKeyAndOrderFront: nil];
      [manager modifyFontViaPanel: [manager fontPanel: NO]];
      testAssert (
          [[YCodePreferences fontForPane: [[YCodePreferences fontPanes]
                                             objectAtIndex: i]] pointSize]
              == 18 + i,
          @"Each pane saves its own font size");
      testAssert (
          [[[YCodePreferences fontForPane: [[YCodePreferences fontPanes]
                                              objectAtIndex: i]] fontName]
              isEqualToString: [selected fontName]]
              && [[choice title] rangeOfString: [selected displayName]].location
                     != NSNotFound,
          @"Selected font family is saved and displayed in Preferences");
      testAssert (
          [[[choice font] fontName] isEqualToString: [selected fontName]],
          @"Preference previews render using the selected font face");
    }
  NSTextView *console = [window valueForKey: @"_consoleTextView"];
  NSTextView *debugger =
      [window valueForKeyPath: @"_debuggerPane._debuggerTextView"];
  NSArray *issues = [window valueForKeyPath: @"_issues._buildIssues"];
  NSAttributedString *issue =
      [[issues objectAtIndex: 0] objectForKey: @"display"];
  testAssert (
      [[[source textView] font] pointSize] == 18 && ![source isModified] &&
          [[[console textStorage] attribute: NSFontAttributeName
                                    atIndex: 0
                             effectiveRange: NULL] pointSize]
              == 19
          && [[issue attribute: NSFontAttributeName
                        atIndex: 0
                 effectiveRange: NULL] pointSize]
                 == 20
          && [[[debugger textStorage] attribute: NSFontAttributeName
                                        atIndex: 0
                                 effectiveRange: NULL] pointSize]
                 == 21,
      @"Font changes update existing editor, console, issue and debugger text");
  [window buildSystem: build didReceiveOutput: @"\033[0mnew output"];
  testAssert ([[[console textStorage] attribute: NSFontAttributeName
                                        atIndex: [[console string] length] - 1
                                 effectiveRange: NULL] pointSize]
                  == 19,
              @"ANSI reset and new output retain the selected console font");
  [[[NSFontManager sharedFontManager] fontPanel: NO] orderOut: nil];
  [[app valueForKeyPath: @"_preferencesController._preferencesPanel"] close];
  [app release];
  [window close];
  [window release];
  [project release];
  [source release];
  window = [YCodeWindowController new];
  [window setNavigatorVisible: YES];
  [window setInspectorVisible: YES];
  testAssert (
      fabs (NSWidth ([[window valueForKey: @"_navigatorView"] frame])
            - navigatorWidth)
              < 2
          && fabs (NSWidth ([[window valueForKey: @"_inspectorView"] frame])
                   - inspectorWidth)
                 < 2,
      @"Reopened windows restore both sidebar widths even when last hidden");
  NSTask *reader = [NSTask new];
  [reader
      setLaunchPath: [[[NSProcessInfo processInfo] arguments] objectAtIndex: 0]];
  [reader setArguments: [NSArray arrayWithObject: @"--read-font-layout"]];
  [reader launch];
  [reader waitUntilExit];
  testAssert ([reader terminationStatus] == 0,
              @"Fresh process restores fonts and sidebar widths");
  [reader release];
  [window close];
  [window release];
  e = [keys objectEnumerator];
  while ((key = [e nextObject]))
    {
      if ([saved objectForKey: key])
        [defaults setObject: [saved objectForKey: key] forKey: key];
      else
        [defaults removeObjectForKey: key];
    }
  [defaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: @"YCodeFontsDidChange"
                    object: nil];
}
