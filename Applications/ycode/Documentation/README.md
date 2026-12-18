# Ycode documentation

This directory follows the GNUstep documentation layout used by Gorm: hand-written
gsdoc overview pages and API comments in the source headers are built together by
`documentation.make`. The generated references include class, protocol, category,
function, type, constant, variable, and macro indexes.

## User guides

- [Ycode user guide](../README.md): installation, projects, editing, builds,
  debugging, tests, terminal, and source control.
- [Build your first app](../../../Documentation/Ycode-Quickstart.md): a walkthrough
  for new GNUstep users.
- [Offline help](../Resources/YcodeHelp.txt): the guide available through
  **Info > Help** on GNUstep and **Help > Ycode Help** on macOS.
- [Buildtool configuration](../../../Documentation/README.md): command-line
  builds and `buildtool.plist` configuration.

## Build the reference

Install GNUstep make and GNUstep Base with XML support and `autogsdoc` on `PATH`.
The documentation build reads sources; it does not require building Ycode,
launching the GUI, or installing UIKit to document its project template.

From the repository root:

```sh
make -C Applications/ycode/Documentation
```

Open `Applications/ycode/Documentation/Ycode/Ycode.html` for the overview and API
indexes. The reference bundles are:

| Bundle | Contents |
| --- | --- |
| `Ycode` | IDE controllers, project and editor models, terminal, and extension protocols |
| `YcodeGDB` | GDB/MI debugger and variable inspection implementation |
| `YcodeBuildtool` | Buildtool editor setting metadata and validation |
| `YcodeAppKitTemplate` | Generated AppKit application's delegate |
| `YcodeUIKitTemplate` | Generated UIKit application's delegate |
| `YcodeGSWebTemplate` | GSWeb application, session, page, and direct-action classes |
| `YcodeWebObjectsTemplate` | GSWeb WebObjects-compatible application template |

Each bundle has a same-named HTML overview page. Separate template bundles avoid
collisions between their `AppController` classes and Ycode's application delegate.
The header lists include all tracked Ycode header locations.

GNUstep's standard `install` and `uninstall` targets manage these bundles under
its configured developer documentation directory. A normal documentation build
does not install anything. Remove generated output with:

```sh
make -C Applications/ycode/Documentation clean
```

## Maintaining the documentation

Edit the `.gsdoc` overview pages and autogsdoc-style comments in the source
headers. Keep user-facing instructions in the existing guides linked above.
Document current implementation behavior, including placeholder methods and
subclass hooks. Add a new header location to `GNUmakefile` if introducing another
bundle or template directory.

Generated HTML, gsdoc, indexes, and dependency files live in the ignored bundle
directories. Do not commit them. Rebuild the reference after documentation edits;
`autogsdoc` may report missing implementations for existing empty subclass hooks.
