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

@interface YCodeBuildSystem (GSWebBrowserTesting)
- (void) openGSWebBrowserFromOutput: (NSString *)output;
- (BOOL) openGSWebURL: (NSURL *)url;
@end

@interface YCodeBrowserTestBuildSystem : YCodeBuildSystem
{
@public
  NSUInteger openedURLs;
  NSURL *lastURL;
}

- (void) prepareGSWebRun: (BOOL)gsWeb;
@end

@implementation YCodeBrowserTestBuildSystem
- (void) prepareGSWebRun: (BOOL)gsWeb
{
  _status = YCodeBuildStatusRunning;
  _gsWebRun = gsWeb;
  _gsWebBrowserOpened = NO;
}

- (BOOL) openGSWebURL: (NSURL *)url
{
  openedURLs++;
  ASSIGN (lastURL, url);
  return YES;
}

- (void) dealloc
{
  RELEASE (lastURL);
  [super dealloc];
}

@end

@interface YCodeBrowserRoutingTest : YCodeBuildSystem
{
@public
  BOOL workspaceAvailable;
  BOOL systemAvailable;
  NSUInteger workspaceAttempts;
  NSUInteger systemAttempts;
}

@end

@implementation YCodeBrowserRoutingTest
- (BOOL) openWorkspaceURL: (NSURL *)url
{
  workspaceAttempts++;
  return workspaceAvailable;
}

- (BOOL) openSystemURL: (NSURL *)url
{
  systemAttempts++;
  return systemAvailable;
}

@end

@interface AppController (NewProjectTesting)
- (NSView *) newProjectAccessoryView;
- (void) createNewProjectAtURL: (NSURL *)url
                       format: (NSString *)format
                  productType: (NSString *)productType;
@end

@interface YCodeNewProjectPanelTest : NSObject
+ (void) cancelPanel: (NSTimer *)timer;
@end
@implementation YCodeNewProjectPanelTest
+ (void) cancelPanel: (NSTimer *)timer
{
  NSSavePanel *panel = (NSSavePanel *)[NSApp modalWindow];
  if (!panel)
    return;
  testAssert (
      [panel isKindOfClass: [NSSavePanel class]]
          && ![panel isKindOfClass: [NSOpenPanel class]],
      @"New Project accepts a new folder name instead of requiring an existing folder");
  testAssert ([[panel nameFieldLabel] isEqual: @"Project name:"] &&
                  [[panel nameFieldStringValue] isEqual: @"MyProject"] &&
                  [[panel defaultButtonCell] isEnabled],
              @"Project name field has a default value and Create is enabled");
  NSView *accessory = [panel accessoryView];
  NSPopUpButton *types = (NSPopUpButton *)[accessory viewWithTag: 100];
  testAssert (types != nil && [types window] == panel && ![types isHidden],
              @"Project type selector is visible in the location panel");
  [types selectItemAtIndex: 2];
  testAssert ([[[types selectedItem] representedObject] isEqual: @"Bundle"],
              @"Project type selector can choose a bundle target");
  if ([timer userInfo])
    {
      [panel setDirectoryURL: [NSURL fileURLWithPath: [timer userInfo]]];
      [panel setNameFieldStringValue: @"Named New App"];
      [panel ok: nil];
    }
  else
    [panel cancel: nil];
  [timer invalidate];
  // Wake the modal event wait after the timer accepts or cancels the panel.
  [NSApp postEvent: [NSEvent otherEventWithType: NSApplicationDefined
                                      location: NSZeroPoint
                                 modifierFlags: 0
                                     timestamp: 0
                                  windowNumber: [panel windowNumber]
                                       context: nil
                                       subtype: 0
                                         data1: 0
                                         data2: 0]
           atStart: NO];
}

@end

void
testFrameworkDiscovery (NSString *directory)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [directory
      stringByAppendingPathComponent: @"Framework paths with spaces"];
  NSString *sdk = [root stringByAppendingPathComponent: @"SDK Root"];
  NSString *frameworks =
      [sdk stringByAppendingPathComponent: @"System/Library/Frameworks"];
  NSString *framework =
      [frameworks stringByAppendingPathComponent: @"UIKit.framework"];
  NSString *headers = [framework stringByAppendingPathComponent: @"Headers"];
  [manager createDirectoryAtPath: headers
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"/* SDK header */"
      writeToFile: [headers stringByAppendingPathComponent: @"UIKit.h"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  NSArray *roots = [NSArray arrayWithObject: frameworks];
  testAssert (![YCodeProject framework: @"UIKit" availableInDirectories: roots],
              @"Framework headers alone do not enable UIKit");
  [@"SDK linker stub"
      writeToFile: [framework stringByAppendingPathComponent: @"UIKit.tbd"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert (
      [YCodeProject framework: @"UIKit" availableInDirectories: roots],
      @"SDK frameworks resolve relative to paths containing spaces and accept linker stubs");
  NSString *flatHeaders =
      [root stringByAppendingPathComponent: @"Flat Headers"];
  NSString *flatLibraries =
      [root stringByAppendingPathComponent: @"Flat Libraries"];
  [manager createDirectoryAtPath: [flatHeaders
                                     stringByAppendingPathComponent: @"UIKit"]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager createDirectoryAtPath: flatLibraries
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [@"/* UIKit */"
      writeToFile: [flatHeaders stringByAppendingPathComponent: @"UIKit/UIKit.h"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert (
      ![YCodeProject
          uiKitAvailableWithHeaders: [NSArray arrayWithObject: flatHeaders]
                          libraries: [NSArray arrayWithObject: flatLibraries]],
      @"Flat installations require a library as well as headers");
  [@"library"
      writeToFile: [flatLibraries stringByAppendingPathComponent: @"libUIKit.so"]
       atomically: YES
         encoding: NSUTF8StringEncoding
            error: NULL];
  testAssert (
      [YCodeProject
          uiKitAvailableWithHeaders: [NSArray arrayWithObject: flatHeaders]
                          libraries: [NSArray arrayWithObject: flatLibraries]],
      @"Flat GNUstep header and library directories may be separate");
#ifndef _WIN32
  NSString *tool = [root stringByAppendingPathComponent: @"xcrun"];
  writeExecutable (
      tool,
      @"#!/bin/sh\n[ \"$1\" = --sdk ] && [ \"$2\" = iphonesimulator ] && [ \"$3\" = --show-sdk-path ] || exit 1\nprintf '%s\\n' \"$DEVELOPER_DIR/SDK Root\"\n");
  NSMutableDictionary *environment = [NSMutableDictionary
      dictionaryWithDictionary: [[NSProcessInfo processInfo] environment]];
  [environment setObject: [root stringByAppendingString: @":/usr/bin:/bin"]
                  forKey: @"PATH"];
  [environment setObject: root forKey: @"DEVELOPER_DIR"];
  NSUInteger i;
  for (i = 0; i < 2; i++)
    {
      NSTask *task = AUTORELEASE ([[NSTask alloc] init]);
      [task setLaunchPath: [[[NSProcessInfo processInfo] arguments]
                              objectAtIndex: 0]];
      [task setArguments: [NSArray arrayWithObjects: @"--check-uikit-sdk-path",
                                                   i == 0 ? sdk : @"", nil]];
      [task setEnvironment: environment];
      [task launch];
      [task waitUntilExit];
      testAssert (
          [task terminationStatus] == 0,
          @"SDK discovery respects PATH and DEVELOPER_DIR and handles unavailable SDKs");
      writeExecutable (tool, @"#!/bin/sh\nexit 1\n");
    }
#endif
}

static void
testGSWebProjectTemplate (NSString *directory, BOOL webObjects)
{
  NSString *frameworkName = webObjects ? @"GSWebWO" : @"GSWeb";
  NSString *name = webObjects ? @"WO Starter" : @"Web Starter";
  NSString *productName = webObjects ? @"WO_Starter" : @"Web_Starter";
  NSString *component = webObjects ? @"Main.wo" : @"Main.gswc";
  NSString *product = [productName stringByAppendingPathExtension: @"gswa"];
  NSFileManager *manager = [NSFileManager defaultManager];
  AppController *controller = AUTORELEASE ([[AppController alloc] init]);
  NSView *accessory = [controller newProjectAccessoryView];
  NSPopUpButton *frameworks = (NSPopUpButton *)[accessory viewWithTag: 102];
  NSPopUpButton *formats = (NSPopUpButton *)[accessory viewWithTag: 101];
  NSPopUpButton *types = (NSPopUpButton *)[accessory viewWithTag: 100];
  [frameworks selectItemWithTitle: webObjects
                                      ? @"GSWeb (WebObjects compatibility)"
                                      : @"GSWeb"];
  testAssert (
      [[[frameworks selectedItem] representedObject] isEqual: frameworkName],
      @"GSWeb framework choices retain distinct template identifiers");
  [NSApp sendAction: [frameworks action]
                 to: [frameworks target]
               from: frameworks];
  testAssert (
      [[[formats selectedItem] representedObject] isEqual: @"GNUmakefile"]
          && ![formats isEnabled],
      @"GSWeb applications select GNUmakefile format");
  [types selectItemAtIndex: 1];
  [NSApp sendAction: [types action] to: [types target] from: types];
  testAssert (
      ![frameworks isEnabled] && [formats isEnabled] &&
          [[[frameworks selectedItem] representedObject] isEqual: @"AppKit"],
      @"Leaving Application clears GSWeb and restores format selection");
  NSString *invalid = [directory stringByAppendingPathComponent: @"InvalidWeb"];
  testAssert ([YCodeProject createNewProjectAtPath: invalid
                                              name: @"InvalidWeb"
                                              type: @"Xcode"
                                       productType: @"Application"
                              applicationFramework: frameworkName]
                      == nil
                  && ![manager fileExistsAtPath: invalid],
              @"Unsupported GSWeb formats fail before creating files");
  testAssert ([YCodeProject createNewProjectAtPath: invalid
                                              name: @"InvalidWeb"
                                              type: @"GNUmakefile"
                                       productType: @"Tool"
                              applicationFramework: frameworkName]
                      == nil
                  && ![manager fileExistsAtPath: invalid],
              @"GSWeb is restricted to application templates");
  NSString *path = [directory stringByAppendingPathComponent: name];
  YCodeProject *project = [YCodeProject createNewProjectAtPath: path
                                                          name: name
                                                          type: @"GNUmakefile"
                                                   productType: @"Application"
                                          applicationFramework: frameworkName];
  testAssert (project != nil && [project isDirectoryProject],
              @"Create a GSWeb directory project with spaces in its name");
  NSString *makefile =
      [NSString stringWithContentsOfFile:
                    [path stringByAppendingPathComponent: @"GNUmakefile"]
                                encoding: NSUTF8StringEncoding
                                   error: NULL];
  testAssert (
      [makefile rangeOfString: [@"GSWAPP_NAME = "
                                  stringByAppendingString: productName]]
                  .location
              != NSNotFound
          && [makefile rangeOfString: [@"_COMPONENTS = "
                                         stringByAppendingString: component]]
                     .location
                 != NSNotFound
          && [makefile rangeOfString: webObjects
                                         ? @"/Auxiliary/gsweb_wo.make"
                                         : @"ADDITIONAL_GSW_LIBS += -lGSWeb"]
                     .location
                 != NSNotFound
          && [makefile rangeOfString: @"/gswapp.make"].location != NSNotFound &&
          [makefile rangeOfString: @"MAIN_MODEL_FILE"].location == NSNotFound,
      @"GSWeb makefiles package components and link the server framework");
  NSDictionary *info = [NSDictionary
      dictionaryWithContentsOfFile:
          [path stringByAppendingPathComponent:
                    [productName stringByAppendingString: @"Info.plist"]]];
  testAssert (
      [[info objectForKey: @"NSPrincipalClass"] isEqual: @"Application"] &&
          [[[info objectForKey: @"defaults"]
              objectForKey: webObjects ? @"WOHost" : @"GSWHost"]
              isEqual: @"127.0.0.1"]
          && [info objectForKey: @"NSMainNibFile"] == nil,
      @"GSWeb metadata configures a local development server without AppKit nibs");
  NSArray *files = [NSArray
      arrayWithObjects: @"main.m", @"Application.h", @"Application.m",
                       @"Main.h", @"Main.m", @"Session.h", @"Session.m",
                       @"DirectAction.h", @"DirectAction.m",
                       [component stringByAppendingPathComponent: @"Main.html"],
                       [component
                           stringByAppendingPathComponent: webObjects
                                                              ? @"Main.wod"
                                                              : @"Main.gswd"],
                       [component
                           stringByAppendingPathComponent: webObjects
                                                              ? @"Main.woo"
                                                              : @"Main.gswi"],
                       @"README.md", nil];
  NSEnumerator *enumerator = [files objectEnumerator];
  NSString *file;
  while ((file = [enumerator nextObject]) != nil)
    testAssert (
        [manager fileExistsAtPath: [path stringByAppendingPathComponent: file]],
        [@"GSWeb starter contains " stringByAppendingString: file]);
  testAssert (
      [[[project settings] objectForKey: @"Executable"] isEqual: product],
      @"GSWeb projects configure a relocatable bundle for Run and Debug");
  NSString *entry = [NSString
      stringWithContentsOfFile: [path stringByAppendingPathComponent: @"main.m"]
                      encoding: NSUTF8StringEncoding
                         error: NULL];
  testAssert (
      [entry rangeOfString: webObjects ? @"WOApplicationMain"
                                      : @"GSWApplicationMain"]
                  .location
              != NSNotFound
          && [entry rangeOfString: webObjects ? @"<WebObjects/WebObjects.h>"
                                             : @"<GSWeb/GSWeb.h>"]
                     .location
                 != NSNotFound,
      @"Each GSWeb mode uses its own header and application entry point");
  testAssert (
      [[[info objectForKey: @"defaults"]
          objectForKey: webObjects ? @"WOPort" : @"GSWPort"] intValue]
              == 9001
          && [[info objectForKey: @"defaults"]
                 objectForKey: webObjects ? @"GSWPort" : @"WOPort"]
                 == nil,
      @"GSWeb modes use their corresponding default names without mixing namespaces");
  if (webObjects)
    testAssert (
        [makefile rangeOfString: @"-lGSWeb"].location == NSNotFound
            && ![manager fileExistsAtPath: [path stringByAppendingPathComponent:
                                                    @"Main.gswc"]],
        @"Compatibility projects do not include native GSWeb linkage or components");
  NSString *probe = [directory stringByAppendingPathComponent: @"Probe.gswa"];
#ifdef GNUSTEP
  NSString *infoPath =
      [probe stringByAppendingPathComponent: @"Resources/Info-gnustep.plist"];
  NSString *executable = [probe stringByAppendingPathComponent: @"Probe"];
#else
  NSString *infoPath =
      [probe stringByAppendingPathComponent: @"Contents/Info.plist"];
  NSString *executable =
      [probe stringByAppendingPathComponent: @"Contents/MacOS/Probe"];
#endif
  [manager createDirectoryAtPath: [infoPath stringByDeletingLastPathComponent]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager createDirectoryAtPath: [executable stringByDeletingLastPathComponent]
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [[NSDictionary dictionaryWithObjectsAndKeys: @"Probe", @"NSExecutable",
                                              @"Probe", @"CFBundleExecutable",
                                              nil] writeToFile: infoPath
                                                    atomically: YES];
  writeExecutable (executable, @"#!/bin/sh\nexit 0\n");
  [[project settings] setObject: probe forKey: @"Executable"];
  testAssert ([[[project buildSystem] findExecutable] isEqual: executable],
              @"Directory-project launch resolves a GSWeb bundle executable");
  [[project settings] setObject: directory forKey: @"Executable"];
  testAssert ([[project buildSystem] findExecutable] == nil,
              @"An ordinary directory cannot be launched as an executable");
  [[project settings] setObject: product forKey: @"Executable"];
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--check-gsweb-build"])
    {
      YCodeBuildSystem *build = [project buildSystem];
      testAssert ([build build], @"Ycode starts the generated GSWeb build");
      waitForBuild (build, NO);
      testAssert (
          [build status] == YCodeBuildStatusSuccess &&
              [[build findExecutable] length] > 0,
          @"Ycode builds the GSWeb application and resolves its bundle executable");
    }
  [project stopWatchingFiles];
}

static void
testGSWebBrowserOpening (void)
{
  YCodeBrowserRoutingTest *routing
      = AUTORELEASE ([[YCodeBrowserRoutingTest alloc] initWithProject: nil]);
  NSURL *url = [NSURL URLWithString: @"http://localhost:9001/"];
  routing->workspaceAvailable = YES;
  routing->systemAvailable = YES;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id previous = [[defaults objectForKey: @"YCodeUseSystemBrowser"] retain];
  [defaults removeObjectForKey: @"YCodeUseSystemBrowser"];
  testAssert ([YCodePreferences useSystemBrowser],
              @"OS browser preference defaults to enabled");
  testAssert ([routing openGSWebURL: url] && routing->systemAttempts == 1
                  && routing->workspaceAttempts == 0,
              @"Default browser routing bypasses the GNUstep browser");
  AppController *preferences = [AppController new];
  [preferences showPrefPanel: nil];
  NSPopUpButton *groups =
      [preferences valueForKeyPath: @"_preferencesController.preferencesGroup"];
  [groups selectItemWithTitle: @"Run"];
  [groups sendAction: [groups action] to: [groups target]];
  NSButton *checkbox = [preferences
      valueForKeyPath: @"_preferencesController.systemBrowserCheckbox"];
  testAssert ([checkbox state] == NSOnState
                  && ![[checkbox superview] isHidden],
              @"Run preferences expose the enabled OS browser checkbox");
  [checkbox performClick: nil];
  testAssert (![YCodePreferences useSystemBrowser],
              @"OS browser checkbox saves the disabled preference");
  [preferences showPrefPanel: nil];
  testAssert ([checkbox state] == NSOffState,
              @"Reopening preferences preserves the browser choice");
  [[preferences valueForKeyPath: @"_preferencesController.preferencesPanel"]
      orderOut: nil];
  [preferences release];
  routing->systemAttempts = 0;
  testAssert (
      [routing openGSWebURL: url] && routing->workspaceAttempts == 1
          && routing->systemAttempts == 0,
      @"A registered workspace browser takes precedence over the OS fallback");
  routing->workspaceAvailable = NO;
  testAssert ([routing openGSWebURL: url] && routing->systemAttempts == 1,
              @"A missing or failed workspace browser uses the OS default");
  routing->systemAvailable = NO;
  testAssert (
      ![routing openGSWebURL: url],
      @"Browser launch failure is reported when neither handler succeeds");
  [YCodePreferences setUseSystemBrowser: YES];
  routing->workspaceAvailable = YES;
  NSUInteger attempts = routing->workspaceAttempts;
  testAssert (
      ![routing openGSWebURL: url] && routing->workspaceAttempts == attempts,
      @"OS browser preference does not switch to GNUstep on launch failure");
  if (previous)
    [defaults setObject: previous forKey: @"YCodeUseSystemBrowser"];
  else
    [defaults removeObjectForKey: @"YCodeUseSystemBrowser"];
  [defaults synchronize];
  RELEASE (previous);
  YCodeBrowserTestBuildSystem *build = AUTORELEASE (
      [[YCodeBrowserTestBuildSystem alloc] initWithProject: nil]);
  NSString *prefix = @"Application running. To use direct connect enter\n";
  NSString *native = [prefix
      stringByAppendingString:
          @"http://127.0.0.1:9123/GSWeb/Starter.gswa/0/\nin your web Browser.\n"];
  [build prepareGSWebRun: YES];
  [build openGSWebBrowserFromOutput: @"http://127.0.0.1:9001/\n"];
  [build openGSWebBrowserFromOutput: [native substringToIndex: [prefix length]
                                                             + 12]];
  testAssert (build->openedURLs == 0,
              @"GSWeb browser waits for the startup marker and complete URL");
  [build openGSWebBrowserFromOutput: native];
  [build openGSWebBrowserFromOutput: native];
  testAssert (build->openedURLs == 1 &&
                  [[build->lastURL absoluteString]
                      isEqual: @"http://127.0.0.1:9123/GSWeb/Starter.gswa/0/"],
              @"GSWeb opens its reported URL with custom port once per run");
  [build prepareGSWebRun: NO];
  [build openGSWebBrowserFromOutput: native];
  testAssert (build->openedURLs == 1,
              @"Ordinary executables do not trigger browser opening");
  [build prepareGSWebRun: YES];
  [build openGSWebBrowserFromOutput:
             [prefix stringByAppendingString: @"file:///tmp/test\n"]];
  testAssert (build->openedURLs == 1, @"GSWeb browser only accepts web URLs");
  [build
      openGSWebBrowserFromOutput:
          [prefix stringByAppendingString:
                      @"http://localhost:9234/WebObjects/Starter.woa/0/\n"]];
  testAssert (build->openedURLs == 2 &&
                  [[build->lastURL port] intValue] == 9234,
              @"A subsequent compatibility run opens its own URL");
}

void
testGSWebProjectTemplates (NSString *directory)
{
  testGSWebBrowserOpening ();
  testGSWebProjectTemplate (directory, NO);
  testGSWebProjectTemplate (directory, YES);
}

void
testUIKitProjectTemplates (NSString *directory)
{
  AppController *controller = AUTORELEASE ([[AppController alloc] init]);
  NSView *accessory = [controller newProjectAccessoryView];
  NSPopUpButton *frameworks = (NSPopUpButton *)[accessory viewWithTag: 102];
  NSPopUpButton *types = (NSPopUpButton *)[accessory viewWithTag: 100];
  testAssert (
      [frameworks numberOfItems] == 4 &&
          [[[frameworks selectedItem] representedObject] isEqual: @"AppKit"],
      @"New applications offer AppKit, UIKit and both GSWeb modes and default to AppKit");
  testAssert ([[frameworks itemAtIndex: 1] isEnabled] ==
                  [YCodeProject supportsUIKitApplications],
              @"UIKit choice reflects installed GNUstep development support");
  [types selectItemAtIndex: 1];
  [NSApp sendAction: [types action] to: [types target] from: types];
  testAssert (![frameworks isEnabled],
              @"Non-application targets disable the app framework choice");
  [types selectItemAtIndex: 0];
  [NSApp sendAction: [types action] to: [types target] from: types];
  testAssert ([frameworks isEnabled],
              @"Application targets enable the framework choice");
  if (![YCodeProject supportsUIKitApplications])
    {
      testAssert (
          [YCodeProject
              createNewProjectAtPath: [directory stringByAppendingPathComponent:
                                                    @"UnavailableUIKit"]
                                name: @"UnavailableUIKit"
                                type: @"Xcode"
                         productType: @"Application"
                applicationFramework: @"UIKit"]
              == nil,
          @"Unavailable UIKit templates fail before writing a project");
      return;
    }
  NSArray *formats = [NSArray
      arrayWithObjects: @"Xcode", @"ProjectCenter", @"GNUmakefile", nil];
  NSUInteger i;
  for (i = 0; i < [formats count]; i++)
    {
      NSString *appKitName =
          [NSString stringWithFormat: @"AppKitStarter%lu", (unsigned long)i];
      NSString *appKitRoot =
          [directory stringByAppendingPathComponent: appKitName];
      YCodeProject *appKitProject =
          [YCodeProject createNewProjectAtPath: appKitRoot
                                          name: appKitName
                                          type: [formats objectAtIndex: i]
                                   productType: @"Application"];
      NSDictionary *appKitInfo = [NSDictionary
          dictionaryWithContentsOfFile:
              [appKitRoot
                  stringByAppendingPathComponent:
                      [appKitName stringByAppendingString: @"Info.plist"]]];
      testAssert (
          appKitProject != nil &&
              [[appKitInfo objectForKey: @"NSPrincipalClass"]
                  isEqual: @"NSApplication"]
              &&
              [[appKitInfo objectForKey: @"NSMainNibFile"] isEqual: @"MainMenu"],
          @"Existing creation API keeps AppKit applications as the default in all formats");
      NSString *name =
          [NSString stringWithFormat: @"UIKitStarter%lu", (unsigned long)i];
      NSString *root = [directory stringByAppendingPathComponent: name];
      YCodeProject *project =
          [YCodeProject createNewProjectAtPath: root
                                          name: name
                                          type: [formats objectAtIndex: i]
                                   productType: @"Application"
                          applicationFramework: @"UIKit"];
#ifndef GNUSTEP
      if (i != 0)
        {
          testAssert (
              project == nil
                  && ![[NSFileManager defaultManager] fileExistsAtPath: root],
              @"Apple UIKit rejects GNUstep-only formats before creating files");
          continue;
        }
#endif
      testAssert (project != nil,
                  @"Create UIKit applications in supported formats");
      NSDictionary *info = [NSDictionary
          dictionaryWithContentsOfFile:
              [root stringByAppendingPathComponent:
                        [name stringByAppendingString: @"Info.plist"]]];
      testAssert (
          [[info objectForKey: @"NSPrincipalClass"] isEqual: @"UIApplication"]
              && ![info objectForKey: @"NSMainNibFile"]
              && ![[NSFileManager defaultManager]
                  fileExistsAtPath:
                      [root stringByAppendingPathComponent: @"MainMenu.xib"]],
          @"UIKit metadata has no AppKit main nib");
      NSString *main =
          [NSString stringWithContentsOfFile:
                        [root stringByAppendingPathComponent: @"main.m"]
                                    encoding: NSUTF8StringEncoding
                                       error: NULL];
      testAssert (
          [main rangeOfString: @"UIApplicationMain"].location != NSNotFound,
          @"UIKit starters launch the application delegate through UIApplicationMain");
      if (i != 2)
        {
          PBXTarget *target = [[[project project] targets] objectAtIndex: 0];
          if (i == 0)
            {
              NSEnumerator *configurations = [[[target buildConfigurationList]
                  buildConfigurations] objectEnumerator];
              XCBuildConfiguration *configuration;
              while ((configuration = [configurations nextObject]) != nil)
                {
                  NSDictionary *settings = [configuration buildSettings];
                  testAssert (
                      [[settings objectForKey: @"SDKROOT"]
                          isEqual: @"iphonesimulator"]
                          && [[settings objectForKey: @"SUPPORTED_PLATFORMS"]
                              isEqual: @"iphoneos iphonesimulator"]
                          && [[settings objectForKey: @"TARGETED_DEVICE_FAMILY"]
                              isEqual: @"1,2"]
                          &&
                          [[settings objectForKey: @"PRODUCT_BUNDLE_IDENTIFIER"]
                              isEqual: [info
                                          objectForKey: @"CFBundleIdentifier"]],
                      @"UIKit Xcode configurations select an Apple SDK and matching app identity without absolute host paths");
                }
            }
          NSEnumerator *phases = [[target buildPhases] objectEnumerator];
          PBXBuildPhase *phase;
          BOOL linked = NO;
          while ((phase = [phases nextObject]) != nil)
            if ([phase isKindOfClass: [PBXFrameworksBuildPhase class]])
              {
                NSEnumerator *files = [[phase files] objectEnumerator];
                PBXBuildFile *file;
                while ((file = [files nextObject]) != nil)
                  if ([[[[file fileRef] path] lastPathComponent]
                          isEqual: @"UIKit.framework"])
                    {
                      linked = YES;
                      testAssert (
                          [[[file fileRef] lastKnownFileType]
                              isEqual: @"wrapper.framework"],
                          @"UIKit is serialized as a framework so Apple Xcode links it");
                      testAssert (
                          [[[file fileRef] sourceTree] isEqual: @"SDKROOT"]
                              && ![[[file fileRef] path] isAbsolutePath],
                          @"UIKit framework references are SDK-relative on every host");
                    }
              }
          testAssert (
              linked,
              @"UIKit projects link UIKit through the framework phase");
        }
      if (i != 0)
        {
          NSString *makefile = [NSString
              stringWithContentsOfFile:
                  [root stringByAppendingPathComponent: @"GNUmakefile"]
                              encoding: NSUTF8StringEncoding
                                 error: NULL];
          testAssert ([makefile rangeOfString: @"_GUI_LIBS += -lUIKit"].location
                              != NSNotFound
                          &&
                          [makefile rangeOfString: @"MAIN_MODEL_FILE"].location
                              == NSNotFound,
                      @"UIKit makefiles link UIKit without an AppKit model");
        }
    }
}

void
testAppKitResourceTypes (NSString *directory)
{
  NSString *root =
      [directory stringByAppendingPathComponent: @"AppKit Resource Types"];
  YCodeProject *project = [YCodeProject createNewProjectAtPath: root
                                                          name: @"AppKitStarter"
                                                          type: @"Xcode"
                                                   productType: @"Application"];
  testAssert (project != nil,
              @"Create an AppKit project for native resource validation");
  YCodeProject *reopened = AUTORELEASE ([[YCodeProject alloc] init]);
  testAssert ([reopened
                  readFromURL: [NSURL fileURLWithPath: [project projectPath]]
                       ofType: @"YCodeXcodeProjectType"
                        error: NULL],
              @"Reopen the serialized AppKit project");
  PBXNativeTarget *target = [[[reopened project] targets] lastObject];
  testAssert (
      [[[target productReference] explicitFileType]
          isEqual: @"wrapper.application"],
      @"Serialized AppKit product is an application bundle, not a XIB");
  BOOL found = NO;
  NSEnumerator *phases = [[target buildPhases] objectEnumerator];
  PBXBuildPhase *phase;
  while ((phase = [phases nextObject]) != nil)
    if ([phase isKindOfClass: [PBXResourcesBuildPhase class]])
      {
        NSEnumerator *files = [[phase files] objectEnumerator];
        PBXBuildFile *file;
        while ((file = [files nextObject]) != nil)
          if ([[[file fileRef] path] isEqual: @"MainMenu.xib"])
            {
              found = YES;
              testAssert (
                  [[[file fileRef] lastKnownFileType] isEqual: @"file.xib"],
                  @"Xcode's Resources phase recognizes MainMenu.xib as a compilable interface");
            }
      }
  testAssert (found, @"MainMenu.xib is included in the Resources build phase");
  NSDictionary *info = [NSDictionary
      dictionaryWithContentsOfFile:
          [root stringByAppendingPathComponent: @"AppKitStarterInfo.plist"]];
  testAssert ([[info objectForKey: @"NSMainNibFile"] isEqual: @"MainMenu"],
              @"The app loads the compiled MainMenu nib on macOS");
}

void
testNewProjectTemplates (NSString *temporaryDirectory)
{
  AppController *controller = AUTORELEASE ([AppController new]);
  NSView *accessory = [controller newProjectAccessoryView];
  NSPopUpButton *types = (NSPopUpButton *)[accessory viewWithTag: 100];
  NSPopUpButton *formats = (NSPopUpButton *)[accessory viewWithTag: 101];
  testAssert (
      [types numberOfItems] == [[YCodeProject newProjectTypes] count] &&
          [types itemWithTitle: @"Message Tool"] != nil &&
          [formats numberOfItems] == 3,
      @"New-project accessory offers built-in and installed target kinds and all three project formats");
  testAssert (
      [[[types selectedItem] representedObject] isEqual: @"Application"],
      @"New projects default to the application template");
  [types selectItemWithTitle: @"Aggregate"];
  [NSApp sendAction: [types action] to: [types target] from: types];
  testAssert (![formats isEnabled] &&
                  [[[formats selectedItem] representedObject]
                      isEqual: @"ProjectCenter"],
              @"Aggregate selects ProjectCenter format");
  [types selectItemAtIndex: 0];
  [NSApp sendAction: [types action] to: [types target] from: types];
  testAssert ([formats isEnabled], @"Application restores format choice");
  NSUInteger originalDocumentCount =
      [[[NSDocumentController sharedDocumentController] documents] count];
  NSTimer *timer =
      [NSTimer timerWithTimeInterval: 0.1
                              target: [YCodeNewProjectPanelTest class]
                            selector: @selector (cancelPanel:)
                            userInfo: nil
                             repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  [controller newProject: nil];
  [timer invalidate];
  testAssert (
      [[[NSDocumentController sharedDocumentController] documents] count]
          == originalDocumentCount,
      @"Cancelling the location panel does not create a project");
  timer = [NSTimer timerWithTimeInterval: 0.1
                                  target: [YCodeNewProjectPanelTest class]
                                selector: @selector (cancelPanel:)
                                userInfo: temporaryDirectory
                                 repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  [controller newProject: nil];
  [timer invalidate];
  NSString *createdRoot =
      [temporaryDirectory stringByAppendingPathComponent: @"Named New App"];
  NSString *createdPackage =
      [createdRoot stringByAppendingPathComponent: @"Named New App.xcodeproj"];
  testAssert (
      [[NSFileManager defaultManager] fileExistsAtPath: createdPackage] &&
          [[NSFileManager defaultManager]
              fileExistsAtPath: [createdRoot stringByAppendingPathComponent:
                                                @"ProjectObject.m"]],
      @"Create uses the typed name for a new project folder and the selected Bundle template");
  NSEnumerator *createdDocuments =
      [[NSArray arrayWithArray: [[NSDocumentController sharedDocumentController]
                                   documents]] objectEnumerator];
  YCodeProject *createdDocument;
  while ((createdDocument = [createdDocuments nextObject]) != nil)
    if ([[createdDocument projectPath] isEqual: createdPackage])
      [createdDocument close];
  NSArray *kinds = [YCodeProject standardProjectTypes];
  NSArray *products = [NSArray
      arrayWithObjects: @"application", @"tool", @"bundle", @"framework",
                       @"library.dynamic", @"library.static", nil];
  NSUInteger format, index;
  for (format = 0; format < 3; format++)
    {
      for (index = 0; index < [kinds count]; index++)
        {
          NSString *kind = [kinds objectAtIndex: index];
          if (index >= [products count] && format != 1)
            continue;
          NSString *name = [NSString
              stringWithFormat: @"Starter%lu%@", (unsigned long)format, kind];
          NSString *root =
              [temporaryDirectory stringByAppendingPathComponent: name];
          NSString *projectFormat = format == 0   ? @"Xcode"
                                    : format == 1 ? @"ProjectCenter"
                                                  : @"GNUmakefile";
          YCodeProject *document =
              [YCodeProject createNewProjectAtPath: root
                                              name: name
                                              type: projectFormat
                                       productType: kind];
          testAssert (document != nil,
                      [NSString stringWithFormat: @"Create %@ %@ project",
                                                 projectFormat, kind]);
          if (!document)
            continue;
          PBXTarget *target
              = format == 2 ? nil
                            : [[[document project] targets] objectAtIndex: 0];
          if (format != 2 && index < [products count])
            testAssert ([[target productType]
                            isEqual: [@"com.apple.product-type."
                                        stringByAppendingString:
                                            [products objectAtIndex: index]]],
                        @"Selected project kind determines the product type");
          YCodeProject *reopened = AUTORELEASE ([YCodeProject new]);
          testAssert (
              [reopened readFromURL: [document fileURL]
                             ofType: [document fileType]
                              error: NULL],
              @"Created project can be reopened in its selected format");
          if (format == 2)
            {
              testAssert (
                  [document isDirectoryProject] &&
                      [reopened isDirectoryProject] &&
                      [[document projectPath] isEqual: root] &&
                      [[document fileType] isEqual: @"YCodeMakeProjectType"],
                  @"GNUmakefile creation and reopening use the directory project workflow");
              NSFileManager *manager = [NSFileManager defaultManager];
              testAssert (
                  [manager
                      fileExistsAtPath:
                          [root stringByAppendingPathComponent: @"GNUmakefile"]]
                      && ![manager
                          fileExistsAtPath:
                              [root stringByAppendingPathComponent:
                                        [name stringByAppendingPathExtension:
                                                  @"pcproj"]]]
                      && ![manager
                          fileExistsAtPath:
                              [root stringByAppendingPathComponent:
                                        [name stringByAppendingPathExtension:
                                                  @"xcodeproj"]]],
                  @"GNUmakefile format creates a makefile without either project package");
            }
          if ([kind isEqual: @"Application"])
            {
              NSDictionary *info = [NSDictionary
                  dictionaryWithContentsOfFile:
                      [root stringByAppendingPathComponent:
                                [name stringByAppendingString: @"Info.plist"]]];
              testAssert (
                  [[info objectForKey: @"NSMainNibFile"] isEqual: @"MainMenu"],
                  @"Application metadata loads the starter interface");
              NSString *xib = [NSString
                  stringWithContentsOfFile:
                      [root stringByAppendingPathComponent: @"MainMenu.xib"]
                                  encoding: NSUTF8StringEncoding
                                     error: NULL];
              testAssert (
                  [xib rangeOfString: @"customClass=\"AppController\""].location
                          != NSNotFound
                      && [xib rangeOfString: @"property=\"window\""].location
                             != NSNotFound
                      &&
                      [xib rangeOfString: @"selector=\"terminate:\""].location
                          != NSNotFound,
                  @"Starter XIB connects AppController, window, and Quit action");
              testAssert (
                  [[NSFileManager defaultManager]
                      fileExistsAtPath: [root stringByAppendingPathComponent:
                                                 @"AppController.m"]],
                  @"Application includes AppController implementation");
              BOOL sourceFound = NO, resourceFound = NO;
              NSEnumerator *phases = [[target buildPhases] objectEnumerator];
              PBXBuildPhase *phase;
              while ((phase = [phases nextObject]) != nil)
                {
                  NSEnumerator *files = [[phase files] objectEnumerator];
                  PBXBuildFile *file;
                  while ((file = [files nextObject]) != nil)
                    {
                      if ([phase isKindOfClass: [PBXSourcesBuildPhase class]] &&
                          [[[file fileRef] path] isEqual: @"AppController.m"])
                        sourceFound = YES;
                      if ([phase isKindOfClass: [PBXResourcesBuildPhase class]]
                          && [[[file fileRef] path] isEqual: @"MainMenu.xib"])
                        resourceFound = YES;
                    }
                }
              if (format != 2)
                testAssert (
                    sourceFound && resourceFound,
                    @"Application source and XIB participate in the build");
            }
          else
            {
              testAssert (
                  ![[NSFileManager defaultManager]
                      fileExistsAtPath: [root stringByAppendingPathComponent:
                                                 @"MainMenu.xib"]],
                  @"Non-application templates do not include an application interface");
            }
          testAssert (
              [YCodeProject createNewProjectAtPath: root
                                              name: name
                                              type: projectFormat
                                       productType: kind]
                  == nil,
              @"New-project creation does not overwrite an existing project");
        }
    }
  testAssert ([YCodeProject
                  createNewProjectAtPath:
                      [temporaryDirectory
                          stringByAppendingPathComponent: @"Unsupported"]
                                    name: @"Unsupported"
                                    type: @"Xcode"
                             productType: @"Unknown"]
                  == nil,
              @"Unsupported project kinds are rejected");
}

void
testProjectCreationInSelectedDirectory (NSString *temporaryDirectory)
{
  AppController *controller = AUTORELEASE ([AppController new]);
  NSUInteger format;
  for (format = 0; format < 3; format++)
    {
      NSString *name = format == 0   ? @"Selected App Folder"
                       : format == 1 ? @"Selected Tool Folder"
                                     : @"Selected Make Folder";
      NSString *directory =
          [temporaryDirectory stringByAppendingPathComponent: name];
      [[NSFileManager defaultManager] createDirectoryAtPath: directory
                                withIntermediateDirectories: YES
                                                 attributes: nil
                                                      error: NULL];
      [controller
          createNewProjectAtURL: [NSURL fileURLWithPath: directory]
                         format: format == 0   ? @"Xcode"
                                : format == 1 ? @"ProjectCenter"
                                              : @"GNUmakefile"
                    productType: format == 0 ? @"Application" : @"Tool"];
      NSString *package
          = format == 2
                ? directory
                : [directory
                      stringByAppendingPathComponent:
                          [name
                              stringByAppendingPathExtension: format == 0
                                                                 ? @"xcodeproj"
                                                                 : @"pcproj"]];
      testAssert (
          [[NSFileManager defaultManager] fileExistsAtPath: package],
          @"Selected directory supplies the project name and contains the project");
      testAssert (
          [[NSFileManager defaultManager]
              fileExistsAtPath: [directory
                                   stringByAppendingPathComponent: @"main.m"]]
              && ![[NSFileManager defaultManager]
                  fileExistsAtPath: [directory
                                       stringByAppendingPathComponent: name]],
          @"Create writes source directly into the selected folder, without another directory");
      NSEnumerator *documents = [[NSArray
          arrayWithArray: [[NSDocumentController sharedDocumentController]
                             documents]] objectEnumerator];
      YCodeProject *document;
      BOOL opened = NO;
      while ((document = [documents nextObject]) != nil)
        {
          if ([[document projectPath] isEqual: package])
            {
              opened = YES;
              [document close];
            }
        }
      testAssert (opened,
                  @"Created project opens immediately without a name prompt");
    }
}
