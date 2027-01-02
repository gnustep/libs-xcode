# Ycode

Ycode is licensed under the GNU General Public License, version 3 or (at
your option) any later version. See [COPYING](COPYING) for the full license.
Third-party components retain their accompanying copyright and license notices.

Ycode is a GNUstep IDE for editing, building, running, testing, and debugging
projects. It uses libs-xcode to read Xcode projects, edits ProjectCenter
projects in place, and works directly with Makefile folders. Interface
files open in their associated application, such as Gorm.

Choose **Info > Help** on GNUstep or **Help > Ycode Help** on macOS for the
bundled offline user guide. Help opens in a resizable, read-only window and is
available even with no project open. The guide covers everyday editing, builds,
Makefile settings, debugging, shortcuts, and troubleshooting.

This guide covers [installation](#build-and-installation),
[projects and navigation](#projects-and-navigation), [editing](#editing-and-search),
[tests](#running-tests), [terminal](#terminal), [debugging](#debugging),
[Makefile settings](#makefile-folders), and [architectures](#architecture-selection).
See the [repository README](../../README.md#12-ycode) for a screenshot and overview.

## Documentation

The [documentation directory](Documentation/README.md) contains the developer
overview and the GNUstep autogsdoc build for Ycode, its bundles, and its project
templates. Generate the API references from the repository root with:

```sh
make -C Applications/ycode/Documentation
```

Open `Applications/ycode/Documentation/Ycode/Ycode.html` for the overview and
API indexes. This is a separate documentation build; it does not compile or
install the application. The documentation directory also links to the user
guide, offline help, and first-application walkthrough.

## Build and installation

Build the local libs-xcode framework and Ycode from the repository root:

```sh
make -C XCode
make -C Applications/ycode
```

On macOS with full Xcode selected, build against Apple's Foundation and AppKit
without installing GNUstep:

```sh
sh Tests/run-macos.sh
```

This builds the library, tools, and `build/macos/Debug/Ycode.app`, and runs the
library regression tests. Set `CONFIGURATION=Release` for a Release build.
After building the framework, rebuild only the app with:

```sh
xcodebuild -project Applications/ycode/Ycode.xcodeproj -target Ycode \
  -configuration Debug SYMROOT="$PWD/build/macos" CODE_SIGNING_ALLOWED=NO build
```

The app embeds XCode.framework and its editor/debugger bundles and can be moved
out of the build directory. Native model previews report that GNUstep archive
decoders are unavailable; waveform decoding requires the optional GNUstep
libsndfile integration. GNUstep builds continue to use the makefiles below.

The repository's top-level build and install include Ycode. You can also install it
separately, choosing the domain containing the application you launch. For an
existing System-domain installation, run this from the repository root after
building:

```sh
sudo make -C Applications/ycode install GNUSTEP_INSTALLATION_DOMAIN=SYSTEM \
  GNUSTEP_MAKEFILES="$(gnustep-config --variable=GNUSTEP_MAKEFILES)"
```

The makefiles path is expanded before `sudo`, so installation also works when
root's PATH does not include `gnustep-config`. If using `su` instead, source
the installed GNUstep environment in the root shell first (for example,
`. /usr/GNUstep/System/Library/Makefiles/GNUstep.sh`), then run
`make -C Applications/ycode install GNUSTEP_INSTALLATION_DOMAIN=SYSTEM` from
the repository root. The default installation domain is Local; installing
there does not replace an existing System copy. Quit and reopen Ycode after
installation to load the updated executable.

## Projects and navigation

Use **File > New Project...** to choose a location, enter a project name, select
the project type, and choose Xcode, ProjectCenter, or GNUmakefile format in one panel. The
name field starts with `MyProject`; Create makes a new folder with that name in
the chosen location and generates the project inside it. There is no separate
name dialog.
Templates include Application, Tool, Bundle, Framework, Dynamic Library, and
Static Library. Aggregate and Resource Set automatically select ProjectCenter
format. For Application projects, **App framework** selects **AppKit**
(the default), **UIKit**, **GSWeb**, or **GSWeb (WebObjects compatibility)**. GNUstep discovers UIKit framework bundles or flat
header/library installations using its library locations and `gnustep-config`.
Both headers and a linkable library are required.

On native macOS, UIKit requires the iOS Simulator SDK in the active Xcode
installation (`xcode-select`, or `DEVELOPER_DIR`) and the **Xcode** project format.
The UIKit choice is disabled when those prerequisites are unavailable. UIKit
Xcode projects use SDK-relative framework references and default to iOS Simulator,
with iPhone/iPad support and an iOS 14 deployment target. The same project can
be built by GNUstep's `buildtool`, which resolves UIKit by library name rather
than using Apple's SDK path. ProjectCenter and GNUmakefile UIKit projects remain
GNUstep builds.

The UIKit starter creates `main.m`, an application delegate, and a programmatic
`UIWindow`, with a bundle identifier and launch metadata. Apple device builds
require choosing the device SDK and configuring signing in Xcode. Use Xcode
for simulator/device Run and Debug; Ycode's launcher is for desktop applications.

GSWeb applications use **GNUmakefile** format, which is selected automatically
when **App framework > GSWeb** is chosen. Install GNUstep Base, GNUstep make with
`gswapp.make`, and the GSWeb development framework from **libs-gsweb** before
building. This template uses GSWeb's native API and component naming, with
`Application`, `Session`, `DirectAction`, and `Main` classes and a `Main.gswc`
page containing HTML and dynamic bindings. It does not generate an Xcode or
ProjectCenter project.

Choose **Run** to build and start the server and open its URL in a browser. The
starter listens on `127.0.0.1:9001`; its generated Info.plist contains the server
defaults. Stop the server before starting another on the same port, or change
`GSWPort` and clean/rebuild. The generated `.ycode.plist` points to the `.gswa`
bundle, so Run and Debug can locate its executable without installation or
machine-specific paths. Edit `Main.m` and `Main.gswc` to develop the page.

**GSWeb (WebObjects compatibility)** provides a separate starter using GSWeb's
WebObjects-compatible API, not Apple's WebObjects runtime. It uses `WO*`
classes, `WOApplicationMain()`, and `Main.wo` components with `.wod` bindings and
`.woo` metadata. Install libs-gsweb's **WebObjects** and **WOExtensions**
compatibility frameworks and `Auxiliary/gsweb_wo.make`. This choice also selects
GNUmakefile format. Its server defaults use `WOHost` and `WOPort` rather than
`GSWHost` and `GSWPort`. GNUstep make still produces a `.gswa` bundle; open the
URL printed by the running server. Both templates support Build, Run, and Debug.

When running a GSWeb application, Ycode opens the reported server URL once the
server announces it is running. Preferences > Run > Use OS default browser for
GSWeb is enabled by default (xdg-open on Unix). Turn it off to prefer a registered
GNUstep browser, with the OS default browser as fallback.
This also applies to the WebObjects compatibility template and custom ports.

AppKit applications start with `main.m`, `AppController.h/.m`, and a
`MainMenu.xib` containing a window and About/Quit menu. The controller is wired
as the application delegate and opens the window on launch. Source files,
resources, framework linkage, and Info.plist settings are included in the
project; ProjectCenter projects also include a GNUmakefile. GNUmakefile projects
contain the starter files and a GNUmakefile directly in the folder, without a
`.xcodeproj` or `.pcproj` package, and open as directory projects. Existing nonempty
project folders are never overwritten.

Use **File > Open Project...** to select an `.xcodeproj` package. Ycode loads
its `project.pbxproj` through libs-xcode and displays its groups, files, and
targets in the project navigator. Missing or invalid project contents produce
an error instead of opening an empty project.

Opening a file associated with Ycode from GWorkspace opens its project and then
selects that file in the editor. Ycode first checks open projects and directory
windows, choosing the most specific containing directory and bringing that window
forward. Matching uses absolute paths with directory boundaries and resolved
symlinks, so files with the same name in different directories remain separate.
Files outside all open projects open a separate project window; the active
project never receives unrelated files. Ycode searches the containing directory
and its parents for the nearest `.xcodeproj`, `.pcproj`, or Makefile folder. At the same
level, Xcode projects take precedence over ProjectCenter projects, then Makefile
folders; multiple projects of the same type are ordered by name. If none is
found, the file's containing directory opens as a directory project, even without
a Makefile. Repeated opens of the same project reuse its window. A plain folder
can be browsed and edited without a build system; building still requires one.

Double-click a file in the navigator to open it with the system's default
application for that file type. This includes Gorm/XIB interface documents and
source, image, sound, and other supporting files. Single-click continues to open
ordinary files in Ycode; interface documents wait for a double-click. Double-click
a group or directory to expand or collapse it.

### ProjectCenter projects

Open a `.pcproj` package containing `PC.project` or a legacy single-file
`.pcproj`. **File > Save Project** and the automatic save before a build
update file membership in place. Removing a reference leaves the file on
disk. Saving preserves existing categories, public headers, compiler options,
and custom metadata. If the project changed externally, review the changes
and reopen it before saving.

New ProjectCenter templates contain a marked file list in `GNUmakefile`.
Adding and removing sources, headers, resources, and subprojects updates
that list. Keep custom rules outside the markers or use `GNUmakefile.preamble`
and `GNUmakefile.postamble`. Generated lists require simple paths without
spaces or make metacharacters. Ycode stops the save if it detects edits
inside the list. Remove both marker lines to take over the list manually.
For existing projects without markers, update the GNUmakefile yourself when
changing membership or use **Adopt and Save** for matching ProjectCenter files.

- For **Aggregate**, use Add File or drag existing `Name.subproj` directories
  into the navigator, then save. GNUstep make builds the children in the
  project list. Double-click a child to open its `PC.project`, a nested
  `.pcproj`, or the Makefile directory in Ycode.
- For **Resource Set**, place assets in the project's `Resources` directory,
  add them to the navigator, and save. The template uses GNUstep's
  `resource-set.make` installation rules.
- The target selector reads `MakeTargets` from the adjacent `.ycode.plist`,
  falling back to ProjectCenter's `BUILDER_TARGETS`. Automatic uses
  `BuildTarget`. Clean, Test and Run use `CleanTarget`, `TestTarget` and
  `Executable`. Reopen the project after editing these settings.

For Application, Tool, Library, StaticLibrary, Framework, and Bundle projects,
**File > Save As...** converts the open project to an `.xcodeproj`. The
original ProjectCenter file stays in place. Conversion retains source files,
headers, resources, frameworks, libraries, search paths, compiler and linker
options, and the referenced Info.plist. Custom make rules and subproject
dependencies stay in GNUstep make. The converted navigator retains subproject
references. Aggregate and Resource Set projects use ProjectCenter format only.

Use **File > Export ProjectCenter Project...** to write a `.pcproj` package
containing `PC.project`. Export uses the selected target (or the only target)
and its default configuration. It writes current file membership, resources,
public headers, frameworks, libraries, and build options, and preserves metadata
from an imported ProjectCenter project. Paths are adjusted for the export
destination; source files stay where they are. Export leaves the active
document and its unsaved state unchanged.

Directories appear before files in the navigator. Compiled `.app` bundles
show their application icon when available, including resolved Products
references. Icons refresh after a successful build or clean; unbuilt products
use the generic icon.

### GNUstep project inspector

![GNUstep project settings for a tool](Documentation/GNUstepSettings.png)

Open a ProjectCenter project and choose **Project > Project Settings** or
**Product > Project Settings** on macOS. Save pending membership and graph
edits first. The inspector edits preprocessor, Objective-C, C and linker flags,
ordered include and library paths, public headers and the GNUstep installation
domain. Hover over Public headers to see available headers. Enter simple
space-separated paths in search order. Library and framework installations
use the selected public headers. Flags with make expressions, shell operators
or embedded newlines require manual rules.

For a ProjectCenter-generated GNUmakefile, **Adopt and Save** checks the
package name, literal file lists, standard includes and generated preamble
against the project metadata. Review the changes in version control. Ycode
backs up affected files with the suffix `.before-ycode`, moves the matching
generated flags into the main makefile and keeps custom rules and comments
outside the generated sections. Keep the backups until you verify the build.
To undo adoption, close the project and restore the backed-up files together.
Computed lists, mismatches and custom preambles can prevent adoption. Continue
managing those files manually. Saving an ordinary project never opts it in.

### Installing project types

Copy the [example bundle](Tests/ProjectTypes/Message.ycprojecttype) into
`Ycode/ProjectTypes` under the user or local Application Support directory,
or point `YCODE_PROJECT_TYPES` at a folder of bundles before launching Ycode.
Choose **File > New Project** and select **Message Tool**.

A `.ycprojecttype` directory contains `ProjectType.plist` with a unique
`Name` and a `Base` of Application, Tool, Library, StaticLibrary, Framework
or Bundle. Supply UTF-8 files directly under `Files/`. Matching names replace
starter templates. Additional `.m` and `.h` files join the source and header
lists. The other supported extensions are xib, txt, strings and plist.
`__PRODUCT_NAME__` expands to the sanitized product name. Bundles are
declarative. Ycode imports their templates without loading executable plugins.

## Editing and search

The editor defaults to a black background with white unhighlighted text. Saved
color preferences take precedence; **Preferences > Editor Colors > Restore
Defaults** applies the default palette.

The insertion cursor is red by default. Change it using **Preferences > Editor
Colors > Insertion cursor**. The color is saved and applied immediately to open
editors; **Restore Defaults** restores red.

Placing the caret immediately before or after `{}`, `()`, or `[]` highlights
its matching delimiter, including nested pairs. Punctuation inside C-style
comments and quoted strings is ignored. Highlighting is enabled by default;
toggle the **Preferences > Editor > Highlight matching delimiters** checkbox. Changes apply immediately to open editors. The highlight is temporary
and does not modify the file or its undo history.

The navigator's **Search** tab searches the contents of project file references,
including referenced folders and files outside the project directory. Enter text
and press Return for case-insensitive literal matches. Results show the file,
line, and matching text; select a result to open and select the occurrence.
Search includes unsaved changes in open editors and skips unreadable or binary
files. Run the search again after editing to refresh the results.

**Edit > Find...** and **Edit > Replace...** open a modeless panel for the
current editor tab. Search is literal, with options for case sensitivity and
wraparound. Use Next/Previous (or Return for Next), Replace, Replace & Find,
or Replace All. An empty replacement deletes matches. Replace operates on a
selected match; otherwise it finds the next match first. Replace All affects
only the current file and can be undone in one step. Switching tabs changes
the panel's target file. Searching alone does not mark the file changed.

**Edit > Replace in Project...** opens a modeless replacement preview. Enter
literal search and replacement text, optionally enable **Case sensitive**, and
choose **Preview**. Empty replacement text deletes matches. The preview lists
changed files and replacement counts; select a row to inspect its before/after
contents and uncheck files to exclude them. It uses unsaved text in open editors,
skips binary/unreadable files and version-control metadata, and includes external
files referenced by the project.

**Apply to Editors** opens the selected files and makes undoable, unsaved edits.
Save the files when ready; Undo in each file reverses that file's replacement.
If a selected file changed since the preview, cannot be opened as editable text,
or has an external-change conflict, Ycode stops before applying replacements.
Resolve the conflict and preview again. Editing either search field or changing
case sensitivity invalidates the preview. This is literal replacement, without
regular expressions or semantic renaming.

**Edit > Complete Word** offers case-sensitive suggestions from words in the
current file (including unsaved edits) and the active language's keywords.
With GNUstep’s default key bindings, Escape also opens completion.
Use the arrow keys to choose a suggestion and Return to accept it; Escape
cancels. Suggestions also appear after a 0.35-second typing pause once the
current word has at least three characters. Moving the caret or leaving the
editor cancels pending suggestions. Inserting multiple characters at once does not trigger the popup.
It is enabled by default; **Preferences > Editor > Enable word and keyword
completion** turns it on or off immediately for all editors. This is lexical
completion, without project indexing or type-aware member suggestions.

Optional clangd integration supports **Edit > Go to Definition**, **Go Back**,
**Show Type and Documentation**, **Document Symbols**, **Find References**,
**Complete Code**, and **Live Diagnostics** for C, C++, Objective-C, and
Objective-C++. Results appear in a searchable, modeless panel. Select a location
and press Return in the filter or double-click a row to open it. Completion
applies an undoable edit, including additional import/include edits. Numeric
snippet placeholders and defaults are expanded with the first argument selected;
unsupported snippet transformations and nested placeholders are omitted. Empty semantic results fall back to word completion.
Diagnostics underline errors and warnings without changing file contents.

In **Preferences > Editor**, choose **Automatic**, **Disabled**, or
**Custom executable**. Automatic searches PATH; Custom accepts an absolute clangd
path such as `/usr/bin/clangd-19` (press Return to apply). Language bundles can
configure other installed stdio servers for the same supported semantic features.
Custom overrides clangd only; Disabled applies to every language server.
All language servers remain optional.
Opening a C-family file in a project starts it in the background when available.
Unsaved documents are synchronized. Responses from obsolete text or cursor
positions are discarded; supplied diagnostic versions must match the current document.
Generic servers may omit diagnostic versions; clangd diagnostics require them.
**Edit > Restart Code Intelligence** refreshes the connection. Highlighting,
word completion, search, builds, and debugging remain available without clangd.

Ycode captures compiler commands during buildtool and Make/GNUmake builds and
keeps generated compilation databases in the user cache, separated by project,
target, scheme, configuration, and architecture. Buildtool captures unchanged
translation units too. Make capture covers common compiler names found on PATH;
an initial clean build may be needed to capture every source file. Absolute
compiler paths, custom compiler names, and response-file expansion are not
intercepted by the Make helper. CMake builds configure database export and use
the selected configuration and target. Automatic discovery checks the project
root, `build/`, captured commands, and then source-file ancestors. Within each
directory, `compile_commands.json` takes priority over `compile_flags.txt`.
These existing files are never overwritten by the capture helper.
For other toolchains, supply `compile_commands.json` or `compile_flags.txt` with
real compiler flags. Native xcodebuild requires an externally supplied database.
Semantic accuracy depends on those flags and clangd's support for the toolchain.
Semantic rename is available through **Edit > Rename Symbol…**; other semantic
refactorings are not implemented.

**Edit > Rename Symbol…** renames the symbol at the current cursor through the active language server.
Enter a new name and choose **Preview** to review all changed files, then
**Apply to Editors**. Rename changes stay unsaved, with undo available in each
file. All returned files are included together; overlapping edits, unsupported
file operations, unknown files, stale document versions, and changes made after
preview are rejected. Save the files when ready. clangd must have accurate
compiler settings and an index for project-wide references.

**Edit > Code Intelligence Status…** reports the language-server executable, current file
state, active indexing progress, outstanding requests, and compilation database.
Reopen it to refresh the report. This action is available even when clangd is
missing or disabled.

**Project > Code Intelligence Settings…** (**Product** on macOS) selects a
compilation database directory or a `compile_commands.json` / `compile_flags.txt`
file and supplies extra compiler arguments. Blank means automatic discovery.
Relative paths are resolved against the project directory; `~` is expanded.
Enter one argument per line, without shell quoting: for example,
`-I/home/me/Headers With Spaces` is a single argument. Extra arguments are added
to database commands and used as fallback arguments when no command exists.
These settings affect code intelligence, not compilation or linking.

**Preferences > Editor > Compiler defaults…** supplies defaults for projects
without overrides. Global database paths must be absolute. Uncheck **Use global
defaults** in a project's panel to replace both defaults; rechecking it restores
inheritance. An empty project path and flags explicitly select automatic
discovery without the global flags. Settings are stored in GNUstep user defaults
for the project's path, not in shared project files.

The panel reports the selected source or a configuration error. Extra flags use
a private database copy that is removed when its connection is replaced or
closed; original databases are not modified. Applying settings restarts affected
clangd connections. After editing an external database, use **Restart Code
Intelligence** to refresh its private copy. Invalid explicit paths and malformed databases are reported
as settings errors. An empty definition reply reports the selected settings and
suggests checking Live Diagnostics; it does not assume settings are missing.

**Edit > Open File Quickly…** (Command-Shift-O) filters the project's files by
path. The project navigator accepts files dragged from a file manager into an
Xcode project, adding references at the project root. Files can also be dragged
out to other applications. Directory projects keep their filesystem-derived
layout; internal drag reordering and moving files are not implemented.

Open text files update automatically when changed outside Ycode. Monitoring uses
inotify on Linux, kqueue on macOS/BSD, and Windows directory-change notifications;
there is no recurring file-polling timer. Watchers are shared by open files in
each directory, event bursts are coalesced, and closing the files releases their
watchers. Atomic replacement saves remain watched.

Clean files reload while preserving the selection and scroll position. Unsaved
local edits are preserved when the disk version changes; the tab gains a `!`
marker and an explanatory tooltip. Saving then offers **Overwrite**, **Reload**,
or **Cancel**. A deleted or unreadable file stays in the editor and is flagged
rather than replaced with empty text. Image and sound previews are not refreshed
by this text-file watcher. Platforms without one of these notification backends
log that monitoring is unavailable rather than silently falling back to polling.

Closing a tab or project, or quitting Ycode, asks whether to Save, Don’t Save,
or Cancel for each modified file. Cancelling or a failed save prevents closure.

Each project remembers its last selected source file and
reopens it next time. Closing the last source tab clears that saved selection;
missing files are skipped when reopening the project.

**File > Recent Documents** lists recently opened projects, newest first.
Choose an entry to reopen it, or **Clear Menu** to clear the saved history.
Missing projects remain listed but disabled.

Sound resources have an oscilloscope waveform icon in the navigator. Selecting one opens
a read-only preview and reveals the **Sound** inspector (even if the inspector pane was hidden), which shows a green waveform on a dark oscilloscope grid,
duration, sample rate, and channel count. A yellow cursor tracks playback through
the waveform. Use **Play**, **Pause/Resume**, and
**Stop** to audition it. Switching files or closing the window stops playback.
Supported playback formats depend on the installed NSSound codecs. GNUstep builds
enable background waveform decoding when `pkg-config sndfile` is available
(install the libsndfile development package before building); without it, playback
remains available and the inspector explains that waveform support is unavailable.

**Preferences > Indentation** controls tab and indentation width (1–16 spaces, default 2)
and whether indentation inserts spaces (the default) or literal tabs. Settings
are saved and update open editors immediately without rewriting existing whitespace.
The **Honor project .clang-format settings** option is enabled by default; turn
it off to use your chosen width and indentation style even in configured projects.
**Auto indentation (spaces)** independently sets how many literal spaces to add
after control statements and opening braces, and remove after closing braces (1–16, default 2).
This setting applies even when the project uses tabs or a different indent width.

The editor highlights keywords, types, function and method names, constants,
numbers, strings, and comments in Objective-C, C, C++, Swift, JavaScript,
TypeScript, Python, Ruby, and Java. Highlighting also covers GNUmakefiles, CMake files,
shell scripts, JSON, XML, property lists, and project files. GNUmakefile and
CMakeLists.txt are recognized by filename. Colors use lexical patterns;
they do not require a successful build or a language server.

Language support is supplied by versioned bundles. The included C-family,
Python, Ruby, Java, and standard-language bundles can be extended or overridden
without changing the editor. Python suite headers and Ruby blocks use the
configured indentation spaces; Ruby closing keywords align with their opening
blocks. **Edit > Comment/Uncomment Lines** toggles line comments using the
current language, supports undo, and marks the file modified when its content
changes. See [Language bundles](LANGUAGE_BUNDLES.md) for installation paths,
provider APIs, and the definition format. The [plugin SDK](SDK/README.md) installs
public headers, build support, examples, and an HTML API reference for external
bundles. Use `make -C Applications/ycode install-sdk` to install it separately,
or `make -C Applications/ycode check-sdk` to verify a staged installation.
Native providers can supply Return
indentation, **Edit > Format Document**, and commands under **Edit > Language
Commands**, while retaining normal undo and saving. Bundles can also configure
installed stdio language servers; the custom executable preference continues to
override clangd only.

**File > Save** and its keyboard shortcut save the active source tab. With no
source tab open, Save saves the project.

The navigator's **Add File...** and **Remove File from Project** actions update
project references and build-phase membership and mark the project as modified.
Removing a reference leaves the file on disk. Use **File > Save Project** to
save these changes while a source tab is open. Adding a group also marks the
project as modified.

Ycode starts without creating an untitled project. On GNUstep, the main menu
uses Info for About, Preferences, and Help, with Services, Hide, and Quit at
the top level. Build and run commands are in Project; window commands are in
Windows. The editor rulers show character columns across the top and source
line numbers down the side, following the font size and scroll position.
In Preferences > Editor, enable **Show column guide at column** to draw a
vertical guide after the chosen number of character columns. It is off by
default, with column 80 selected. Enter a positive column number and press
Return to apply it to open editors. The guide follows the editor font and
horizontal scrolling independently of the rulers. Choose Column guide color in the same pane to save a custom color and apply it immediately to open editors.
The editable area fills the window as it grows while long lines remain
horizontally scrollable. Return adds an indentation level after an opening
brace or a control statement awaiting its body, ignoring punctuation in comments
and strings. After a line beginning with a closing brace, Return removes the configured
auto indentation amount (two spaces by default), stopping at
column zero. A closing brace followed by a new
opening brace starts the new block instead. Completed statements do not add a level.
Tab reindents the current line or shifts selected lines, Shift-Tab
unindents selected lines, and closing delimiters align with their opening
line. Shift-arrow keys extend or contract the selection from its anchor.
Indentation defaults to two spaces and reads `IndentWidth`, `TabWidth`, and
`UseTab` from the nearest parent `.clang-format` file.

Control-statement bodies, including multiline conditions, use the auto
indentation preference and always insert spaces. Block indent/unindent measures mixed tabs and
spaces in columns, so Shift-Tab removes one indentation level even when tab
stops are wider. Shift-Tab also unindents the current line without a selection.
**Edit > Convert Tabs to Spaces** expands every tab in the current file to its
configured tab stop, preserving line endings and the selected text. Conversion
is one undoable edit and does not change indentation preferences.

When quitting with an active project program, debugger, build, or test, Ycode
offers **Terminate and Quit** or **Cancel**. It checks all open projects and
reviews unsaved files before asking to terminate their processes.

## UML class diagram

Choose **Project > UML Diagram** on GNUstep or **Product > UML Diagram**
on macOS. Ycode reads Objective-C declarations from project files and
open editor buffers, including workspace members and aggregate subprojects.
The diagram is read-only. Use **Refresh** to pick up edits.

![UML diagram of Shape, Circle, Square and the Drawable protocol](Documentation/UMLDiagram.png)

- Solid lines with hollow triangles point to superclasses and inherited
  protocols. Dashed lines with hollow triangles point to adopted protocols.
  External parents and protocols appear inside class boxes when their
  declarations are outside the project.
- **Associations** starts on. Solid purple lines with open arrows point to
  project classes referenced by instance variables or properties.
- **Dependencies** starts off. Dashed orange lines with open arrows point
  to project classes used as method arguments or return types. When both
  switches are on, an association takes precedence over a dependency in
  the same direction.
- Choose a class or protocol to see its immediate incoming and outgoing
  relationships for the enabled link types. Select
  **All classes and protocols** to restore the whole diagram.
- Toggle **Members** to hide or show fields, properties and method selectors.
  Use **-**, **100%** and **+** to zoom. Double-click a box to open its source.
- **Export SVG** saves the complete current diagram, including portions
  outside the visible scroll area.

The source scanner merges categories and implementations by class name.
It skips comments and string literals. It does not expand macros, evaluate
conditional compilation, or infer ownership from field types. Multiple
definitions of the same class across targets share a box.

Run the focused checks with
`make -C Applications/ycode/Tests check YCODE_TEST_ARGUMENTS=--check-uml`
on a GUI display.

## Dependency editor

Choose **Project > Dependencies…** on GNUstep or **Product > Dependencies…**
on macOS. Save project membership changes first. The editor works with local
Xcode targets and with ProjectCenter subprojects.

![The Core subproject builds before App and Tests](Documentation/Dependencies.png)

Drag **from the prerequisite onto the target that needs it**. For example,
drag Core onto App, then Core onto Tests. Arrows point in build order. App
and Tests share a column because they can start independently after Core.
An existing link, a self-link, or a link that would create a cycle is rejected.

- Click a card to select it. The two menus below the graph read from left
  to right as “App requires Core”. Choose a pair and click **Add Link** or
  **Remove Link**. A check mark identifies an existing prerequisite.
- Double-click an Xcode target to open its build settings. Double-click a
  subproject to open it in Ycode.
- **Earlier** and **Later** change the numbered subproject order while
  keeping prerequisites ahead of consumers.
- **Save Graph** applies changes. **Reload** reads the project again. The
  editor checks for unsaved project edits and conflicting changes on disk.
  Closing a modified graph offers Save, Discard, and Cancel.
- Leave the graph open during a build to follow target activity. Cards use
  target announcements in build output. Quiet builds and tools that omit
  those announcements can show only an overall result.

For ProjectCenter, Ycode stores explicit links in the `YCodeDependencies`
dictionary and writes the ordered `SUBPROJECTS` list to the project and the
managed section of its GNUmakefile. Linked aggregates use GNUstep make's
parallel subdirectory rules for all and check. A project starts when its
prerequisites finish. Installation remains serial. Older serial aggregates
pick up the new rules when saving a changed graph or GNUstep settings.
Projects with handwritten, unmarked
makefiles open read-only. Add or remove subprojects in the navigator, save,
then reload the graph.

Xcode saves use local `PBXTargetDependency` and `PBXContainerItemProxy` objects.
External project references stay in the file and are excluded from the graph.
As with Project Settings, saving can normalize formatting and comments.
Buildtool follows transitive prerequisites even when only one target is selected.

### Workspace dependencies

Choose **File > New Workspace**, select project packages or makefiles and
save a new `.xcworkspace`. You can also open an existing workspace through
**File > Open Project**. The navigator lists the member projects. Double-click
a member to open it. Use **Project > Dependencies** to add prerequisites
between whole projects. Save Graph writes `YCodeDependencies.plist` inside
the workspace. The original XML and individual projects stay untouched.

**Build** runs independent projects in parallel using a temporary makefile.
GNUstep members use their GNUmakefile and other make members use the selected
makefile. Xcode members use buildtool on GNUstep and xcodebuild on macOS.
**Clean** reverses the dependencies. Failed prerequisites block their consumers.
Save member edits before building. Links are specific to Ycode and do not
modify Xcode schemes. Open each project to edit its internal target graph.

## Project build settings

For an open `.xcodeproj`, choose **Project > Project Settings…** (**Product** on
macOS). Select the project or a target, then one of its saved configurations.
**Form** lists common settings; **Advanced** includes additional keys and lets
you add your own. The table distinguishes local overrides from project-level
values in the matching configuration. SDK defaults and `.xcconfig` values are
resolved during the build and are not expanded in this table.

Select a row to edit its value, or enter a new setting name. Choose **String**
or **List (one per line)** to preserve argument and search-path types. **Set
Override** updates the draft; typed values also follow their original
configuration when switching views or saving. **Remove Override** restores
inheritance. Use `$(inherited)` or `${inherited}` to extend a parent setting.
Common keys cover compiler and linker flags, search paths, product name, bundle
identifier, architecture, SDK, optimization, and Mach-O output type.

The **Automatic Reference Counting (ARC)** control offers **Inherit / Default**,
**Yes**, and **No**. Enabling ARC requires Clang and a compatible Objective-C
runtime, such as libobjc2 on GNUstep. Sources using manual reference counting
must be converted or excluded from ARC with per-file flags.

**Source** displays the complete project property list and accepts changes to
existing configurations' `buildSettings` dictionaries. This first version keeps
project objects, references, and configuration names fixed. Invalid Source stays
editable and cannot be saved or replace the Form draft. Source formatting and
comments may be normalized on save; unknown fields and objects are preserved.

**Save Settings** writes the project and updates Ycode's open build model for
the next build. It refuses to overwrite external file edits or unsaved project
structure, or to save during a build/run operation. Use **Reload** after saving
structural changes. Closing the panel, project, or application offers to save,
discard, or cancel when settings are modified. Directory and ProjectCenter
projects continue to use their existing makefile and configuration editors.

## Running tests

In the **Test** tab, choose **Run Tests** to save edits and run the project's
tests. Results update with each XCTest case and show passed, failed, and skipped
states. On GNUstep, Xcode projects are built with `buildtool`, then their unit-test
bundles run with `xctest`; both tools must be on `PATH`. Tests with `TEST_HOST`
run inside their built application using Ycode's embedded test helper, so app
classes, resources, and launch setup are available. Startup failures appear in
the Test tab as well as Console. Native macOS uses
`xcodebuild test`. GNUmakefile projects use `make check`, and other make projects
use `make test`. Full output and build/runner errors appear in Console.
**Project > Stop** cancels the operation. Each run replaces the previous results.

Run the dependency editor checks with `make -C Applications/ycode/Tests check YCODE_TEST_ARGUMENTS=--check-dependencies`.

Run the ProjectCenter checks with `make -C Applications/ycode/Tests check YCODE_TEST_ARGUMENTS=--check-projectcenter` on a GUI display.

Run the application regression checks with a working GUI display (or under
`xvfb-run -a` on a headless GNUstep system):

```sh
make -C Applications/ycode/Tests check
```

## Terminal

Choose **Project > Open Terminal** (**Product > Open Terminal** on macOS), or
select **Terminal** beside Console, Issues, and Debugger. A separate interactive
shell starts in each project's directory the first time you open its terminal.
It uses your `SHELL`, falling back to your account's shell or `/bin/sh`.
Switching tabs and hiding the bottom area keep the shell running. Closing the
project hangs up the shell and its foreground job.
The menu changes to Close Terminal while the terminal is visible. Closing hides
the pane and preserves the shell session; Open Terminal brings it back.

Use the terminal for custom `make` targets, Git, scripts, and interactive tools.
Console continues to display Ycode-managed build and run output. **Project > Stop**
controls those operations; in Terminal, **Ctrl+C** interrupts the foreground
job and **Ctrl+D** sends end-of-input. Type `exit` to leave the shell; Return on
the exited screen starts a new one. **Restart Terminal** in its context menu
hangs up the current session and starts again in the project's original directory.

Drag to select text, then use **Edit > Copy** or the context menu. **Paste**
supports bracketed-paste mode when requested by the shell or program. Scroll
with the scrollbar, mouse wheel, trackpad, or Shift+Page Up/Down through saved lines (5,000 by default);
typing returns to the live screen. When a program enables mouse reporting,
hold Shift to select text or use the context menu instead of sending mouse input.
Resizing the pane updates the PTY size and notifies the foreground program.

**Preferences > Terminal** controls the fixed-pitch font and size, default text
and background colors, scrollback limit, audible bell, and permission for
programs to blink the cursor. Settings apply immediately to all open terminals
and are saved for future sessions. Font changes update the terminal's row and
column counts without restarting its shell. Program-specified ANSI colors stay
intact. Scrollback can retain up to 50,000 lines; choose 0 to disable it.
Reducing the limit discards the oldest saved lines. **Restore Defaults** resets
only Terminal preferences, leaving editor and other pane settings unchanged.

Use the font button to open the native Fonts panel
and choose a fixed-pitch font (6–72 points). Text, background, and cursor colors
apply immediately through the Color panel. The cursor defaults to red. Choose
Program controlled, Block, Outline, Vertical line, or Underline for its shape.

The native Objective-C parser ported from GNUstep Terminal.app handles ANSI/VT100 and many VT220/xterm sequences: cursor motion,
erase/insert/delete, scrolling regions, saved cursors, alternate screens,
DEC line drawing, UTF-8 with wide/combining characters, 16/256-color and
24-bit color, bold/italic/underline/reverse/conceal/strike/blink, application
cursor/keypad modes, function keys, mouse reporting, and terminal queries.
The child sees `TERM=xterm-256color` and `COLORTERM=truecolor`.

This is a text terminal, not complete xterm emulation. Sixel/inline graphics,
OSC hyperlinks and clipboard access, and VT double-height/double-width line
rendering are not implemented. Font coverage determines which Unicode glyphs
can be displayed. Scrollback does not reflow when the pane width changes.
Interactive sessions currently require POSIX PTYs (GNUstep on Unix or macOS);
Windows reports that the terminal is unavailable. No external terminal app or
external emulator library is required. The Info panel retains the attribution
that the terminal emulation code is based on libvterm. The parser is licensed
under GNU GPL v3 or later; attribution and license texts are included in
`Resources/ThirdPartyLicenses`.

## Debugging

Choose **Project > Debug** to build the selected target and start a debugger.
Ycode uses **GDB** when the project directory has no `.ycode.plist` or the
file omits `DebuggerBackend`. To select **LLDB**, add this entry inside the
file's top-level dictionary and reopen the project.

```xml
<key>DebuggerBackend</key>
<string>lldb</string>
```

Install the executable for your chosen backend on `PATH`. GDB uses `gdb`
with MI2. LLDB uses LLVM's `lldb-dap` adapter. To specify an executable path,
use the `DebuggerPath` preference for GDB or `LLDBDAPPath` for LLDB, for
example `defaults write Ycode LLDBDAPPath /usr/bin/lldb-dap-22`.
Build with debug symbols for source stepping. See
[Debugger bundles](DEBUGGER_BUNDLES.md) for installation and the provider API.

**Project > Debugger** provides Go, Pause, Continue, Restart, Next, Step Into,
Step Out, and Up/Down stack-frame navigation. Debug initially waits for Go,
so you can set breakpoints before the program starts. Select a source line and
choose **Toggle Breakpoint at Selection** to add or remove a breakpoint;
Ycode remembers source breakpoints per project in its user preferences.
The bottom pane has separate **Console**, **Issues**, **Debugger**, and **Terminal** tabs.
The Debugger tab contains the debugger transcript, icon buttons for execution
controls, and a command field. Hover over a button to see its action name. Build and program output remain in Console. Starting a debugger session
or stopping at a source location selects the Debugger tab.

While debugging, a gutter appears beside the source line numbers. Click it to
add or remove a breakpoint; Shift-click a breakpoint to enable or disable it.
These actions also work while the program is running under GDB; pausing first
is not required.
Breakpoints can only be set in source implementation files, not headers or
resource/configuration files. The breakpoint gutter and menu command follow
this restriction.
Enabled breakpoints are red dots, including those awaiting resolution by GDB;
disabled breakpoints are grey.
A yellow arrow marks the current stopped line, drawn behind the breakpoint dot
when both occupy that line. The arrow clears on resume, exit, or session end.
GDB breakpoint commands also update the markers. Breakpoints relocated by GDB
appear at the executable source line. Saved breakpoints remain visible outside
a debug session, and their enabled/disabled state is remembered per project.
Before Go, a source file in a shared library may produce GDB's "No source file
named" message. If GDB accepts a pending breakpoint, Ycode reports that it will
be resolved when the library loads. For example, GormCore breakpoints normally
resolve when Gorm starts. A breakpoint that remains pending requires checking
the loaded library, its debug symbols, and source path.

Both Console and Debugger output are read-only but selectable. Use **Edit >
Copy**, the right-click **Copy** menu, or Ctrl+C to copy selected output.
Ctrl+A or the right-click **Select All** menu selects the full transcript.

The Debugger tab has a vertical split with a grid-free variables outline
to the left of its output. Name, Value, and Type columns show locals (including arguments)
and globals from the selected frame's source file. Expand structures, arrays,
and pointers to inspect children; large values show up to 200 children per
expansion. Values refresh when execution pauses or the selected frame changes,
and clear on resume. Debug symbols are required; unavailable values are reported
in the outline. The variables icon at the right of the debugger toolbar shows or hides the left pane. Its visibility
and divider proportion are saved in user defaults and restored next time.

The selector at the top of the variables pane switches between **Variables**,
**Stack Frames**, **Threads**, and **Breakpoints**. Double-click a frame or thread
to select it and update source navigation and variables. Stack results are limited
to 200 frames. Results from an earlier stop are discarded after resuming.

In **Variables**, enter an expression and choose **Add Watch**. Select a watched
expression and choose **Remove** to remove it. Watches use the selected stopped
frame and support the same child expansion as locals. Names are retained while
running; values are unavailable until the next stop. Expressions are evaluated
by the debugger and may have the usual debugger-expression side effects.

In **Breakpoints**, select a row, enter a condition, and choose **Set Condition**.
An empty condition clears it; double-click a row to copy its current condition
into the field. With GDB, conditions are saved only after GDB accepts them, or immediately
when configuring a breakpoint before launch. The status column distinguishes
Saved, Pending, Resolved, and Disabled. Watch expressions and conditions are
remembered per project. Additional inspection controls require a backend that
implements the optional inspection API; both bundled backends implement it. LLDB shows enabled and disabled breakpoints and reports unresolved locations in the transcript.

The toolbar status distinguishes **Building for Debug**, **Starting debugger**,
**Debugger ready**, **Running under debugger**, **Stopped**, and **Program exited**.
The debug area opens when a session starts, and the gutter appears before the debugger
becomes ready. **Run** remains a separate, non-debugger operation.

With LLDB, enter commands such as `bt` and `frame variable` in the Debugger tab.
When the program exits, choose **Project > Debug** to start another LLDB session.
With GDB, the field accepts commands such as `print variable`,
`backtrace`, `break main`, `disable 1`, and `enable 1`. Press Return to send a
command. **Project > Stop** ends the debugger session; an inferior's normal exit
leaves GDB available for another Go. A failed build never launches the debugger.

## Interface editing and environment diagnostics

Gorm/XIB/NIB previews provide **Open in Gorm** (**Open in Xcode** on native macOS),
**Refresh Preview**, and **Open Source**. Save changes in the external interface
editor and return to Ycode to reload a changed archive, or refresh explicitly.
Select a connection and use Open Source to find the project's source/header with
the corresponding custom class name and locate its outlet or action. This is
class-name-based navigation, not semantic resolution of arbitrary class layouts.

The **Connection Check** column reports missing source/destination objects and
missing outlet/action names. First Responder and File's Owner remain valid
runtime endpoints. These structural checks do not instantiate application
classes, connect outlets, or claim that a runtime selector exists.

**Info > Development Environment…** (**Help** on macOS) reports the running
application and executable paths, clangd/GDB configuration, and loaded runtime
libraries. On Linux it detects multiple loaded GNUstep Base libraries and explains
how to resolve that installation mismatch. The report is selectable for copying.

The focused integration suite exercises debugger-pane actions, startup visibility,
watch/condition persistence, stale replies, semantic rename and undo, completion
imports/snippets, and interface preview refresh:

```sh
make -C Applications/ycode/Tests check YCODE_TEST_ARGUMENTS=--check-ide-workflows
```

## Source control

**Project > Source Control...** (**Product** on macOS) opens the Git repository
containing the project. Git must be on `PATH`. The panel covers the entire
repository, including files outside the project subdirectory. **Refresh** reads
saved-file status, local branches, remotes, upstream and ahead/behind counts.
Counts describe the last fetched remote state; **Fetch** updates it. Detached HEAD
is shown explicitly and must be switched to a local branch before Push or Pull.

The permanent **Commit All** scope line reports the number of saved changed paths
and explains that selection and partial staging do not exclude files. The table's
two status characters describe the index and working tree; `??` means untracked,
and `U` (also `AA` or `DD`) identifies an unresolved conflict.

### Review and commit

Select files and choose **Diff** or **Staged Diff**. With no selection, the review
covers the repository. Diff includes new files without staging them; additions and
removals have distinct colors. Binary files receive Git's binary-difference summary.
Double-click a file or choose **Open File** to inspect it in the editor.
**Stage** and **Unstage** operate on selected paths, including deletions and both
sides of renames. Unsaved buffers in any project window must be saved before Stage.
Unstage preserves working files, including before the first commit.

Enter a subject in the commit field and an optional multiline message in the text
area below it. **Commit All Changes** saves modified repository buffers across all
open project windows, stages current additions, modifications and deletions, and
commits them regardless of the table selection. This replaces partial staging with
current disk contents. Ignored untracked files and the contents of nested repositories
are excluded. Unsaved project-document metadata is not an editor buffer; save the
project first when changing its structure. Changes made after staging starts need
a later commit. External-change conflicts and failed saves stop the operation.

Resolve Git conflicts and explicitly Stage their resolutions before committing.
Identity, hooks and signing settings still apply. Failures retain the subject and
body. Cancellation or failure may leave files saved or staged; Ycode does not roll
those changes back. It does not remove Git lock files after interrupted operations.

**History** replaces the changed-file table with a graphical branch-and-merge
view alongside commit subjects, branch/tag labels, authors, dates, and short
commit IDs. **Current Branch** shows history reachable from HEAD, including
merged branches; **All Branches** includes other local and remote branches and
tags. Colored commit nodes and curved paths show parent relationships in Git's
topological order, with one row per commit.

Select a commit to show its full message, changed-file summary, and patch below.
**Show Commit** also reloads the selected commit. Enter a number in **Commits**
and press Return or **Apply** to set the limit (1–100000; initially 50). Ycode
remembers this choice for future panels and keeps it when switching branch
scope. **More History** doubles the displayed limit, up to 100000, while
preserving selection. **Refresh** updates history along with repository
metadata. Choose **Changes** to return to the working-tree file list.

Reviews and command output are bounded to 8 MiB and report truncation. A
truncated history response is not shown as a partial graph.

### Share on GitHub

Choose **Share on GitHub…** once. If the project has no Git repository,
confirm initialization in the project directory. If there are changes,
review the files and `.gitignore`, enter a message and choose **Commit All
and Continue…**. This saves open repository editors and commits all changes,
including untracked files that Git does not ignore. **Cancel** ends sharing.
Cancelling the upload leaves any local commit in place.

For a selected GitHub remote, check the URL and destination branch and choose
**Push**. This uses your Git credentials. You can also use the panel's
**Push** button directly to send committed history.

To publish a new repository, choose **Create Another…** if prompted about an
existing GitHub remote. Enter a repository name (or `owner/name` for an
organization), an unused remote name, and **Private** (the default) or
**Public** visibility. **Create and Upload** runs
`gh repo create --source … --remote … --push` for the whole repository
shown in the dialog. Existing remotes are preserved.

Creation requires the GitHub CLI (`gh`) on Ycode's PATH. Run
`gh auth login --hostname github.com` in Terminal first. For HTTPS Git
credentials, run `gh auth setup-git` if needed. SSH agents also remain supported.

If creation succeeds but uploading fails or is cancelled, the GitHub repository
may already exist. Refresh and inspect the remote, then use **Push** to finish;
Ycode does not delete repositories or retry creation automatically.

### Remotes, branches and synchronization

Enter a remote name and URL, then choose **Save Remote** to add it or update its
fetch URL. Select a configured remote (or type its name and press Return) to load
its URL. If Git has a separate push URL, the destination summary displays that
actual push URL; Save Remote does not change a separately configured push URL.
Git credential helpers, SSH agents and SSH configuration remain authoritative.
Interactive credential entry is available through Terminal, not the Git panel.

The **Local branch** field lists existing local branches and accepts a new name.
**New Branch** creates and switches to it. **Switch Branch** selects an existing
local branch. Both require saved editors and a clean repository, including no
untracked files; Ycode does not automatically stash or discard work.

The **Remote branch** field chooses the destination branch; blank means the
current local branch name. **Push** explicitly sends the current HEAD to that
branch on the selected remote and establishes its upstream. It does not save or
commit working changes. The summary displays the selected destination. A successful
push refreshes branch state. Push never requests a force update.

**Fetch** downloads the selected remote's refs without changing working files.
**Set Upstream** associates the current local branch with the selected remote
branch, which must already have been fetched. **Pull (FF only)** updates from the
selected remote branch only when a fast-forward is possible. It requires a clean
repository and saved editor buffers; it never automatically merges, rebases or
stashes. Divergence and rejected pushes are reported without rewriting history.
Open editors refresh after successful Pull or branch switching, preserving edits
made while Git was running through the normal external-change conflict handling.

### Conflicts and reverting

**Conflicts** selects the unresolved paths. Select one and choose **Merge View**
to inspect Base, Ours and Theirs (Git index stages 1, 2 and 3) side by side, with
an editable resolution below. These stage labels follow Git semantics, including
during a rebase. Missing stages are marked unavailable. For UTF-8 text files,
**Apply to Editor** creates an undoable, unsaved editor change. Save the file and
Stage it explicitly to mark it resolved. If the file or any open buffer changed
since preview, reopen Merge View. Deleted, binary or non-UTF-8 files require manual
resolution through the editor or Terminal; their available stages can be inspected.

**Revert…** restores selected tracked paths to HEAD in both the index and working
tree. Its confirmation lists the affected paths and defaults to Cancel. Deleted
files are restored; staged new files absent from HEAD are removed. Untracked files
are refused. Revert requires an existing commit and cannot be undone in the editor.
Unsaved edits in any project window block it before confirmation. Open editors in
all windows are checked for external changes after completion.

### Progress, cancellation and deadlines

Git output streams while operations run, including network progress and hooks.
**Cancel** stops the operation and its ordinary descendants: the bundled runner
uses an isolated process group on POSIX and a kill-on-close job on Windows. POSIX
cancellation escalates from termination to a forced kill after one second. A child
that keeps the output pipe open after Git exits is also stopped; detached processes
cannot keep the panel indefinitely waiting on that pipe.

The default per-command deadline is five minutes. Set the `YCodeGitCommandTimeout`
user default to a number of seconds (at least one) to adjust it, for example
`defaults write Ycode YCodeGitCommandTimeout 900`. After cancellation or timeout,
inspect repository state before retrying: a push may already have updated the remote.
Authentication failures include guidance to check helpers/agents or use Terminal.
Deliberately detached processes that escape a POSIX process group are outside its
termination scope. No remote operation is performed just by opening or refreshing
the panel.

## Makefile folders

Use **File → Open Project** and select `GNUmakefile`, `makefile`, or `Makefile`,
or the folder containing it. Opening the makefile uses its containing folder as
the project and reuses that folder's window if already open.
Ycode shows the folder's files and subfolders without
creating an Xcode project or changing its makefiles. Hidden entries and the
`obj` and `build` directories are omitted from the navigator; directory symlinks
are not traversed. Use the navigator's **Refresh Folder** menu after adding files
outside Ycode. **Add Group** creates a real subdirectory in this mode.

Build invokes `make` in the selected folder, Clean invokes `make clean`, and
Tests invokes `make check` for GNUmakefile projects or `make test` otherwise.
Compiler output appears in the console and issues panes as usual.

Optional settings live in `.ycode.plist` inside the folder. Use **File > Create .ycode.plist** to create and open this file for editing. The command is enabled
for directory and ProjectCenter (`.pcproj`) projects without an existing settings file.
For `.pcproj` projects it writes beside the project, in the source directory,
not inside the project package. It preserves current
settings and supplies `CleanTarget = clean` and `TestTarget = check` for
GNUmakefile projects (`test` otherwise). The command sits below **Save Project**
and is disabled for Xcode (`.xcodeproj`) projects or when the file already exists.
The generated `Executable` uses an existing configured path, the ProjectCenter
runnable product, or a built application/tool discovered in a directory project.
Application bundles use the executable inside the bundle, including its declared
executable name. Paths within the project are stored relative to its directory.
If no executable can be identified unambiguously, the file is created without
`Executable`. Settings can be saved before building a product. Build targets
can be added manually. For example:

```plist
{
    MakeTargets = (all, application, tools);
    BuildTarget = all;
    CleanTarget = clean;
    TestTarget = check;
    Executable = "obj/My Tool";
}
```

Reopen the folder after editing these settings. `MakeTargets` supplies the
Target toolbar choices; Automatic uses `BuildTarget`, or make's default target
when omitted. Clean and Tests use their own targets. `Executable` is an absolute
path or a path relative to the folder, and enables Run and Debug after building.
For an application bundle (including GSWeb `.gswa` bundles), specify the bundle
path or the executable inside it. Ycode does
not parse arbitrary makefiles to discover targets. For directory projects without
a configured executable, Run and Debug discover a built product or open a file
chooser. Build first if needed, then select the executable. The result is saved
to `.ycode.plist` and used immediately; cancelling leaves settings unchanged.
Save Project creates or updates `.ycode.plist` with the same defaults as explicit
creation, preserving custom settings. Opening a folder, Build, Clean, and Tests
do not create settings merely by being invoked. Makefiles remain authoritative
for sources and dependencies. Project Save As does not convert or move this folder.

## Architecture selection

The status field after Architecture shows
`Project Name - Col 1, Row 1 - Activity - Build Time`, followed by a separator.
The one-based character column and row follow the cursor in the active text
editor and are omitted when no text editor is active. Cursor positions are saved
per file between sessions; reopening a known file reveals its saved cursor, while
a new file starts at the beginning. Build time updates in seconds while building and retains
the completed duration until the next build or project change. Activity reflects
building, running, debugging, testing, cleaning, failure, or cancellation; otherwise
it shows Ready. Before the first build, the duration is shown as a dash.

The **Architecture** toolbar selector follows Target. Native leaves the build
command and environment unchanged. Explicit selections are saved per project;
controls are disabled while a build or debug session is active.

For Makefile projects, Ycode passes `ARCH=<selection>` to make. All selected
builds receive `ARCH`, `ARCHS`, `CURRENT_ARCH`, and `YCODE_ARCH` in their child
process environment. On macOS, xcodebuild additionally receives `-arch`.
GNUstep buildtool does not implement `-arch`; its compiler and linker must instead
come from a configured toolchain environment.

Configure non-native toolchains in the project folder's `.ycode.plist`, under
`ArchitectureEnvironments`. Each architecture maps to a dictionary of environment
variable names and string values (for example `PATH`, `GNUSTEP_MAKEFILES`, and
compiler/sysroot settings appropriate to your toolchain). These overrides apply
only to that project's child processes. Additional architecture keys appear in
the selector. Native does not apply any overrides.

Ycode rejects a non-native GNUstep build when its environment entry is missing
or empty. Supplying an entry does not install or validate the cross-compiler,
SDK, runtime, or target libraries: configure those first, and ensure your
makefile or buildtool setup uses them. The build scripts must honor the selected
architecture and isolate their output directories, or you must Clean before
switching architectures to prevent reuse of incompatible objects. Running and
debugging foreign binaries still require an appropriate execution environment.
