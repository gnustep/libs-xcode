/*
   Copyright (C) 2026 Free Software Foundation, Inc.

   Written by: Artyom Shalkhakov <artyom.shalkhakov@gmail.com>
   Date: 2026

   This file is part of the GNUstep XCode Library

   This library is free software; you can redistribute it and/or
   modify it under the terms of the GNU Lesser General Public
   License as published by the Free Software Foundation; either
   version 2 of the License, or (at your option) any later version.

   This library is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   Lesser General Public License for more details.

   You should have received a copy of the GNU Lesser General Public
   License along with this library; if not, write to the Free
   Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
   Boston, MA 02110 USA.
*/

#import "XCScheme.h"
#import "PBXCoder.h"
#import "PBXContainer.h"
#import "PBXContainerItemProxy.h"
#import "PBXFileReference.h"
#import "PBXNativeTarget.h"
#import "PBXProject.h"
#import "PBXTargetDependency.h"
#import "XCBuildConfiguration.h"
#import "XCConfigurationList.h"
#import "XCFileRef.h"
#import "XCWorkspace.h"
#import "XCWorkspaceParser.h"
#import "GSXCCommon.h"

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSString.h>
#import <Foundation/NSXMLParser.h>

@interface XCScheme (Private) <NSXMLParserDelegate>
- (id) _initWithName: (NSString *)name directory: (NSString *)directory;
@end

@implementation XCBuildableReference

+ (id) referenceWithAttributes: (NSDictionary *)attributes
{
  XCBuildableReference *reference = AUTORELEASE ([[self alloc] init]);

  ASSIGN (reference->_blueprintIdentifier,
          [attributes objectForKey: @"BlueprintIdentifier"]);
  ASSIGN (reference->_blueprintName,
          [attributes objectForKey: @"BlueprintName"]);
  ASSIGN (reference->_buildableName,
          [attributes objectForKey: @"BuildableName"]);
  ASSIGN (reference->_referencedContainer,
          [attributes objectForKey: @"ReferencedContainer"]);
  return reference;
}

+ (id) referenceToTarget: (PBXTarget *)target
               inProject: (NSString *)projectFile
{
  XCBuildableReference *reference = AUTORELEASE ([[self alloc] init]);
  NSString *product = nil;

  if ([target respondsToSelector: @selector (productReference)])
    {
      product = [[[(PBXNativeTarget *)target productReference] path]
          lastPathComponent];
    }
  ASSIGN (reference->_blueprintName, [target name]);
  ASSIGN (reference->_buildableName, product);
  ASSIGN (reference->_referencedContainer,
          [@"container:" stringByAppendingString: projectFile]);
  return reference;
}

- (void) dealloc
{
  RELEASE (_blueprintIdentifier);
  RELEASE (_blueprintName);
  RELEASE (_buildableName);
  RELEASE (_referencedContainer);
  [super dealloc];
}

- (NSString *) blueprintIdentifier
{
  return _blueprintIdentifier;
}

- (NSString *) blueprintName
{
  return _blueprintName;
}

- (NSString *) buildableName
{
  return _buildableName;
}

- (NSString *) referencedContainer
{
  return _referencedContainer;
}

- (NSString *) projectPathInDirectory: (NSString *)directory
{
  NSString *location = _referencedContainer;
  NSRange colon = [location rangeOfString: @":"];

  if (colon.location != NSNotFound)
    {
      location = [location substringFromIndex: NSMaxRange (colon)];
    }
  if ([location length] == 0)
    {
      return nil;
    }
  if ([location isAbsolutePath])
    {
      return location;
    }
  return [[directory stringByAppendingPathComponent: location]
      stringByStandardizingPath];
}

- (NSString *) description
{
  return [NSString stringWithFormat: @"<%@ %@ (%@)>",
                                     NSStringFromClass ([self class]),
                                     _blueprintName, _referencedContainer];
}

@end

static NSArray *
GSXCSchemeFiles (NSString *path)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *files = [NSMutableArray array];
  NSMutableArray *dirs = [NSMutableArray
      arrayWithObject: [path stringByAppendingPathComponent:
                                @"xcshareddata/xcschemes"]];
  NSString *userDir = [path stringByAppendingPathComponent: @"xcuserdata"];
  NSEnumerator *en = nil;
  NSString *entry = nil;

  en = [[[fm contentsOfDirectoryAtPath: userDir error: NULL]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  while ((entry = [en nextObject]) != nil)
    {
      [dirs addObject: [[userDir stringByAppendingPathComponent: entry]
                          stringByAppendingPathComponent: @"xcschemes"]];
    }

  en = [dirs objectEnumerator];
  while ((entry = [en nextObject]) != nil)
    {
      NSEnumerator *names = [[[fm contentsOfDirectoryAtPath: entry error: NULL]
          sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
      NSString *name = nil;

      while ((name = [names nextObject]) != nil)
        {
          if ([[name pathExtension] isEqualToString: @"xcscheme"])
            {
              [files addObject: [entry stringByAppendingPathComponent: name]];
            }
        }
    }
  return files;
}

static void
GSXCAddSchemes (NSMutableArray *schemes, NSArray *more)
{
  NSMutableArray *names = [NSMutableArray array];
  NSEnumerator *en = [schemes objectEnumerator];
  XCScheme *scheme = nil;

  while ((scheme = [en nextObject]) != nil)
    {
      [names addObject: [scheme name]];
    }
  en = [more objectEnumerator];
  while ((scheme = [en nextObject]) != nil)
    {
      if (![names containsObject: [scheme name]])
        {
          [schemes addObject: scheme];
          [names addObject: [scheme name]];
        }
    }
}

static NSArray *
GSXCSchemesInFiles (NSArray *files)
{
  NSMutableArray *schemes = [NSMutableArray array];
  NSMutableArray *read = [NSMutableArray array];
  NSEnumerator *en = [files objectEnumerator];
  NSString *file = nil;

  while ((file = [en nextObject]) != nil)
    {
      XCScheme *scheme = [XCScheme schemeWithContentsOfFile: file];

      if (scheme != nil)
        {
          [read addObject: scheme];
        }
    }
  GSXCAddSchemes (schemes, read);
  return schemes;
}

static BOOL
GSXCIsSchemeAction (NSString *name)
{
  static NSArray *actions = nil;

  if (actions == nil)
    {
      actions = [[NSArray alloc]
          initWithObjects: @"BuildAction", @"TestAction", @"LaunchAction",
                           @"ProfileAction", @"AnalyzeAction",
                           @"ArchiveAction", nil];
    }
  return [actions containsObject: name];
}

static NSInteger
GSXCCompareSchemes (id a, id b, void *context)
{
  return [[a name] compare: [b name]];
}

static BOOL
GSXCIsTestTarget (PBXTarget *target)
{
  NSString *type = [target productType];

  return [type isEqualToString: TEST_TYPE]
         || [type isEqualToString:
                      @"com.apple.product-type.bundle.ui-testing"];
}

static BOOL
GSXCTests (PBXTarget *test, PBXTarget *target, PBXProject *project)
{
  NSEnumerator *en = [[test dependencies] objectEnumerator];
  PBXTargetDependency *dependency = nil;
  XCBuildConfiguration *config = nil;
  NSString *testHost = nil;

  while ((dependency = [en nextObject]) != nil)
    {
      if ([dependency target] == (id)target
          || [[dependency name] isEqualToString: [target name]]
          || [[[dependency targetProxy] remoteInfo]
              isEqualToString: [target name]])
        {
          return YES;
        }
    }
  config = [[test buildConfigurationList] defaultConfiguration];
  testHost = [[config buildSettings] objectForKey: @"TEST_HOST"];
  return [testHost length] > 0
         && [project applicationTargetForTestHost: testHost] == (id)target;
}

@implementation XCScheme

+ (XCScheme *) schemeWithContentsOfFile: (NSString *)path
{
  NSData *data = [NSData dataWithContentsOfFile: path];
  NSString *directory = path;
  NSXMLParser *parser = nil;
  XCScheme *scheme = nil;

  if (data == nil)
    {
      return nil;
    }
  while ([directory length] > 1
         && ![[directory pathExtension] isEqualToString: @"xcodeproj"]
         && ![[directory pathExtension] isEqualToString: @"xcworkspace"])
    {
      directory = [directory stringByDeletingLastPathComponent];
    }

  scheme = AUTORELEASE ([[self alloc]
      _initWithName: [[path lastPathComponent] stringByDeletingPathExtension]
          directory: [directory stringByDeletingLastPathComponent]]);
  ASSIGN (scheme->_filename, path);
  scheme->_shared = [path rangeOfString: @"/xcshareddata/"].location
                    != NSNotFound;
  parser = AUTORELEASE ([[NSXMLParser alloc] initWithData: data]);
  [parser setDelegate: scheme];
  if ([parser parse] == NO)
    {
      return nil;
    }
  return scheme;
}

+ (NSArray *) _schemesOfProject: (PBXProject *)project
                         atPath: (NSString *)path
{
  NSMutableArray *schemes = [NSMutableArray array];
  NSArray *configurations = [project buildConfigurationNames];
  NSString *configuration = [configurations containsObject: @"Debug"]
                                ? @"Debug"
                                : [configurations lastObject] == nil
                                    ? @"Debug"
                                    : [configurations objectAtIndex: 0];
  NSString *projectFile = [path lastPathComponent];
  NSEnumerator *en = [[project targets] objectEnumerator];
  PBXTarget *target = nil;

  while ((target = [en nextObject]) != nil)
    {
      XCScheme *scheme = nil;
      NSString *type = [target productType];
      NSEnumerator *tests = nil;
      PBXTarget *test = nil;

      if (GSXCIsTestTarget (target))
        {
          continue;
        }
      scheme = AUTORELEASE ([[self alloc]
          _initWithName: [target name]
              directory: [path stringByDeletingLastPathComponent]]);
      ASSIGN (scheme->_launchConfiguration, configuration);
      ASSIGN (scheme->_testConfiguration, configuration);
      [scheme->_buildReferences
          addObject: [XCBuildableReference referenceToTarget: target
                                                   inProject: projectFile]];
      if ([type isEqualToString: APPLICATION_TYPE]
          || [type isEqualToString: TOOL_TYPE])
        {
          ASSIGN (scheme->_runnable,
                  [scheme->_buildReferences objectAtIndex: 0]);
        }
      tests = [[project targets] objectEnumerator];
      while ((test = [tests nextObject]) != nil)
        {
          if (GSXCIsTestTarget (test) && GSXCTests (test, target, project))
            {
              [scheme->_testables addObject: [test name]];
            }
        }
      [schemes addObject: scheme];
    }

  en = [[project targets] objectEnumerator];
  while ((target = [en nextObject]) != nil)
    {
      NSEnumerator *made = [schemes objectEnumerator];
      XCScheme *other = nil;
      XCScheme *scheme = nil;
      BOOL tested = NO;

      if (!GSXCIsTestTarget (target))
        {
          continue;
        }
      while ((other = [made nextObject]) != nil && !tested)
        {
          tested = [[other testTargetNames] containsObject: [target name]];
        }
      if (tested)
        {
          continue;
        }
      scheme = AUTORELEASE ([[self alloc]
          _initWithName: [target name]
              directory: [path stringByDeletingLastPathComponent]]);
      ASSIGN (scheme->_launchConfiguration, configuration);
      ASSIGN (scheme->_testConfiguration, configuration);
      [scheme->_buildReferences
          addObject: [XCBuildableReference referenceToTarget: target
                                                   inProject: projectFile]];
      [scheme->_testables addObject: [target name]];
      [schemes addObject: scheme];
    }
  return [schemes sortedArrayUsingFunction: GSXCCompareSchemes context: NULL];
}

+ (NSArray *) schemesOfProject: (PBXProject *)project
{
  NSString *path =
      [[[project container] filename] stringByDeletingLastPathComponent];
  NSArray *files = GSXCSchemeFiles (path);

  if ([files count] > 0)
    {
      return [GSXCSchemesInFiles (files)
          sortedArrayUsingFunction: GSXCCompareSchemes
                           context: NULL];
    }
  return [self _schemesOfProject: project atPath: path];
}

+ (NSArray *) schemesInContainer: (NSString *)path
{
  NSMutableArray *schemes = [NSMutableArray array];
  NSArray *files = GSXCSchemeFiles (path);

  [schemes addObjectsFromArray: GSXCSchemesInFiles (files)];
  if ([[path pathExtension] isEqualToString: @"xcworkspace"])
    {
      XCWorkspace *workspace =
          [[XCWorkspaceParser parseWorkspaceDirectory: path] workspace];
      NSString *directory = [path stringByDeletingLastPathComponent];
      NSEnumerator *en = [[workspace fileRefs] objectEnumerator];
      XCFileRef *ref = nil;

      while ((ref = [en nextObject]) != nil)
        {
          XCBuildableReference *location = [XCBuildableReference
              referenceWithAttributes:
                  [NSDictionary dictionaryWithObject: [ref location]
                                              forKey: @"ReferencedContainer"]];
          NSString *project = [location projectPathInDirectory: directory];

          if ([[project pathExtension] isEqualToString: @"xcodeproj"])
            {
              GSXCAddSchemes (schemes, [self schemesInContainer: project]);
            }
        }
    }
  else if ([files count] == 0)
    {
      PBXCoder *coder = [[PBXCoder alloc] initForReadingProjectFile: path];
      PBXContainer *container = [coder unarchive];
      PBXProject *project = [container rootObject];

      if (project != nil)
        {
          [schemes addObjectsFromArray: [self _schemesOfProject: project
                                                         atPath: path]];
        }
      RELEASE (coder);
    }
  return [schemes sortedArrayUsingFunction: GSXCCompareSchemes context: NULL];
}

- (id) _initWithName: (NSString *)name directory: (NSString *)directory
{
  if ((self = [super init]) != nil)
    {
      ASSIGN (_name, name);
      ASSIGN (_directory, directory);
      _buildReferences = [[NSMutableArray alloc] init];
      _launchArguments = [[NSMutableArray alloc] init];
      _launchEnvironment = [[NSMutableDictionary alloc] init];
      _testables = [[NSMutableArray alloc] init];
      _skipped = [[NSMutableDictionary alloc] init];
      _selected = [[NSMutableDictionary alloc] init];
    }
  return self;
}

- (void) dealloc
{
  RELEASE (_name);
  RELEASE (_filename);
  RELEASE (_directory);
  RELEASE (_buildReferences);
  RELEASE (_launchConfiguration);
  RELEASE (_runnable);
  RELEASE (_runnablePath);
  RELEASE (_launchArguments);
  RELEASE (_launchEnvironment);
  RELEASE (_workingDirectory);
  RELEASE (_testConfiguration);
  RELEASE (_testables);
  RELEASE (_skipped);
  RELEASE (_selected);
  RELEASE (_action);
  RELEASE (_currentTestable);
  [super dealloc];
}

- (NSString *) name
{
  return _name;
}

- (NSString *) filename
{
  return _filename;
}

- (NSString *) directory
{
  return _directory;
}

- (BOOL) isShared
{
  return _shared;
}

- (NSArray *) buildReferences
{
  return _buildReferences;
}

- (NSString *) launchConfiguration
{
  return _launchConfiguration;
}

- (XCBuildableReference *) runnable
{
  return _runnable;
}

- (NSString *) runnablePath
{
  return _runnablePath;
}

- (NSArray *) launchArguments
{
  return _launchArguments;
}

- (NSDictionary *) launchEnvironment
{
  return _launchEnvironment;
}

- (NSString *) workingDirectory
{
  return _workingDirectory;
}

- (NSString *) testConfiguration
{
  return _testConfiguration;
}

- (NSArray *) testTargetNames
{
  return _testables;
}

- (NSArray *) _identifiersIn: (NSDictionary *)tests
{
  NSMutableArray *identifiers = [NSMutableArray array];
  NSEnumerator *en = [_testables objectEnumerator];
  NSString *target = nil;

  while ((target = [en nextObject]) != nil)
    {
      NSEnumerator *ten = [[tests objectForKey: target] objectEnumerator];
      NSString *test = nil;

      while ((test = [ten nextObject]) != nil)
        {
          [identifiers
              addObject: [NSString stringWithFormat: @"%@/%@", target, test]];
        }
    }
  return identifiers;
}

- (NSArray *) skippedTests
{
  return [self _identifiersIn: _skipped];
}

- (NSArray *) selectedTests
{
  return [self _identifiersIn: _selected];
}

- (NSString *) description
{
  return [NSString stringWithFormat: @"<%@ %@>",
                                     NSStringFromClass ([self class]), _name];
}

/** Parser delegate **/

- (void) parser: (NSXMLParser *)parser
    didStartElement: (NSString *)elementName
       namespaceURI: (NSString *)namespaceURI
      qualifiedName: (NSString *)qName
         attributes: (NSDictionary *)attributes
{
  BOOL launching = [_action isEqualToString: @"LaunchAction"];

  if (GSXCIsSchemeAction (elementName))
    {
      ASSIGN (_action, elementName);
      if ([elementName isEqualToString: @"LaunchAction"])
        {
          ASSIGN (_launchConfiguration,
                  [attributes objectForKey: @"buildConfiguration"]);
          if ([[attributes objectForKey: @"useCustomWorkingDirectory"]
                  isEqualToString: @"YES"])
            {
              ASSIGN (_workingDirectory,
                      [attributes objectForKey: @"customWorkingDirectory"]);
            }
        }
      else if ([elementName isEqualToString: @"TestAction"])
        {
          ASSIGN (_testConfiguration,
                  [attributes objectForKey: @"buildConfiguration"]);
        }
    }
  else if ([elementName isEqualToString: @"BuildActionEntry"])
    {
      _inRunningEntry = ![[attributes objectForKey: @"buildForRunning"]
          isEqualToString: @"NO"];
    }
  else if ([elementName isEqualToString: @"BuildableReference"])
    {
      XCBuildableReference *reference =
          [XCBuildableReference referenceWithAttributes: attributes];

      if ([_action isEqualToString: @"BuildAction"] && _inRunningEntry)
        {
          [_buildReferences addObject: reference];
        }
      else if (launching && _inRunnable)
        {
          ASSIGN (_runnable, reference);
        }
      else if (_inTestable)
        {
          ASSIGN (_currentTestable, [reference blueprintName]);
          if (_currentTestable != nil)
            {
              [_testables addObject: _currentTestable];
              [_skipped setObject: [NSMutableArray array]
                           forKey: _currentTestable];
              if (_inSelected)
                {
                  [_selected setObject: [NSMutableArray array]
                                forKey: _currentTestable];
                }
            }
        }
    }
  else if (launching
           && [elementName isEqualToString: @"BuildableProductRunnable"])
    {
      _inRunnable = YES;
    }
  else if (launching && [elementName isEqualToString: @"PathRunnable"])
    {
      ASSIGN (_runnablePath, [attributes objectForKey: @"FilePath"]);
    }
  else if (launching
           && [elementName isEqualToString: @"CommandLineArgument"])
    {
      NSString *argument = [attributes objectForKey: @"argument"];

      if (argument != nil && ![[attributes objectForKey: @"isEnabled"]
                                 isEqualToString: @"NO"])
        {
          [_launchArguments addObject: argument];
        }
    }
  else if (launching
           && [elementName isEqualToString: @"EnvironmentVariable"])
    {
      NSString *key = [attributes objectForKey: @"key"];
      NSString *value = [attributes objectForKey: @"value"];

      if (key != nil && ![[attributes objectForKey: @"isEnabled"]
                            isEqualToString: @"NO"])
        {
          [_launchEnvironment setObject: value != nil ? value : @""
                                 forKey: key];
        }
    }
  else if ([_action isEqualToString: @"TestAction"]
           && [elementName isEqualToString: @"TestableReference"])
    {
      _inTestable = ![[attributes objectForKey: @"skipped"]
          isEqualToString: @"YES"];
      _inSelected = [[attributes objectForKey: @"useTestSelectionWhitelist"]
          isEqualToString: @"YES"];
      DESTROY (_currentTestable);
    }
  else if (_inTestable && [elementName isEqualToString: @"SkippedTests"])
    {
      _inSkipped = YES;
    }
  else if (_inTestable && [elementName isEqualToString: @"Test"]
           && _currentTestable != nil)
    {
      NSString *identifier = [attributes objectForKey: @"Identifier"];

      // Swift identifiers end in "()"; xctest names methods without it.
      if ([identifier hasSuffix: @"()"])
        {
          identifier = [identifier substringToIndex: [identifier length] - 2];
        }
      if (identifier != nil && _inSkipped)
        {
          [[_skipped objectForKey: _currentTestable] addObject: identifier];
        }
      else if (identifier != nil && _inSelected)
        {
          [[_selected objectForKey: _currentTestable] addObject: identifier];
        }
    }
}

- (void) parser: (NSXMLParser *)parser
    didEndElement: (NSString *)elementName
     namespaceURI: (NSString *)namespaceURI
    qualifiedName: (NSString *)qName
{
  if (GSXCIsSchemeAction (elementName))
    {
      DESTROY (_action);
    }
  else if ([elementName isEqualToString: @"BuildActionEntry"])
    {
      _inRunningEntry = NO;
    }
  else if ([elementName isEqualToString: @"BuildableProductRunnable"])
    {
      _inRunnable = NO;
    }
  else if ([elementName isEqualToString: @"TestableReference"])
    {
      _inTestable = NO;
      _inSelected = NO;
      DESTROY (_currentTestable);
    }
  else if ([elementName isEqualToString: @"SkippedTests"])
    {
      _inSkipped = NO;
    }
}

@end
