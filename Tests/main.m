/*
 * Tests for libs-xcode.
 */

#import <Foundation/Foundation.h>
#import <XCode/GSXCCommon.h>

#import <XCode/PBXCoder.h>
#import <XCode/PBXContainer.h>
#import <XCode/PBXProject.h>
#import <XCode/PBXGroup.h>
#import <XCode/PBXProject+Testing.h>
#import <XCode/PBXFileReference.h>
#import <XCode/XCScheme.h>

#import "ToolDelegate.h"
#import "ArgPair.h"
#import <XCode/GSXCBuildContext.h>
#import <XCode/XCBuildConfiguration.h>
#import <XCode/XCConfigurationList.h>
#import <XCode/PBXNativeTarget.h>
#import <XCode/PBXTargetDependency.h>
#import <XCode/PBXFrameworksBuildPhase.h>
#import <XCode/PBXResourcesBuildPhase.h>
#import <XCode/PBXSourcesBuildPhase.h>
#import <XCode/PBXBuildFile.h>
#import <XCode/GSXCBuildDatabase.h>
#import <XCode/NSString+PBXAdditions.h>

@interface PBXFrameworksBuildPhase (LinkTest)
- (NSString *) linkString;
- (NSString *) systemLinkString;
@end

static int failures = 0;

static void
testAssert (BOOL condition, NSString *message)
{
  if (condition == NO)
    {
      NSLog (@"FAIL: %@", message);
      failures++;
    }
}

static XCBuildConfiguration *
configuration (NSDictionary *settings)
{
  return AUTORELEASE ([[XCBuildConfiguration alloc]
       initWithName: @"Debug"
      buildSettings: [NSMutableDictionary dictionaryWithDictionary: settings]]);
}

static XCConfigurationList *
configurationList (NSDictionary *settings)
{
  XCConfigurationList *list = AUTORELEASE ([[XCConfigurationList alloc]
      initWithConfigurations: [NSMutableArray
                                 arrayWithObject: configuration (settings)]]);
  [list setDefaultConfigurationName: @"Debug"];
  return list;
}

@interface SettingsTarget : PBXNativeTarget
{
@public
  NSArray *observed;
}
@end
@implementation SettingsTarget
- (BOOL) build
{
  [[self buildConfigurationList] applyDefaultConfiguration];
  ASSIGN (observed, [[GSXCBuildContext sharedBuildContext]
                        objectForKey: @"OTHER_LDFLAGS"]);
  return YES;
}
- (void) dealloc
{
  [observed release];
  [super dealloc];
}
@end

static void
testBuildSettingInheritance (void)
{
  NSUInteger i;
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  NSArray *projectFlags =
      [NSArray arrayWithObjects: @"-framework", @"UIKit", nil];
  PBXCoder *coder = AUTORELEASE ([[PBXCoder alloc]
      initWithContentsOfFile: @"../libs-xcode.xcodeproj/project.pbxproj"]);
  PBXContainer *container = [coder unarchive];
  PBXProject *project = [container rootObject];
  [project setContainer: container];
  [project
      setBuildConfigurationList: configurationList ([NSDictionary
                                    dictionaryWithObject: projectFlags
                                                  forKey: @"OTHER_LDFLAGS"])];
  SettingsTarget *first = AUTORELEASE ([[SettingsTarget alloc] init]);
  SettingsTarget *second = AUTORELEASE ([[SettingsTarget alloc] init]);
  [first setName: @"First"];
  [second setName: @"Second"];
  [first setBuildConfigurationList:
             configurationList ([NSDictionary
                 dictionaryWithObject: [NSArray
                                          arrayWithObjects: @"$(inherited)",
                                                           @"-framework",
                                                           @"Foundation", nil]
                               forKey: @"OTHER_LDFLAGS"])];
  [second
      setBuildConfigurationList: configurationList ([NSDictionary dictionary])];
  [project setTargets: [NSMutableArray arrayWithObjects: first, second, nil]];
  NSArray *expected = [projectFlags
      arrayByAddingObjectsFromArray: [NSArray arrayWithObjects: @"-framework",
                                                              @"Foundation",
                                                              nil]];
  for (i = 0; i < 2; i++)
    {
      testAssert ([project build], @"settings-only project builds");
      testAssert ([first->observed isEqual: expected],
                  @"target inherits project flags exactly once");
      testAssert (
          [second->observed isEqual: projectFlags],
          @"sibling target retains project flags without sibling overrides");
      testAssert ([context currentContext] == nil,
                  @"target context is popped on repeated builds");
    }
  [context contextDictionaryForName: @"Override"];
  [configuration ([NSDictionary dictionaryWithObject: projectFlags
                                              forKey: @"OTHER_LDFLAGS"]) apply];
  [configuration ([NSDictionary
      dictionaryWithObject: @"${inherited} -framework 'Framework With Spaces'"
                    forKey: @"OTHER_LDFLAGS"]) apply];
  testAssert (
      [[context objectForKey: @"OTHER_LDFLAGS"]
          isEqual: [projectFlags
                      arrayByAddingObjectsFromArray:
                          [NSArray arrayWithObjects: @"-framework",
                                                    @"Framework With Spaces",
                                                    nil]]],
      @"string flags preserve quoted arguments and expand inherited arrays");
  [configuration ([NSDictionary
      dictionaryWithObject: [NSArray arrayWithObject: @"-lOnlyTarget"]
                    forKey: @"OTHER_LDFLAGS"]) apply];
  testAssert ([[context objectForKey: @"OTHER_LDFLAGS"]
                  isEqual: [NSArray arrayWithObject: @"-lOnlyTarget"]],
              @"override without inherited replaces parent");
  [configuration ([NSDictionary dictionaryWithObject: @"parent"
                                              forKey: @"GSXC_TEST_SETTING"])
      apply];
  [configuration ([NSDictionary dictionaryWithObject: @"$(inherited)-child"
                                              forKey: @"GSXC_TEST_SETTING"])
      apply];
  testAssert (
      [[context objectForKey: @"GSXC_TEST_SETTING"] isEqual: @"parent-child"],
      @"scalar inheritance");
  PBXFrameworksBuildPhase *phase
      = AUTORELEASE ([[PBXFrameworksBuildPhase alloc] init]);
  [phase setTarget: first];
  testAssert ([[phase linkString] rangeOfString: @"-lOnlyTarget"].location
                  != NSNotFound,
              @"ordinary linker flags are emitted");
  [context setObject: @"com.apple.product-type.bundle.unit-test"
              forKey: @"PRODUCT_TYPE"];
  NSString *testLink = [phase linkString];
  testAssert (
      [testLink rangeOfString: @"-lXCTest"].location != NSNotFound &&
          [testLink rangeOfString: @"-framework XCTest"].location == NSNotFound,
      @"test bundles link XCTest through the GNUstep framework mapping");
  [configuration ([NSDictionary dictionaryWithObject: @"-framework XCTest"
                                              forKey: @"OTHER_LDFLAGS"]) apply];
  testAssert (
      [[[phase linkString] componentsSeparatedByString: @"-lXCTest"] count]
          == 2,
      @"explicit XCTest linkage is not duplicated");
  [context popCurrentContext];
  unsetenv ("GSXC_TEST_SETTING");
}

static void
testHeaderSearchPaths (void)
{
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  NSString *key = @"HEADER_SEARCH_PATHS";
  [context contextDictionaryForName: @"HeaderSearchPaths"];
  [configuration ([NSDictionary dictionaryWithObject: @"$(SRCROOT)/UIKitTest"
                                              forKey: key]) apply];
  testAssert (
      [[context objectForKey: key]
          isEqual: [NSArray arrayWithObject: @"$(SRCROOT)/UIKitTest"]],
      @"single string header path becomes an array for source compilation");

  NSArray *parent =
      [NSArray arrayWithObjects: @"Parent Headers", @"Other", nil];
  [configuration ([NSDictionary dictionaryWithObject: parent
                                              forKey: key]) apply];
  testAssert ([[context objectForKey: key] isEqual: parent],
              @"array header paths preserve spaces");
  [configuration ([NSDictionary
      dictionaryWithObject:
          @"$(inherited) \"$(SRCROOT)/Quoted Headers\" 'Single Quoted' Escaped\\ Path"
                    forKey: key]) apply];
  NSArray *expected = [parent
      arrayByAddingObjectsFromArray:
          [NSArray arrayWithObjects: @"$(SRCROOT)/Quoted Headers",
                                    @"Single Quoted", @"Escaped Path", nil]];
  testAssert (
      [[context objectForKey: key] isEqual: expected],
      @"string paths preserve quotes, escapes, and inherited array boundaries");
  [configuration ([NSDictionary dictionaryWithObject: @"${inherited} Extra"
                                              forKey: key]) apply];
  testAssert ([[context objectForKey: key]
                  isEqual: [expected arrayByAddingObject: @"Extra"]],
              @"brace inheritance works for header paths");
  [configuration ([NSDictionary dictionaryWithObject: @"Replacement"
                                              forKey: key]) apply];
  testAssert ([[context objectForKey: key]
                  isEqual: [NSArray arrayWithObject: @"Replacement"]],
              @"header paths without inherited replace parent paths");
  [configuration ([NSDictionary dictionaryWithObject: @"" forKey: key]) apply];
  testAssert ([[context objectForKey: key] isEqual: [NSArray array]],
              @"empty string header paths become an empty array");
  [context popCurrentContext];
}

static void
testBuildtoolArgumentParsing (void)
{
  ToolDelegate *delegate = AUTORELEASE ([[ToolDelegate alloc] init]);
  NSDictionary *args = [delegate parseArguments];
  ArgPair *pair = nil;

  testAssert (args != nil, @"parseArguments should return a dictionary");

  pair = [args objectForKey: @"-project"];
  testAssert ([[pair value] isEqualToString: @"Sample.xcodeproj"],
              @"-project should accept a path value");

  pair = [args objectForKey: @"-workspace"];
  testAssert ([[pair value] isEqualToString: @"Sample.xcworkspace"],
              @"-workspace should accept a path value");

  pair = [args objectForKey: @"-target"];
  testAssert ([[pair value] isEqualToString: @"SampleTarget"],
              @"-target should accept a target name");

  pair = [args objectForKey: @"-scheme"];
  testAssert ([[pair value] isEqualToString: @"SampleScheme"],
              @"-scheme should accept a scheme name");

  pair = [args objectForKey: @"-configuration"];
  testAssert ([[pair value] isEqualToString: @"Debug"],
              @"-configuration should accept a configuration name");

  testAssert ([args objectForKey: @"-alltargets"] != nil,
              @"-alltargets should be accepted without a value");

  testAssert ([args objectForKey: @"build"] != nil,
              @"build should remain an accepted sub-command");
}

@interface OperationToolDelegate : ToolDelegate
{
@public
  NSDictionary *arguments;
}
@end

@implementation OperationToolDelegate
- (NSDictionary *) parseArguments
{
  return arguments;
}
@end

static NSDictionary *
operationArguments (NSString *path)
{
  ArgPair *pair = AUTORELEASE ([[ArgPair alloc] init]);
  [pair setArgument: @"-project"];
  [pair setValue: path];
  return [NSDictionary dictionaryWithObject: pair forKey: @"-project"];
}

static void
testBuildtoolOperationResults (void)
{
  OperationToolDelegate *delegate
      = AUTORELEASE ([[OperationToolDelegate alloc] init]);
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *directory = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[NSProcessInfo processInfo]
                                         globallyUniqueString]];
  NSString *path =
      [directory stringByAppendingPathComponent: @"project.pbxproj"];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];

  delegate->arguments = nil;
  testAssert (![delegate process], @"invalid arguments fail the operation");
  delegate->arguments = operationArguments (@"unsupported.project");
  testAssert (![delegate process],
              @"explicit unsupported paths do not build another project");
  delegate->arguments = operationArguments (path);
  testAssert (![delegate process],
              @"missing project files fail the operation");

  NSMutableDictionary *fixture = [NSMutableDictionary
      dictionaryWithContentsOfFile: @"../libs-xcode.xcodeproj/project.pbxproj"];
  NSMutableDictionary *objects = [NSMutableDictionary
      dictionaryWithDictionary: [fixture objectForKey: @"objects"]];
  NSString *rootKey = [fixture objectForKey: @"rootObject"];
  NSMutableDictionary *root = [NSMutableDictionary
      dictionaryWithDictionary: [objects objectForKey: rootKey]];
  [root setObject: [NSArray array] forKey: @"targets"];
  [objects setObject: root forKey: rootKey];
  [fixture setObject: objects forKey: @"objects"];
  [fixture writeToFile: path atomically: YES];
  testAssert ([delegate process],
              @"successful project operations return success");

  [manager removeItemAtPath: directory error: NULL];
}

static void
testFrameworkResourcesAndEnvironment (void)
{
  NSBundle *bundle = [NSBundle bundleForClass: [PBXFrameworksBuildPhase class]];
  NSString *path = [bundle pathForResource: @"Framework-mapping"
                                    ofType: @"plist"];
  NSDictionary *mapping = [NSDictionary dictionaryWithContentsOfFile: path];
  testAssert ([[mapping objectForKey: @"Mapped"] objectForKey: @"Foundation"]
                  != nil,
              @"framework bundle contains its framework mapping");

  const char *oldValue = getenv ("GSXC_TEST_LIVE_ENVIRONMENT");
  NSString *savedValue
      = oldValue ? [NSString stringWithUTF8String: oldValue] : nil;
  setenv ("GSXC_TEST_LIVE_ENVIRONMENT", "first", 1);
  testAssert ([[@"$(GSXC_TEST_LIVE_ENVIRONMENT)"
                  stringByReplacingEnvironmentVariablesWithValues]
                  isEqualToString: @"first"],
              @"environment expansion reads live process variables");
  setenv ("GSXC_TEST_LIVE_ENVIRONMENT", "second", 1);
  testAssert ([[@"$(GSXC_TEST_LIVE_ENVIRONMENT)"
                  stringByReplacingEnvironmentVariablesWithValues]
                  isEqualToString: @"second"],
              @"environment expansion sees subsequent changes");
  if (savedValue != nil)
    setenv ("GSXC_TEST_LIVE_ENVIRONMENT", [savedValue UTF8String], 1);
  else
    unsetenv ("GSXC_TEST_LIVE_ENVIRONMENT");
}

static void
testApplicationAssetCatalog (void)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *root = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[NSProcessInfo processInfo]
                                         globallyUniqueString]];
  NSString *original = [manager currentDirectoryPath];
  NSString *source = [root stringByAppendingPathComponent: @"SampleApp"];
  NSString *catalog =
      [source stringByAppendingPathComponent: @"Assets.xcassets"];
  NSString *imageSet =
      [catalog stringByAppendingPathComponent: @"Logo.imageset"];
  NSString *app = [root stringByAppendingPathComponent: @"Sample App.app"];
  NSString *output =
      [app stringByAppendingPathComponent:
               @"Resources/Assets.xcassets/Logo.imageset/Contents.json"];
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  PBXNativeTarget *target = AUTORELEASE ([[PBXNativeTarget alloc] init]);
  PBXResourcesBuildPhase *phase
      = AUTORELEASE ([[PBXResourcesBuildPhase alloc] init]);
  PBXBuildFile *file = AUTORELEASE ([[PBXBuildFile alloc] init]);

  [context contextDictionaryForName: @"AssetCatalog"];
  [context setObject: app forKey: @"PRODUCT_OUTPUT_DIR"];
  [target setName: @"SampleApp"];
  [phase setTarget: target];
  [phase setFiles: [NSMutableArray array]];
  testAssert (
      [manager createDirectoryAtPath: imageSet
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL]
          && [@"{}"
              writeToFile: [imageSet
                              stringByAppendingPathComponent: @"Contents.json"]
               atomically: YES
                 encoding: NSUTF8StringEncoding
                    error: NULL],
      @"Create a nested asset catalog fixture");
  testAssert ([manager changeCurrentDirectoryPath: root],
              @"Enter test project");
  testAssert (
      [phase build] &&
          [[NSString stringWithContentsOfFile: output
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"{}"],
      @"An unlisted asset catalog is copied into application resources");

  [file setFileRef: AUTORELEASE (
                       [[PBXFileReference alloc] initWithPath: catalog])];
  [phase setFiles: [NSMutableArray arrayWithObject: file]];
  testAssert (
      [@"existing" writeToFile: output
                    atomically: YES
                      encoding: NSUTF8StringEncoding
                         error: NULL]
          && [phase build] &&
          [[NSString stringWithContentsOfFile: output
                                     encoding: NSUTF8StringEncoding
                                        error: NULL] isEqual: @"existing"],
      @"A listed catalog does not replace an existing directory");
  [manager changeCurrentDirectoryPath: original];
  [context popCurrentContext];
  [manager removeItemAtPath: root error: NULL];
}

static void
testGeneratedBundleExecutable (void)
{
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  PBXResourcesBuildPhase *phase = AUTORELEASE ([PBXResourcesBuildPhase new]);
  PBXProject *project = AUTORELEASE ([PBXProject new]);
  PBXNativeTarget *target = AUTORELEASE ([PBXNativeTarget new]);
  [project setDevelopmentRegion: @"fr"];
  [target setProject: project];
  [phase setTarget: target];
  const char *oldValue = getenv ("GSXC_TEST_OWNER");
  NSString *savedValue
      = oldValue ? [NSString stringWithUTF8String: oldValue] : nil;
  setenv ("GSXC_TEST_OWNER", "A \"quoted\" name", 1);
  NSArray *names =
      [NSArray arrayWithObjects: @"Host App", @"Hosted Tests", nil];
  NSEnumerator *enumerator = [names objectEnumerator];
  NSString *name;
  while ((name = [enumerator nextObject]) != nil)
    {
      [context contextDictionaryForName: name];
      [context setObject: name forKey: @"EXECUTABLE_NAME"];
      BOOL host = [name isEqual: @"Host App"];
      if (host)
        [context setObject: @"de" forKey: @"DEVELOPMENT_LANGUAGE"];
      NSDictionary *settings = [NSDictionary
          dictionaryWithObject: @"Copyright $(GSXC_TEST_OWNER)"
                        forKey: @"INFOPLIST_KEY_NSHumanReadableCopyright"];
      [context setObject: configurationList (settings) forKey: @"buildConfig"];
      NSString *output = [phase generateInfoPlistOutput: @"Info.plist"
                                           withIconFile: nil];
      NSDictionary *plist = [output propertyList];
      testAssert (
          [[plist objectForKey: @"CFBundleDevelopmentRegion"]
              isEqual: host ? @"de" : @"fr"],
          @"Generated region uses the target setting or project region");
      testAssert ([[plist objectForKey: @"NSHumanReadableCopyright"]
                      isEqual: @"Copyright A \"quoted\" name"],
                  @"Generated plist expands and escapes environment values");
      testAssert (
          [[plist objectForKey: @"CFBundleExecutable"] isEqual: name],
          @"Generated Info.plist names the current target executable, including spaces");
      testAssert (
          [plist objectForKey: @"CFBundlExecutable"] == nil,
          @"Generated Info.plist does not use the misspelled executable key");
#ifdef GNUSTEP
      testAssert (
          [[plist objectForKey: @"NSExecutable"] isEqual: name],
          @"Generated GNUstep test bundle identifies its loadable executable");
#endif
      [context popCurrentContext];
    }
  if (savedValue != nil)
    setenv ("GSXC_TEST_OWNER", [savedValue UTF8String], 1);
  else
    unsetenv ("GSXC_TEST_OWNER");
}

@interface FailingBuildFile : PBXBuildFile
{
@public
  BOOL raiseException;
}
@end

@implementation FailingBuildFile
- (BOOL) build
{
  if (raiseException)
    [NSException raise: NSGenericException format: @"Test compiler failure"];
  return NO;
}
@end

static void
testIncrementalSourceObjects (void)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *originalDirectory = [manager currentDirectoryPath];
  NSString *directory = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[NSProcessInfo processInfo]
                                         globallyUniqueString]];
  [manager createDirectoryAtPath: directory
      withIntermediateDirectories: YES
                       attributes: nil
                            error: NULL];
  [manager changeCurrentDirectoryPath: directory];
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  [context contextDictionaryForName: @"IncrementalObjects"];
  NSArray *names = [NSArray
      arrayWithObjects: @"Host App", @"Hosted Tests", @"Host App", nil];
  NSEnumerator *enumerator = [names objectEnumerator];
  NSString *name;
  while ((name = [enumerator nextObject]) != nil)
    {
      PBXNativeTarget *target = AUTORELEASE ([PBXNativeTarget new]);
      PBXSourcesBuildPhase *phase = AUTORELEASE ([PBXSourcesBuildPhase new]);
      FailingBuildFile *file = AUTORELEASE ([FailingBuildFile new]);
      PBXFileReference *reference = AUTORELEASE (
          [[PBXFileReference alloc] initWithPath: @"source file.m"]);
      [target setName: name];
      [target setDatabase: AUTORELEASE ([GSXCBuildDatabase new])];
      [file setFileRef: reference];
      [phase setFiles: [NSMutableArray arrayWithObject: file]];
      [phase setTarget: target];
      NSString *objectDirectory =
          [@"build" stringByAppendingPathComponent: [target name]];
      NSString *objectPath =
          [objectDirectory stringByAppendingPathComponent: @"source file.m.o"];
      [manager createDirectoryAtPath: objectDirectory
          withIntermediateDirectories: YES
                           attributes: nil
                                error: NULL];
      [@"object fixture" writeToFile: objectPath
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
      testAssert ([phase build],
                  @"unchanged sources still collect existing objects");
      NSString *expected = [NSString stringWithFormat: @"'./%@' ", objectPath];
      testAssert (
          [[context objectForKey: @"OUTPUT_FILES"] isEqual: expected],
          @"incremental linking uses all current target objects without sibling or repeated entries");
      [target setDatabase: nil];
      testAssert (![phase build],
                  @"A failed compilation cannot reuse an existing object");
      file->raiseException = YES;
      testAssert (
          ![phase build],
          @"A compiler exception fails the build even with an old object");
      [target setDatabase: AUTORELEASE ([GSXCBuildDatabase new])];
      [manager removeItemAtPath: objectPath error: NULL];
      testAssert (![phase build],
                  @"missing objects fail an unchanged-source build");
      [phase setTarget: nil];
    }
  [context popCurrentContext];
  [manager changeCurrentDirectoryPath: originalDirectory];
  [manager removeItemAtPath: directory error: NULL];
}

static void
testFrameworkFileTypes (void)
{
  NSArray *paths = [NSArray
      arrayWithObjects: @"UIKit.framework",
                       @"System/Library/Frameworks/AppKit.framework",
                       @"Frameworks With Spaces/Custom.framework", nil];
  NSEnumerator *enumerator = [paths objectEnumerator];
  NSString *path;
  while ((path = [enumerator nextObject]) != nil)
    {
      PBXFileReference *reference
          = AUTORELEASE ([[PBXFileReference alloc] initWithPath: path]);
      testAssert (
          [[reference lastKnownFileType] isEqual: @"wrapper.framework"],
          @"framework references use Xcode's linkable wrapper type, not executable type");
    }
  testAssert ([[PBXFileReference extForFileType: @"wrapper.framework"]
                  isEqual: @"framework"],
              @"framework file type maps back to its extension");
}

static void
testInterfaceFileTypes (void)
{
  NSArray *paths =
      [NSArray arrayWithObjects: @"MainMenu.xib", @"Base.lproj/MainMenu.xib",
                                @"MainMenu.nib", @"Example.app", nil];
  NSArray *types =
      [NSArray arrayWithObjects: @"file.xib", @"file.xib", @"file.nib",
                                @"wrapper.application", nil];
  NSUInteger i;
  for (i = 0; i < [paths count]; i++)
    {
      NSString *path = [paths objectAtIndex: i];
      PBXFileReference *reference
          = AUTORELEASE ([[PBXFileReference alloc] initWithPath: path]);
      NSString *fileType = [reference explicitFileType]
                               ? [reference explicitFileType]
                               : [reference lastKnownFileType];
      testAssert (
          [fileType isEqual: [types objectAtIndex: i]],
          @"XIB sources, compiled nibs, and app bundles have distinct native Xcode file types");
      testAssert (
          [[PBXFileReference extForFileType: fileType]
              isEqual: [path pathExtension]],
          @"Interface and application file types round-trip their extensions");
    }
}

static void
testGroupSourceTree (void)
{
  PBXCoder *coder = AUTORELEASE ([PBXCoder new]);
  NSMutableDictionary *fields = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: @"PBXGroup", @"isa", @"Sources/Yams",
                                   @"path", nil];
  PBXGroup *group = [coder unarchiveFromDictionary: fields];
  testAssert ([[group sourceTree] isEqual: @"<group>"],
              @"Groups without a source tree remain relative to their parent");
  [fields setObject: @"SOURCE_ROOT" forKey: @"sourceTree"];
  group = [coder unarchiveFromDictionary: fields];
  testAssert ([[group sourceTree] isEqual: @"SOURCE_ROOT"],
              @"An explicit group source tree overrides the default");
}

static void
testProjectUnarchive (void)
{
  NSString *path = @"../libs-xcode.xcodeproj/project.pbxproj";
  PBXCoder *coder
      = AUTORELEASE ([[PBXCoder alloc] initWithContentsOfFile: path]);
  PBXContainer *container = [coder unarchive];
  PBXProject *project = [container rootObject];

  testAssert (container != nil,
              @"PBXCoder should unarchive a project container");
  testAssert (project != nil,
              @"unarchived container should have a root project");
  testAssert ([[project targets] count] > 0,
              @"unarchived project should contain targets");

  NSDictionary *root = [[coder objects]
      objectForKey: [[coder dictionary] objectForKey: @"rootObject"]];
  NSDictionary *list = [[coder objects]
      objectForKey: [root objectForKey: @"buildConfigurationList"]];
  NSArray *references = [list objectForKey: @"buildConfigurations"];
  testAssert ([references count] > 0,
              @"configuration reference fixture is nonempty");
  NSUInteger i;
  for (i = 0; i < 2; i++)
    {
      NSArray *array = i == 0 ? AUTORELEASE ([references copy])
                              : AUTORELEASE ([references mutableCopy]);
      NSMutableDictionary *dictionary =
          [NSMutableDictionary dictionaryWithDictionary: list];
      [dictionary setObject: array forKey: @"buildConfigurations"];
      XCConfigurationList *decoded =
          [coder unarchiveFromDictionary: dictionary];
      NSArray *configurations = [decoded buildConfigurations];
      testAssert (
          [configurations isKindOfClass: [NSMutableArray class]],
          @"decoded reference arrays remain editable regardless of input mutability");
      testAssert ([configurations count] == [references count],
                  @"decoding retains every configuration reference");
      NSEnumerator *enumerator = [configurations objectEnumerator];
      id value;
      while ((value = [enumerator nextObject]) != nil)
        testAssert (
            [value isKindOfClass: [XCBuildConfiguration class]],
            @"mutable and immutable reference arrays both decode configuration objects");
    }
}

static void
testProjectReadingLeavesProcessAlone (void)
{
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  NSDictionary *objects = [NSDictionary dictionary];
  const char *names[] = { "PROJECT_DIR", "PROJECT_ROOT", "SRCROOT" };
  NSUInteger i;

  for (i = 0; i < 3; i++)
    {
      setenv (names[i], "unchanged", 1);
    }
  [context contextDictionaryForName: @"reading"];
  [context setObject: objects forKey: @"objects"];

  PBXCoder *coder = AUTORELEASE ([[PBXCoder alloc]
      initForReadingProjectFile: @"../libs-xcode.xcodeproj"]);
  PBXContainer *container = [coder unarchive];
  PBXProject *project = [container rootObject];

  testAssert ([[[project mainGroup] children] count] > 0,
              @"a project read only has its main group's children");
  for (i = 0; i < 3; i++)
    {
      testAssert (strcmp (getenv (names[i]), "unchanged") == 0,
                  [NSString stringWithFormat:
                      @"reading a project leaves %s as it was", names[i]]);
    }
  testAssert ([context objectForKey: @"objects"] == objects,
              @"reading a project leaves the shared build context's objects");
  [context popCurrentContext];
}

@interface PBXFileReference (CompilerTest)

- (NSString *) _compilerForFileType: (NSString *)fileType;

@end

static void
testCompilerSelection (void)
{
  PBXFileReference *reference
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"File.mm"]);
  NSDictionary *environment = [[NSProcessInfo processInfo] environment];
  NSString *cc = [environment objectForKey: @"CC"];
  NSString *cxx = [environment objectForKey: @"CXX"];

  if (cc == nil)
    {
      cc = @"`gnustep-config --variable=CC` `gnustep-config --objc-flags`";
    }
  if (cxx == nil)
    {
      cxx = @"`gnustep-config --variable=CXX` `gnustep-config --objc-flags`";
    }

  testAssert (
      [[reference _compilerForFileType: @"sourcecode.cpp.objcpp"] isEqual: cxx],
      @"Objective-C++ uses CXX to avoid C-only flags in CC");
  testAssert (
      [[reference _compilerForFileType: @"sourcecode.cpp.cpp"] isEqual: cxx],
      @"C++ uses CXX");
  testAssert (
      [[reference _compilerForFileType: @"sourcecode.c.objc"] isEqual: cc],
      @"Objective-C still uses CC");
  testAssert ([[reference _compilerForFileType: @"sourcecode.c.c"] isEqual: cc],
              @"C still uses CC");
}

@interface FlagsReference : PBXFileReference
@end
@implementation FlagsReference
- (BOOL) build
{
  return YES;
}
@end

static void
testLanguageFlags (void)
{
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  PBXFileReference *reference
      = AUTORELEASE ([[PBXFileReference alloc] initWithPath: @"File.m"]);

  [context contextDictionaryForName: @"LanguageFlags"];
  testAssert (
      [[reference languageFlagsForFileType: @"sourcecode.c.objc"] isEqual: @""],
      @"a target without ARC compiles Objective-C without -fobjc-arc");

  [context setObject: @"YES" forKey: @"CLANG_ENABLE_OBJC_ARC"];
  testAssert ([[reference languageFlagsForFileType: @"sourcecode.c.objc"]
                  isEqual: @" -fobjc-arc"],
              @"CLANG_ENABLE_OBJC_ARC compiles Objective-C with -fobjc-arc");
  testAssert ([[reference languageFlagsForFileType: @"sourcecode.cpp.objcpp"]
                  isEqual: @" -fobjc-arc"],
              @"CLANG_ENABLE_OBJC_ARC compiles Objective-C++ with -fobjc-arc");
  testAssert (
      [[reference languageFlagsForFileType: @"sourcecode.c.c"] isEqual: @""],
      @"CLANG_ENABLE_OBJC_ARC leaves C sources alone");

  [reference setCompilerFlags: @"-fno-objc-arc"];
  testAssert ([[reference languageFlagsForFileType: @"sourcecode.c.objc"]
                  isEqual: @" -fobjc-arc -fno-objc-arc"],
              @"a file's COMPILER_FLAGS come after the target's ARC flag");
  [reference setCompilerFlags: nil];

  [context setObject: @"NO" forKey: @"CLANG_ENABLE_OBJC_ARC"];
  [context setObject: @"YES" forKey: @"CLANG_ENABLE_OBJC_WEAK"];
  testAssert ([[reference languageFlagsForFileType: @"sourcecode.c.objc"]
                  isEqual: @" -fobjc-weak"],
              @"CLANG_ENABLE_OBJC_WEAK without ARC compiles with -fobjc-weak");
  [context popCurrentContext];

  PBXBuildFile *file = AUTORELEASE ([PBXBuildFile new]);
  FlagsReference *other
      = AUTORELEASE ([[FlagsReference alloc] initWithPath: @"Other.c"]);
  [file setFileRef: other];
  [file setSettings: [NSMutableDictionary
                        dictionaryWithObject: @"-DPER_FILE=1"
                                      forKey: @"COMPILER_FLAGS"]];
  [file build];
  testAssert ([[other compilerFlags] isEqual: @"-DPER_FILE=1"],
              @"a build file hands its COMPILER_FLAGS to its file reference");
}

static void
testSystemLinkLibraries (void)
{
  GSXCBuildContext *context = [GSXCBuildContext sharedBuildContext];
  PBXNativeTarget *target = AUTORELEASE ([PBXNativeTarget new]);
  PBXFrameworksBuildPhase *phase
      = AUTORELEASE ([[PBXFrameworksBuildPhase alloc] init]);
  NSString *link = nil;

  [target setName: @"SystemLibraries"];
  [phase setTarget: target];
  [context contextDictionaryForName: @"SystemLibraries"];
  link = [phase linkString];
  testAssert ([[phase systemLinkString] rangeOfString: @"-lm"].location
                  != NSNotFound,
              @"libSystem's libm is linked implicitly");
#if defined(GS_USE_LIBDISPATCH) && GS_USE_LIBDISPATCH
  testAssert ([[phase systemLinkString] rangeOfString: @"-ldispatch"].location
                  != NSNotFound,
              @"libSystem's libdispatch is linked where GNUstep Base uses it");
#endif
  testAssert ([link rangeOfString: [phase systemLinkString]].location
                  != NSNotFound,
              @"every product links libSystem's libraries");
  testAssert ([link rangeOfString: @"--variable=LDFLAGS"].location
                  != NSNotFound,
              @"every product links with GNUstep's LDFLAGS, bundles included");
  [context popCurrentContext];
}

static void
testProjectListingAndBuildSettings (void)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *originalDirectory = [manager currentDirectoryPath];
  NSString *fixture = [originalDirectory
      stringByAppendingPathComponent: @"Fixtures/Xcode/unit-tests"];
  PBXCoder *coder = AUTORELEASE ([[PBXCoder alloc]
      initWithContentsOfFile: [fixture stringByAppendingPathComponent:
                                          @"Calc.xcodeproj/project.pbxproj"]]);
  PBXContainer *container = [coder unarchive];
  PBXProject *project = [container rootObject];
  NSString *products = nil;
  NSDictionary *settings = nil;
  NSArray *tests = nil;
  id target = nil;
  NSEnumerator *en = nil;
  PBXTarget *app = nil;
  PBXTarget *appTests = nil;
  PBXTarget *tool = nil;

  [project setContainer: container];
  [manager changeCurrentDirectoryPath: fixture];
  fixture = [manager currentDirectoryPath];

  testAssert ([[project projectName] isEqual: @"Calc"],
              @"the project is named after its package");
  testAssert (
      [[project buildConfigurationNames]
          isEqual: [NSArray arrayWithObjects: @"Debug", @"Release", nil]],
      @"the project lists its configurations in order");
  testAssert (
      [[project schemeNames]
          isEqual: [NSArray arrayWithObjects: @"CalcApp", @"CalcTests", nil]],
      @"the project lists its shared schemes");

  en = [[project targets] objectEnumerator];
  while ((target = [en nextObject]) != nil)
    {
      if ([[target name] isEqual: @"CalcApp"])
        app = target;
      else if ([[target name] isEqual: @"AppTests"])
        appTests = target;
      else if ([[target name] isEqual: @"CalcTool"])
        tool = target;
    }

  products =
      [fixture stringByAppendingPathComponent: @"build/CalcApp/Products"];
  settings = [project buildSettingsForTarget: app action: @"build"];
  testAssert ([[settings objectForKey: @"ACTION"] isEqual: @"build"],
              @"build settings name their action");
  testAssert ([[settings objectForKey: @"CONFIGURATION"] isEqual: @"Debug"],
              @"build settings name the configuration chosen");
  testAssert ([[settings objectForKey: @"TARGET_BUILD_DIR"] isEqual: products],
              @"an application's TARGET_BUILD_DIR is where buildtool puts it");
  testAssert (
      [[settings objectForKey: @"FULL_PRODUCT_NAME"] isEqual: @"CalcApp.app"],
      @"an application's FULL_PRODUCT_NAME is its wrapper");
  testAssert (
      [[settings objectForKey: @"EXECUTABLE_PATH"]
          isEqual: @"CalcApp.app/CalcApp"],
      @"an application's executable is inside its wrapper, as GNUstep lays it out");
  testAssert ([[settings objectForKey: @"PRODUCT_TYPE"]
                  isEqual: @"com.apple.product-type.application"],
              @"build settings name the product type");
  testAssert ([[settings objectForKey: @"SDKROOT"] isEqual: @"macosx"],
              @"target settings include the project's");

  settings = [project buildSettingsForTarget: tool action: @"build"];
  testAssert ([[settings objectForKey: @"EXECUTABLE_PATH"] isEqual: @"CalcTool"],
              @"a tool's executable is its product");

  settings = [project buildSettingsForTarget: appTests action: @"test"];
  testAssert (
      [[settings objectForKey: @"TEST_HOST"]
          isEqual: [products
                      stringByAppendingPathComponent: @"CalcApp.app/CalcApp"]],
      @"TEST_HOST names the host application's executable as buildtool builds it");
  testAssert ([[settings objectForKey: @"BUNDLE_LOADER"]
                  isEqual: [settings objectForKey: @"TEST_HOST"]],
              @"BUNDLE_LOADER follows TEST_HOST");

  tests = [project
      testTargetsWithOptions: [NSDictionary dictionaryWithObject: @"CalcTests"
                                                         forKey: @"scheme"]];
  testAssert ([tests count] == 1 &&
                  [[[tests objectAtIndex: 0] name] isEqual: @"CalcTests"],
              @"a scheme's test targets are its testables");
  tests = [project testTargetsWithOptions: [NSDictionary dictionary]];
  testAssert ([tests count] == 2,
              @"without a target or scheme, every unit-test target is tested");
  testAssert (
      [project
          testTargetsWithOptions: [NSDictionary dictionaryWithObject: @"Missing"
                                                             forKey: @"scheme"]]
          == nil,
      @"a missing scheme selects nothing");

  [manager changeCurrentDirectoryPath: originalDirectory];
}

@interface PBXProject (DependencyTests)
- (NSArray *) arrangedTargets;
@end

static void
testDependencyOrder (void)
{
  PBXProject *project = AUTORELEASE ([PBXProject new]);
  PBXNativeTarget *app = AUTORELEASE ([PBXNativeTarget new]);
  PBXNativeTarget *framework = AUTORELEASE ([PBXNativeTarget new]);
  PBXNativeTarget *library = AUTORELEASE ([PBXNativeTarget new]);
  [app setName: @"App"];
  [framework setName: @"Framework"];
  [library setName: @"Library"];
  PBXTargetDependency *link = AUTORELEASE ([PBXTargetDependency new]);
  [link setTarget: framework];
  PBXTargetDependency *base = AUTORELEASE ([PBXTargetDependency new]);
  [base setTarget: library];
  [app setDependencies: [NSMutableArray arrayWithObjects: link, base, nil]];
  [framework setDependencies: [NSMutableArray arrayWithObject: base]];
  [project setTargets: [NSMutableArray arrayWithObject: app]];
  testAssert (
      [[project arrangedTargets]
          isEqual: [NSArray arrayWithObjects: library, framework, app, nil]]
          && [link build],
      @"A selected target builds shared transitive dependencies once, in order");
  [library setDependencies: [NSMutableArray arrayWithObject: link]];
  testAssert (![project arrangedTargets],
              @"Circular target dependencies stop planning");
  [library setDependencies: nil];
}

static XCScheme *
schemeNamed (NSArray *schemes, NSString *name)
{
  NSEnumerator *en = [schemes objectEnumerator];
  XCScheme *scheme = nil;

  while ((scheme = [en nextObject]) != nil)
    {
      if ([[scheme name] isEqualToString: name])
        {
          return scheme;
        }
    }
  return nil;
}

static void
testSchemes (void)
{
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *fixture = [[manager currentDirectoryPath]
      stringByAppendingPathComponent: @"Fixtures/Xcode/unit-tests"];
  NSString *projectPath =
      [fixture stringByAppendingPathComponent: @"Calc.xcodeproj"];
  NSArray *schemes = [XCScheme schemesInContainer: projectPath];
  XCScheme *app = schemeNamed (schemes, @"CalcApp");
  XCScheme *tests = schemeNamed (schemes, @"CalcTests");
  NSString *temporary = [NSTemporaryDirectory ()
      stringByAppendingPathComponent:
          [NSString stringWithFormat: @"xcscheme-%d",
                                      [[NSProcessInfo processInfo]
                                          processIdentifier]]];
  NSString *copied =
      [temporary stringByAppendingPathComponent: @"Calc.xcodeproj"];
  NSString *workspace =
      [temporary stringByAppendingPathComponent: @"Calc.xcworkspace"];
  NSString *contents =
      @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      @"<Workspace version = \"1.0\">\n"
      @"   <FileRef location = \"group:Calc.xcodeproj\">\n"
      @"   </FileRef>\n"
      @"</Workspace>\n";
  XCScheme *created = nil;

  testAssert ([[schemes valueForKey: @"name"]
                  isEqual: [NSArray arrayWithObjects: @"CalcApp",
                                                      @"CalcTests", nil]],
              @"a project's schemes are its shared ones, by name");
  testAssert ([app isShared] && [[app filename] hasSuffix: @"CalcApp.xcscheme"],
              @"a scheme knows its file and that it is shared");
  testAssert ([[[app buildReferences] valueForKey: @"blueprintName"]
                  isEqual: [NSArray arrayWithObject: @"CalcApp"]],
              @"the build action's entries built for running, not its "
              @"pre-actions' or the ones built only for testing");
  testAssert ([[app launchConfiguration] isEqual: @"Release"],
              @"the launch action's configuration");
  testAssert ([[[app runnable] blueprintName] isEqual: @"CalcApp"]
                  && [[[app runnable] buildableName] isEqual: @"CalcApp.app"],
              @"the launch action's runnable, not the profile action's");
  testAssert ([[[app runnable] projectPathInDirectory: [app directory]]
                  isEqual: projectPath],
              @"a reference's container is a project beside the scheme's");
  testAssert ([[app launchArguments]
                  isEqual: [NSArray arrayWithObject: @"-NSShowAll YES"]],
              @"the launch action's enabled arguments, as written");
  testAssert ([[app launchEnvironment]
                  isEqual: [NSDictionary dictionaryWithObject: @"scientific"
                                                       forKey: @"CALC_MODE"]],
              @"the launch action's enabled environment variables");
  testAssert ([[app workingDirectory] isEqual: @"/tmp"],
              @"the launch action's custom working directory");
  testAssert ([[app testConfiguration] isEqual: @"Debug"]
                  && [[app testTargetNames]
                      isEqual: [NSArray arrayWithObject: @"AppTests"]],
              @"the test action's configuration and testables");

  testAssert (tests != nil && [tests runnable] == nil
                  && [[tests buildReferences] count] == 0,
              @"a scheme with no launch action runs nothing");
  testAssert ([[tests testTargetNames]
                  isEqual: [NSArray arrayWithObject: @"CalcTests"]],
              @"a skipped testable is not tested");
  testAssert ([[tests skippedTests]
                  isEqual: [NSArray arrayWithObject:
                                        @"CalcTests/CalcTests/testAddsNegatives"]],
              @"a testable's skipped tests, without Swift's ()");

  [manager createDirectoryAtPath: copied
     withIntermediateDirectories: YES
                      attributes: nil
                           error: NULL];
  [manager createDirectoryAtPath: workspace
     withIntermediateDirectories: YES
                      attributes: nil
                           error: NULL];
  [manager copyItemAtPath: [projectPath stringByAppendingPathComponent:
                                            @"project.pbxproj"]
                   toPath: [copied stringByAppendingPathComponent:
                                       @"project.pbxproj"]
                    error: NULL];
  [contents writeToFile: [workspace stringByAppendingPathComponent:
                                        @"contents.xcworkspacedata"]
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];

  schemes = [XCScheme schemesInContainer: copied];
  testAssert ([[schemes valueForKey: @"name"]
                  isEqual: [NSArray arrayWithObjects: @"CalcApp", @"CalcTests",
                                                      @"CalcTool", nil]],
              @"a project with no schemes has one for each target that is "
              @"not a test bundle, and one for each test target no other "
              @"tests, as Xcode creates them");
  created = schemeNamed (schemes, @"CalcTests");
  testAssert ([created runnable] == nil
                  && [[created testTargetNames]
                      isEqual: [NSArray arrayWithObject: @"CalcTests"]],
              @"a test target no other tests has a scheme testing it");
  created = schemeNamed (schemes, @"CalcApp");
  testAssert ([created filename] == nil && ![created isShared],
              @"a created scheme has no file");
  testAssert ([[created launchConfiguration] isEqual: @"Debug"]
                  && [[[created runnable] blueprintName] isEqual: @"CalcApp"]
                  && [[[created buildReferences] valueForKey: @"blueprintName"]
                      isEqual: [NSArray arrayWithObject: @"CalcApp"]],
              @"a created scheme builds and runs its target in Debug");
  testAssert ([[created testTargetNames]
                  isEqual: [NSArray arrayWithObject: @"AppTests"]],
              @"a created scheme tests the test targets its target hosts");
  testAssert ([[[[created runnable] projectPathInDirectory: [created directory]]
                  stringByStandardizingPath]
                  isEqual: [copied stringByStandardizingPath]],
              @"a created scheme's references are to its project");

  schemes = [XCScheme schemesInContainer: workspace];
  testAssert ([[schemes valueForKey: @"name"]
                  isEqual: [NSArray arrayWithObjects: @"CalcApp", @"CalcTests",
                                                      @"CalcTool", nil]],
              @"a workspace has the schemes of the projects it lists");

  [manager removeItemAtPath: temporary error: NULL];
}

int
main (int argc, const char **argv, char **env)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];

#ifdef GNUSTEP
  [NSProcessInfo initializeWithArguments: (char **)argv
                                   count: argc
                             environment: env];
#endif

  testDependencyOrder ();
  testBuildtoolArgumentParsing ();
  testGroupSourceTree ();
  testProjectUnarchive ();
  testProjectReadingLeavesProcessAlone ();
  testFrameworkFileTypes ();
  testInterfaceFileTypes ();
  testBuildSettingInheritance ();
  testHeaderSearchPaths ();
  testFrameworkResourcesAndEnvironment ();
  testGeneratedBundleExecutable ();
  testApplicationAssetCatalog ();
  testIncrementalSourceObjects ();
  testBuildtoolOperationResults ();
  testCompilerSelection ();
  testLanguageFlags ();
  testSystemLinkLibraries ();
  testProjectListingAndBuildSettings ();
  testSchemes ();

  if (failures == 0)
    {
      NSLog (@"PASS: libs-xcode tests");
    }

  [pool drain];

  return failures == 0 ? 0 : 1;
}
