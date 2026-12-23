/*
   Copyright (C) 2026 Free Software Foundation, Inc.

   Written by: Daniel Boyd <danieljboyd@icloud.com>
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

#import "PBXCommon.h"
#import "PBXProject+Testing.h"
#import "PBXContainer.h"
#import "PBXFileReference.h"
#import "PBXNativeTarget.h"
#import "GSXCCommon.h"
#import "XCBuildConfiguration.h"
#import "XCConfigurationList.h"
#import "XCScheme.h"

#include <stdio.h>
#include <unistd.h>

// The xctest program: $XCTEST, else the first in PATH, else GNUstep's.
static NSString *
GSXCTestProgram (void)
{
  NSDictionary *env = [[NSProcessInfo processInfo] environment];
  NSString *program = [env objectForKey: @"XCTEST"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *en = nil;
  NSString *dir = nil;

  if ([program length] > 0)
    {
      return program;
    }

  en = [[[env objectForKey: @"PATH"] componentsSeparatedByString: @":"]
      objectEnumerator];
  while ((dir = [en nextObject]) != nil)
    {
      NSString *candidate = [dir stringByAppendingPathComponent: @"xctest"];

      if ([fm isExecutableFileAtPath: candidate])
        {
          return candidate;
        }
    }

  en = [[NSArray arrayWithObjects: @"/usr/GNUstep/Local/Tools/xctest",
                                  @"/usr/GNUstep/System/Tools/xctest", nil]
      objectEnumerator];
  while ((program = [en nextObject]) != nil)
    {
      if ([fm isExecutableFileAtPath: program])
        {
          return program;
        }
    }
  return nil;
}

// xctest's usage text. tools-xctest has gained options over time, so the
// test action passes only the ones the program lists.
static NSString *
GSXCTestUsage (NSString *xctest)
{
  NSTask *task = AUTORELEASE ([[NSTask alloc] init]);
  NSPipe *pipe = [NSPipe pipe];
  NSData *data = nil;

  [task setLaunchPath: xctest];
  [task setArguments: [NSArray arrayWithObject: @"--help"]];
  [task setStandardOutput: pipe];
  [task setStandardError: pipe];
  NS_DURING
  {
    [task launch];
    data = [[pipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
  }
  NS_HANDLER
  {
    data = nil;
  }
  NS_ENDHANDLER
  if (data == nil)
    {
      return @"";
    }
  return AUTORELEASE ([[NSString alloc] initWithData: data
                                            encoding: NSUTF8StringEncoding]);
}

// xctest's -XCTest selection (Class or Class.method, comma-separated) for
// the identifiers (TestTarget/Class[/method]) of one target, or nil when
// one of them names the whole target.
static NSString *
GSXCSelectionForTarget (NSArray *identifiers, NSString *target)
{
  NSMutableArray *names = [NSMutableArray array];
  NSEnumerator *en = [identifiers objectEnumerator];
  NSString *identifier = nil;

  while ((identifier = [en nextObject]) != nil)
    {
      NSArray *components = [identifier componentsSeparatedByString: @"/"];

      if (![[components objectAtIndex: 0] isEqualToString: target])
        {
          continue;
        }
      if ([components count] == 1)
        {
          return nil;
        }
      if ([components count] == 2)
        {
          [names addObject: [components objectAtIndex: 1]];
        }
      else
        {
          [names addObject: [NSString
                               stringWithFormat: @"%@.%@",
                                                [components objectAtIndex: 1],
                                                [components objectAtIndex: 2]]];
        }
    }
  return [names componentsJoinedByString: @","];
}

// Where buildtool puts a target's product.
static NSString *
GSXCProductPath (PBXNativeTarget *target)
{
  return [[[@"./build" stringByAppendingPathComponent: [target name]]
      stringByAppendingPathComponent: @"Products"]
      stringByAppendingPathComponent: [[target productReference] path]];
}

// xcodebuild identifiers (TestTarget/...) for one target, renamed for its
// bundle (xctest names the target after the bundle).
static NSArray *
GSXCIdentifiersForTarget (NSArray *identifiers, NSString *target,
                          NSString *bundleName)
{
  NSMutableArray *result = [NSMutableArray array];
  NSEnumerator *en = [identifiers objectEnumerator];
  NSString *identifier = nil;

  while ((identifier = [en nextObject]) != nil)
    {
      NSMutableArray *components = [NSMutableArray
          arrayWithArray: [identifier componentsSeparatedByString: @"/"]];

      if ([components count] > 0 &&
          [[components objectAtIndex: 0] isEqualToString: target])
        {
          [components replaceObjectAtIndex: 0 withObject: bundleName];
          [result addObject: [components componentsJoinedByString: @"/"]];
        }
    }
  return result;
}

@implementation PBXProject (Testing)

- (XCScheme *) _schemeNamed: (NSString *)name
{
  NSEnumerator *en = [[XCScheme schemesOfProject: self] objectEnumerator];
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

- (PBXNativeTarget *) _targetNamed: (NSString *)name
{
  NSEnumerator *en = [[self targets] objectEnumerator];
  id target = nil;

  while ((target = [en nextObject]) != nil)
    {
      if ([[target name] isEqualToString: name])
        {
          return target;
        }
    }
  return nil;
}

// The application a test target's TEST_HOST names, as built here; nil if
// it has none (or it isn't an application in this project).
- (NSString *) _hostForTestTarget: (PBXNativeTarget *)target
{
  XCBuildConfiguration *config =
      [[target buildConfigurationList] defaultConfiguration];
  NSString *testHost = [[config buildSettings] objectForKey: @"TEST_HOST"];
  PBXNativeTarget *host = nil;

  if ([testHost length] == 0)
    {
      return nil;
    }

  host = [self applicationTargetForTestHost: testHost];
  if (host != nil)
    {
      return GSXCProductPath (host);
    }

  xcprintf (
      "\t** TEST_HOST %s isn't an application built by this project; running without a host\n",
      [testHost cString]);
  return nil;
}

- (NSArray *) schemeNames
{
  return [[XCScheme schemesOfProject: self] valueForKey: @"name"];
}

- (NSArray *) _testTargetsWithOptions: (NSDictionary *)options
                              scheme: (XCScheme **)schemeTests
{
  NSString *targetName = [options objectForKey: @"target"];
  NSString *schemeName = [options objectForKey: @"scheme"];
  NSMutableArray *testTargets = [NSMutableArray array];
  NSEnumerator *en = nil;
  id target = nil;

  if (targetName != nil)
    {
      target = [self _targetNamed: targetName];
      if (target == nil || ![[target productType] isEqualToString: TEST_TYPE])
        {
          xcprintf ("*** %s is not a unit-test target in this project\n",
                    [targetName cString]);
          return nil;
        }
      [testTargets addObject: target];
    }
  else if (schemeName != nil)
    {
      XCScheme *scheme = [self _schemeNamed: schemeName];
      NSString *name = nil;

      if (scheme == nil)
        {
          xcprintf ("*** Could not read scheme %s\n", [schemeName cString]);
          return nil;
        }
      en = [[scheme testTargetNames] objectEnumerator];
      while ((name = [en nextObject]) != nil)
        {
          target = [self _targetNamed: name];
          if (target != nil &&
              [[target productType] isEqualToString: TEST_TYPE])
            {
              [testTargets addObject: target];
            }
        }
      if (schemeTests != NULL)
        {
          *schemeTests = scheme;
        }
    }
  else
    {
      en = [[self targets] objectEnumerator];
      while ((target = [en nextObject]) != nil)
        {
          if ([target isKindOfClass: [PBXNativeTarget class]] &&
              [[target productType] isEqualToString: TEST_TYPE])
            {
              [testTargets addObject: target];
            }
        }
    }

  return testTargets;
}

- (NSArray *) testTargetsWithOptions: (NSDictionary *)options
{
  return [self _testTargetsWithOptions: options scheme: NULL];
}

- (BOOL) testWithOptions: (NSDictionary *)options
{
  XCScheme *scheme = nil;
  NSArray *selected = nil;
  NSMutableArray *only =
      [NSMutableArray arrayWithArray: [options objectForKey: @"only"]];
  NSMutableArray *skip =
      [NSMutableArray arrayWithArray: [options objectForKey: @"skip"]];
  NSMutableArray *testTargets = [NSMutableArray array];
  NSString *xctest = GSXCTestProgram ();
  NSArray *extraFlags = nil;
  NSString *usage = nil;
  BOOL canSkip = NO;
  BOOL canHost = NO;
  NSString *flags =
      [[[NSProcessInfo processInfo] environment] objectForKey: @"XCTEST_FLAGS"];
  NSEnumerator *en = nil;
  id target = nil;
  BOOL passed = YES;
  NSUInteger ran = 0;

  // Which test targets.
  selected = [self _testTargetsWithOptions: options scheme: &scheme];
  if (selected == nil)
    {
      return NO;
    }
  [testTargets addObjectsFromArray: selected];
  if (scheme != nil)
    {
      [skip addObjectsFromArray: [scheme skippedTests]];
      [only addObjectsFromArray: [scheme selectedTests]];
    }

  if ([testTargets count] == 0)
    {
      xcputs ("*** No unit-test targets to run");
      return NO;
    }
  if (xctest == nil)
    {
      xcputs (
          "*** Could not find xctest (install tools-xctest, or set XCTEST)");
      return NO;
    }

  usage = GSXCTestUsage (xctest);
  canSkip = [usage rangeOfString: @"-skip-testing"].location != NSNotFound;
  canHost = [usage rangeOfString: @"-host"].location != NSNotFound;

  // As xcodebuild test does, build first.
  if ([self build] == NO)
    {
      return NO;
    }

  extraFlags = [flags length] > 0
                   ? [[flags componentsSeparatedByCharactersInSet:
                                 [NSCharacterSet whitespaceCharacterSet]]
                         filteredArrayUsingPredicate:
                             [NSPredicate predicateWithFormat: @"length > 0"]]
                   : [NSArray array];

  en = [testTargets objectEnumerator];
  while ((target = [en nextObject]) != nil)
    {
      NSString *bundle = GSXCProductPath (target);
      NSString *bundleName =
          [[bundle lastPathComponent] stringByDeletingPathExtension];
      NSArray *targetOnly
          = GSXCIdentifiersForTarget (only, [target name], bundleName);
      NSArray *targetSkip
          = GSXCIdentifiersForTarget (skip, [target name], bundleName);
      NSString *host = [self _hostForTestTarget: target];
      NSMutableArray *arguments = [NSMutableArray arrayWithObject: bundle];
      NSEnumerator *ien = nil;
      NSString *identifier = nil;
      NSTask *task = nil;

      // Selecting tests elsewhere leaves this target out, as in xcodebuild.
      if ([only count] > 0 && [targetOnly count] == 0)
        {
          continue;
        }

      if ([targetOnly count] > 0)
        {
          NSString *selection = GSXCSelectionForTarget (only, [target name]);

          if (selection != nil)
            {
              [arguments addObject: @"-XCTest"];
              [arguments addObject: selection];
            }
        }
      if ([targetSkip count] > 0)
        {
          if (canSkip == NO)
            {
              xcprintf (
                  "*** %s: skipping tests needs an xctest with -skip-testing, which %s lacks\n",
                  [[target name] cString], [xctest cString]);
              passed = NO;
              ran++;
              continue;
            }
          ien = [targetSkip objectEnumerator];
          while ((identifier = [ien nextObject]) != nil)
            {
              [arguments addObject: [@"-skip-testing:"
                                       stringByAppendingString: identifier]];
            }
        }
      if (host != nil)
        {
          if (canHost == NO)
            {
              xcprintf (
                  "*** %s runs inside %s (TEST_HOST), which needs an xctest with -host, which %s lacks\n",
                  [[target name] cString], [host cString], [xctest cString]);
              passed = NO;
              ran++;
              continue;
            }
          [arguments addObject: @"-host"];
          [arguments addObject: host];
        }
      [arguments addObjectsFromArray: extraFlags];

      xcprintf ("=== Testing Target %s%s%s%s with %s\n", BOLD, GREEN,
                [[target name] cString], RESET, [xctest cString]);
      fflush (stdout);

      task = AUTORELEASE ([[NSTask alloc] init]);
      [task setLaunchPath: xctest];
      [task setArguments: arguments];
      [task launch];
      [task waitUntilExit];
      ran++;

      if ([task terminationStatus] != 0)
        {
          passed = NO;
          xcprintf ("=== Tests %sFAILED%s for %s\n", RED, RESET,
                    [[target name] cString]);
        }
      else
        {
          xcprintf ("=== Tests %spassed%s for %s\n", GREEN, RESET,
                    [[target name] cString]);
        }
    }

  if (ran == 0)
    {
      xcputs ("*** No test target matched the selected tests");
      return NO;
    }
  return passed;
}

@end
