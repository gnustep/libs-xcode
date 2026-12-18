# Debugger bundles

External developers can use the [installed plugin SDK](SDK/README.md) for public
headers, build support, examples, and API documentation. No source checkout is
needed to build against an installed SDK.


Ycode's debugger backends are executable Foundation bundles. The application
owns process transport, toolbar controls, transcripts, source navigation, and
the variables outline. Backends translate generic actions into debugger commands
and interpret incoming bytes into session state, source locations, breakpoints,
and variables.

Ycode includes **GDB** (GDB/MI2) and **LLDB** (Debug Adapter Protocol).
Install `gdb` or `lldb-dap` on the debugger process's PATH. The user defaults
`DebuggerPath` and `LLDBDAPPath` override the respective executable paths.
Both bundles share saved source breakpoints, conditions, and watches.

## Discovery and selection

On first use, Ycode scans its `Debuggers` resource directory and then
`Ycode/Debuggers` under the system, local, and user Library directories returned
by Foundation. For example, a GNUstep user directory may be
`~/GNUstep/Library/Ycode/Debuggers`; macOS normally uses
`~/Library/Ycode/Debuggers`. Bundle names are sorted within each directory.
Later valid bundles with the same identifier override earlier registrations.
Use unique Objective-C class names even when overriding an identifier; loaded
classes cannot safely be replaced or unloaded.

Projects use GDB (`gdb`) when `.ycode.plist` is absent or `DebuggerBackend`
is missing or blank. This takes precedence over the registry's
`YCodeDebuggerBackend` user default. To opt into LLDB, put the following
entry in the project directory's `.ycode.plist` dictionary.

```xml
<key>DebuggerBackend</key>
<string>lldb</string>
```

Selection happens when a project's debugger session is first created. Reopen
the project after changing its selection, and restart Ycode after installing
bundles. An unknown selection fails with an error; it does not silently start a
different debugger. Each project gets its own backend instance.

## Backend contract, version 1

Implement the Foundation-only protocol in
[YCodeDebuggerBackend.h](YCodeDebuggerBackend.h). Set `NSPrincipalClass` to that
class in the platform's bundle information dictionary. Include a `Debugger.plist`
resource containing an integer `APIVersion` of **1** and a string `Identifier`.
The principal class must return the same API version and identifier from
`+debuggerAPIVersion` and `+debuggerIdentifier`, and a readable name from
`+debuggerDisplayName`.

The loader checks the manifest before loading executable code, then validates
metadata and all required instance selectors before registering the backend.
Executable bundles run inside Ycode; install only trusted code built for the
host platform and Objective-C runtime.

The protocol separates these responsibilities:

- **Launch:** return a command and an array of arguments for the target
  executable. Ycode starts it in the project directory using the configured
  environment. Argument boundaries are preserved; no shell command is built.
- **Startup:** Implement `debuggerDidLaunch` to send an initial request once
  the pipes are open. LLDB sends `initialize` here and waits for Go to send
  `launch`. GDB waits for its prompt and needs no startup callback.
- **Transport:** `receiveData:` receives arbitrary stdout byte chunks. Buffer
  incomplete messages in the backend. Send complete UTF-8 commands through
  `debuggerBackend:sendCommand:`; include required framing and terminators.
- **Actions:** `canPerformAction:` governs toolbar/menu availability;
  `performAction:` implements Run, Pause, Continue, Restart, Next, Step, Finish,
  Frame Up, Frame Down, and Stop. `consoleCommand:` handles user-entered backend
  commands. The host also terminates the task when stopping the session.
- **State:** report readiness, running state, and the stopped source location.
  Emit `debuggerBackendDidChange:` whenever visible state changes. The session
  facade republishes `YCodeDebuggerDidChangeNotification` with its own stable
  identity, so views never depend on a backend class.
- **Output:** send debugger transcripts and target output through separate
  delegate callbacks. Report stopped locations through the navigation callback.
- **Breakpoints:** implement file eligibility, toggling, enable/disable, and
  line/state queries. `setBreakpointStorageKey:` supplies the existing
  per-project defaults key. GDB continues to read older saved formats.
- **Variables:** return an object conforming to `YCodeDebuggerVariableSource`,
  or nil when unavailable. The source owns dictionary nodes with `name`,
  `value`, `type`, `numchild`, and `children` keys. `loadChildren:` may fetch
  children asynchronously, then notify a state change. `setEnabled:` controls
  whether the pane requests values.
- **Lifecycle:** `reset` clears transient protocol/frame state while retaining
  user breakpoints. Delegates are non-owning references. Use manual reference
  counting, and deliver callbacks on the main thread.

The GDB and LLDB implementations live under `DebuggerBundles/`. Both use Foundation alone.
The stable application facade is [YCodeDebugger.h](YCodeDebugger.h).

## Optional inspection API

Version 1 remains compatible. The informal `YCodeDebuggerInspection` category in
`YCodeDebuggerBackend.h` declares optional inspection selectors. Implement all of
`stackFrames`, `threads`, `breakpointDetails`, `watchExpressions`,
`setWatchExpressions:`, `selectFrame:`, `selectThread:`, and
`setCondition:forBreakpoint:` to enable these controls. `sessionDescription` is
independently optional and supplies a human-readable session state.

Return arrays of dictionaries: frames use `level`, `func`, `fullname` (or `file`),
and `line`; threads use `id`, `name`, `state`, and a `frame` dictionary;
breakpoints use `location`, `condition`, and `status`. Frame levels may be numeric
strings. Watches are expression strings; expose evaluated values as a Watches
group in the variable source. Notify the host after asynchronous replies, reject
obsolete replies after resume or frame changes, and avoid persisting a condition
rejected by the debugger. GDB stores conditions and watches under `.conditions`
and `.watches` suffixes of the existing breakpoint defaults key.

The optional transport callback `debuggerBackendInterruptInspection:` requests
an interrupt of an outstanding inspection while the inferior is stopped. Check
`respondsToSelector:` before using it. The facade forwards it to the optional
`debuggerInterruptInspection:` delegate callback; the application interrupts the
debugger task. This does not change the required version-1 protocol.

GDB queues variable reads one at a time. Execution and frame controls cancel
queued reads, interrupt outstanding inspection, and invalidate late replies.
Cleanup waits until a later refresh so it does not precede the user command.
Inspection resumes after the next stop, frame selection, or rejected command.

## Building and checking

`make -C Applications/ycode` builds both bundles and embeds them in the app.
`make -C Applications/ycode/Tests all` does the same for test resources. The
native Xcode project has a build phase that compiles native
bundles using `DebuggerBundles/build-macos.sh` and signs them when signing is
configured.

From the Ycode Tests directory, run `ycode_tests --check-debugger-bundles` in a
GUI session or virtual X display, with the local XCode framework on the library
search path. This checks bundle loading, API rejection, independent sessions,
backend-neutral actions, saved breakpoints, notifications, and variable queries.
`--check-target-toolbar` also exercises the asynchronous build/debug launch,
gutter interactions, and cleanup using a deterministic debugger process fixture.
