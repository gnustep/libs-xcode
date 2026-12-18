# Ycode plugin SDK

The SDK provides the public headers, build support, examples, and API reference
needed to build external language, editor, and debugger bundles. No Ycode source
checkout is needed by an installed SDK's consumers. There is no separate Ycode
library to link: the application supplies its classes when loading the bundle.

## Installation

A normal GNUstep `make install` for Ycode also installs its SDK. To install only
the SDK from a checkout:

```sh
make -C Applications/ycode install-sdk GNUSTEP_INSTALLATION_DOMAIN=USER
```

The selected GNUstep installation domain determines the paths:

| Location | Contents |
| --- | --- |
| Headers/Ycode | Public headers, including `YcodePlugin.h` |
| Library/Ycode/SDK | `ycode-plugin.make`, examples, public-header list, license, and this guide |
| Documentation/Ycode/SDK | This guide, language/editor/debugger guides, and HTML API reference under `API` |

These are GNUstep logical locations, not a fixed filesystem layout. For example,
`gnustep-config --variable=GNUSTEP_USER_HEADERS` reports the user header directory.
Use the corresponding `GNUSTEP_USER_LIBRARY` and `GNUSTEP_USER_DOC` variables for
the other locations, or LOCAL/SYSTEM for those domains. Installation supports
`DESTDIR` for packaging. `make uninstall-sdk` removes the SDK for the same domain;
normal Ycode uninstall also removes it. API generation requires `autogsdoc`.

## Building an external bundle

Copy an installed example to a writable directory outside the installation,
then run `make` there. The example makefiles discover the SDK in user, local,
and system Library directories. Override `YCODE_SDK` when needed:

```sh
make YCODE_SDK=/path/to/Library/Ycode/SDK
```

For a staged installation, also specify the staged header directory:

```sh
make YCODE_SDK=/stage/path/to/Library/Ycode/SDK \
     YCODE_SDK_HEADERS=/stage/path/to/Headers
```

Include `ycode-plugin.make` after GNUstep's `common.make` and before
`bundle.make`. Set the usual bundle name, principal class, sources, and resources.
The language example uses `BUNDLE_EXTENSION = .ycode-language`. All examples
use Objective-C 1 syntax and manual reference counting.

Import `<Ycode/YcodePlugin.h>` for all interfaces. Foundation-only plugins can
instead import `<Ycode/YCodeLanguage.h>` or `<Ycode/YCodeDebuggerBackend.h>` to
avoid an AppKit dependency. The public-header list is the supported SDK surface;
application/window controllers, registries in separate headers, and build-system
internals are not installed. `YCodeEditorDocument` exposes the current-document
notification so editor plugins do not need a controller header.

The SDK source version macros are `YCodePluginSDKVersionMajor`,
`YCodePluginSDKVersionMinor`, and `YCodePluginSDKVersion` (10000 for 1.0).
The language, editor, and debugger API versions remain independently checked by
their loaders. Use unique Objective-C class names and bundle identifiers.

## Examples and loading

- **Language** builds `SDKLanguage.ycode-language`. It recognizes `.sdk-source`,
  supplies Return indentation and formatting, and adds Uppercase Selection to
  Edit > Language Commands. Install it in Library/Ycode/Languages.
- **Editor** builds `SDKEditor.bundle`. It edits UTF-8 `.sdk-note` files with the
  host's save/modified handling. Install it in Library/Ycode/Editors. This is a
  minimal example: add external-change conflict detection and richer text-editor
  integration before using it as a production editor.
- **Debugger** builds `SDKDebugger.bundle`. It implements the required protocol
  as an inert skeleton and deliberately cannot launch a debugger or perform
  debugger actions. Install it in Library/Ycode/Debuggers only while developing
  an actual adapter; its identifier is `org.gnustep.ycode.sdk.debugger`.

Use Foundation's user Library directory for personal plugins; it may be
`~/GNUstep/Library` on GNUstep or `~/Library` on macOS. Restart Ycode after
installation. The SDK does not automatically install or enable its examples.
See the installed language, editor, and debugger guides for discovery precedence
and the full callback contracts. Native plugins execute inside the host process.

## Linking and compatibility

On ELF/GNUstep, bundles resolve host symbols at load time. GNUstep's application
and test-tool builds export the host symbols. Do not use `--no-undefined` for
editor bundles and do not compile copies of Ycode classes into a plugin.

On macOS, the GNUstep make helper enables `-undefined dynamic_lookup` for bundle
linking. For a native Cocoa build without GNUstep make, compile a Mach-O bundle
with Foundation/AppKit, manual reference counting, the installed header search
path, and `-bundle_loader /path/to/Ycode.app/Contents/MacOS/Ycode` (or
`-undefined dynamic_lookup`). Supply a normal `Contents/Info.plist` with
`CFBundleExecutable` and `NSPrincipalClass`, plus the required manifest in
`Contents/Resources`. Build against the native Ycode executable, not a GNUstep
runtime binary. The examples' GNUstep makefiles generate GNUstep bundle metadata.

On Windows, native plugins that reference host classes need the import library
for the matching Ycode executable. Set `YCODE_USES_HOST_CLASSES = yes` and pass
that library through `YCODE_HOST_LIBS`; the helper reports an error if it is
missing. This SDK does not generate a Windows executable import library.
Foundation-only providers do not need host-class linkage. Windows/macOS binaries
must be built and load-tested on their respective hosts.

A protocol API version is not a general ABI guarantee. Match the host architecture,
Objective-C runtime, and GNUstep/AppKit ABI. In particular, editor subclasses
inherit host instance layout on legacy runtimes: rebuild them using the SDK
shipped with the installed Ycode version. SDK installation does not promise
cross-version binary compatibility.

## Verification

From a source checkout, run:

```sh
make -C Applications/ycode check-sdk
```

This stages the SDK into a temporary installation, copies its examples into a
separate temporary workspace, builds them using only staged public headers,
and loads them through Ycode's real registries in its test host. It exercises
language callbacks, host editor subclass resolution and saving, and debugger
registration. It also verifies the installed HTML reference and staged uninstall.
The check requires GNUstep GUI, `autogsdoc`, Python 3, and a GUI session (or a
virtual X display). It does not install anything into a system or user prefix.
