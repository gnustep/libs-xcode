buildtool
--
The purpose of this tool is to duplicate the functionality of xcodebuild.
The associated library for this tool is libs-xcode.   This library provides
the means of parsing and "executing" the build.

This tool is a simple front-end to the XCode library.  It provides
the user with a simple interface with which to build xcode projects.

How to use it:
----
1) Go into an Xcode project directory.
2) type "buildtool"
   * by default, buildtool executes its 'build' sub-command
   that builds the Xcode project using the build phases and
   settings defined there
3) buildtool will create a build directory with the following structure:
   * ```build/$(TARGET_NAME)/Products/$(PRODUCT_NAME).app```

The tool will copy all the resources into the directory for the application.
The above is simply an example, you can build any kind of target based on the
frameworks we have.

Other sub-commands for buildtool include:
* generate - the purpose of generate is to translate the Xcode
  project file into a GNUmakefile
* clean - this cleans the build directory
* install - this installs the built targets
* link - this links the built targets
* save - this saves the parsed project into a new project directory

buildtool accepts these xcodebuild-style options in addition to the
sub-commands above:

* ```-project <path>``` - build an ```.xcodeproj```.
* ```-workspace <path>``` - build an ```.xcworkspace```.
* ```-target <name>``` - build only the named target.
* ```-scheme <name>``` - accepted as a target-name alias when no -target is supplied.
* ```-configuration <name>``` - use the named build configuration.
* ```-alltargets``` - build all targets, even when a target or scheme is supplied.
* ```-list``` - print the project's targets, build configurations and schemes instead of building; with ```-json```, as ```xcodebuild -list -json``` prints them.
* ```-showBuildSettings``` - print each target's build settings instead of building, as ```xcodebuild -showBuildSettings``` does, with the locations buildtool builds at. With ```test```, the targets are the test action's.
* ```-sdk <sdk>```, ```-arch <arch>```, ```-destination <destination>```,
* ```-derivedDataPath <path>```, ```-archivePath <path>```, ```-jobs <count>```,
* ```-parallelizeTargets```, ```-quiet```, and ```-verbose``` are accepted for command-line compatibility.

```-list``` and ```-showBuildSettings``` read a project, not a workspace.
Schemes are the project's scheme files, shared and per user.

Objective-C and Objective-C++ sources are compiled with ```-fobjc-arc```
when the target's ```CLANG_ENABLE_OBJC_ARC``` is ```YES```
(```-fobjc-weak``` when only ```CLANG_ENABLE_OBJC_WEAK``` is), followed by
each file's ```COMPILER_FLAGS```. Every product links ```libm```, and
```libdispatch``` where GNUstep Base uses it, as macOS products get both
from libSystem.

Buildtool exits with status 0 on success and nonzero on a failed operation,
invalid project path, or exception. An explicit project path never falls back
to another project in the current directory.

Examples:

```
buildtool -project MyApp.xcodeproj
buildtool -workspace MyWorkspace.xcworkspace
buildtool -project MyApp.xcodeproj -target MyApp -configuration Debug
buildtool -project MyApp.xcodeproj clean
buildtool -project MyApp.xcodeproj generate make
buildtool -project MyApp.xcodeproj -list -json
buildtool -project MyApp.xcodeproj -configuration Debug -showBuildSettings
buildtool -project MyApp.xcodeproj -scheme MyApp -showBuildSettings test
```

XCode
----
This library is what makes the above command work.  I separated it out into
a lib so that it could easily be leveraged by applications that might want
to use it to build targets and also to get information about xcode projects.

Please enjoy using and testing these as I have enjoyed creating them.
Please do not hesistate to report bugs in their respective repos.
