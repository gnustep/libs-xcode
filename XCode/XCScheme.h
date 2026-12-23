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

#ifndef __XCScheme_h_GNUSTEP_INCLUDE
#define __XCScheme_h_GNUSTEP_INCLUDE

#import <Foundation/NSObject.h>

@class NSArray;
@class NSDictionary;
@class NSMutableArray;
@class NSMutableDictionary;
@class NSString;
@class PBXProject;
@class PBXTarget;

/**
 * A scheme's reference to a target: a BuildableReference element.
 */
@interface XCBuildableReference : NSObject
{
  NSString *_blueprintIdentifier;
  NSString *_blueprintName;
  NSString *_buildableName;
  NSString *_referencedContainer;
}

/**
 * Returns a reference made from a BuildableReference element's
 * <var>attributes</var>.
 */
+ (id) referenceWithAttributes: (NSDictionary *)attributes;

/**
 * Returns a reference to <var>target</var> of the project
 * <var>projectFile</var> (its .xcodeproj's name).
 */
+ (id) referenceToTarget: (PBXTarget *)target
               inProject: (NSString *)projectFile;

/**
 * Returns the identifier of the target in its project.
 */
- (NSString *) blueprintIdentifier;

/**
 * Returns the target's name.
 */
- (NSString *) blueprintName;

/**
 * Returns the name of the target's product.
 */
- (NSString *) buildableName;

/**
 * Returns the project holding the target, as the scheme writes it
 * ("container:Name.xcodeproj").
 */
- (NSString *) referencedContainer;

/**
 * Returns the path of the project holding the target, its
 * <code>container:</code> location taken from <var>directory</var>,
 * the folder of the project or workspace the scheme belongs to.
 */
- (NSString *) projectPathInDirectory: (NSString *)directory;

@end

/**
 * An .xcscheme: what its build action builds, what its launch action
 * runs and how, and what its test action tests.
 */
@interface XCScheme : NSObject
{
  NSString *_name;
  NSString *_filename;
  NSString *_directory;
  BOOL _shared;
  NSMutableArray *_buildReferences;
  NSString *_launchConfiguration;
  XCBuildableReference *_runnable;
  NSString *_runnablePath;
  NSMutableArray *_launchArguments;
  NSMutableDictionary *_launchEnvironment;
  NSString *_workingDirectory;
  NSString *_testConfiguration;
  NSMutableArray *_testables;
  NSMutableDictionary *_skipped;
  NSMutableDictionary *_selected;
  NSString *_action;
  BOOL _inRunningEntry;
  BOOL _inRunnable;
  BOOL _inTestable;
  BOOL _inSkipped;
  BOOL _inSelected;
  NSString *_currentTestable;
}

/**
 * Returns the scheme in the .xcscheme file at <var>path</var>, or nil
 * when it cannot be read.
 */
+ (XCScheme *) schemeWithContentsOfFile: (NSString *)path;

/**
 * Returns the schemes of the project or workspace at <var>path</var>
 * (an .xcodeproj or .xcworkspace folder), sorted by name: its shared
 * schemes and every user's, a name listed once. A workspace has its own
 * and those of the projects it lists. A project with none has the ones
 * Xcode creates for it (see +schemesOfProject:).
 */
+ (NSArray *) schemesInContainer: (NSString *)path;

/**
 * Returns <var>project</var>'s schemes, as +schemesInContainer: finds
 * them, or, when its folder has none, the ones Xcode creates: one for each
 * target that is not a test bundle, which builds and runs the target in the
 * Debug configuration (else the first) and tests the test targets that
 * depend on it or that it hosts; and one for each test target no other
 * tests, which builds and tests it.
 */
+ (NSArray *) schemesOfProject: (PBXProject *)project;

/**
 * Returns the scheme's name.
 */
- (NSString *) name;

/**
 * Returns the path of its file; nil for a scheme Xcode creates.
 */
- (NSString *) filename;

/**
 * Returns the folder of the project or workspace it belongs to, from
 * which its references' containers are taken.
 */
- (NSString *) directory;

/**
 * Returns YES when the scheme is shared (in xcshareddata), not a user's.
 */
- (BOOL) isShared;

/**
 * Returns the targets the build action builds for running, as
 * XCBuildableReference objects, in order.
 */
- (NSArray *) buildReferences;

/**
 * Returns the launch action's build configuration.
 */
- (NSString *) launchConfiguration;

/**
 * Returns the target whose product the launch action runs, or nil when
 * it runs none of the project's products.
 */
- (XCBuildableReference *) runnable;

/**
 * Returns the program the launch action runs when it is no target's
 * product (a PathRunnable), or nil.
 */
- (NSString *) runnablePath;

/**
 * Returns the launch action's enabled arguments, each as written (one
 * may hold several words, split as a shell splits them).
 */
- (NSArray *) launchArguments;

/**
 * Returns the launch action's enabled environment variables.
 */
- (NSDictionary *) launchEnvironment;

/**
 * Returns the launch action's custom working directory, or nil when it
 * has none.
 */
- (NSString *) workingDirectory;

/**
 * Returns the test action's build configuration.
 */
- (NSString *) testConfiguration;

/**
 * Returns the names of the test targets the test action runs (its
 * testables not skipped), in order.
 */
- (NSArray *) testTargetNames;

/**
 * Returns the tests the test action skips, as xcodebuild identifies
 * them (TestTarget/TestClass[/testMethod]).
 */
- (NSArray *) skippedTests;

/**
 * Returns the tests the test action only runs, for the test targets that
 * list them (useTestSelectionWhitelist), identified as by -skippedTests.
 */
- (NSArray *) selectedTests;

@end

#endif
