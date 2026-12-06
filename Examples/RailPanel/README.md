# RailPanel v0.1

A small GNUstep Base/AppKit dispatch-board simulation. Two trains approach a
single-track meet; the eastbound must take the passing siding to let the
westbound through. No real equipment, live data, networking, or extra libraries.

## Build and run

Requires the ordinary GNUstep development environment: Objective-C compiler,
Base, GUI with a working backend, and GNUstep make.

```sh
cd /home/heron/Development/gnustep/RailPanel
# If the GNUstep environment is not already loaded, use Bash and run:
. "$(gnustep-config --variable=GNUSTEP_MAKEFILES)/GNUstep.sh"
make
openapp ./RailPanel.app
make check   # Foundation-only tests; no window/display needed
```

In Ycode, choose **File > Open Project...** and select this directory's
**GNUmakefile**. Keep **Target: Automatic**, **Architecture: Native**.
Choose **Project > Build**, then **Project > Run** (toolbar equivalents work).
Use **Project > Stop** before rebuilding a running app.

The project follows libs-xcode's `Documentation/Ycode-Quickstart.md`
("First App in Ycode"), `Examples/FirstApp/GNUmakefile` and `.ycode.plist`,
and `Applications/ycode/Resources/Templates/Application` controller conventions.
The interface is constructed in code because the board is a custom NSView;
there is no Gorm resource to edit. The app uses Objective-C 1.0 and manual
reference counting, with debug symbols enabled. libs-xcode is not a dependency.

## Exact demo clicks

1. Launch and leave the turnout alone for three seconds. Cyan **E →** and
   coral **← W** stop at the approaches. The status says **Eastbound waits:
   select the siding to clear a path for Westbound.** They keep waiting.
2. Click the gold circle on the **left junction**, immediately above
   **CLICK TURNOUT**, once. **ROUTE: SIDING** appears and the upper route
   turns gold. Eastbound enters the siding; Westbound crosses the main.
   Eastbound waits in the siding until Westbound clears its exit path.
3. Wait about 17 seconds after that click. Both trains arrive at their opposite
   stations and the status reads **Meet complete**.
4. Click **Reset**. The route returns to MAIN, both trains return to their
   original stations, and time resumes from zero. After three seconds the
   original waiting scenario returns.
5. Click **Pause** to freeze the board; click **Resume** to continue.

To see the turnout lock: from the waiting state click the turnout, then within
one second click **Pause**, then click the turnout again. The status says
**Route change rejected — a train occupies a turnout.** The gold route stays
on SIDING. Click **Resume** to finish the meet. Reset also works while paused.

## Model and scope

`RPSimulation` imports only Foundation. `step` advances exactly 0.1 simulated
seconds, independent of the window; the GUI requests one step per timer callback.
A delayed callback slows the simulation rather than skipping safety decisions.
Each block takes 20 steps to traverse and a transition occurs on the next step.
The model owns block occupancy, route admission, pause and deterministic reset.
`RPBoardView` only renders positions and forwards turnout clicks.

This is a deliberately small dispatch interlock, not a railway physics model.
Trains occupy whole blocks (the icons are schematic). Eastbound is held at the
west approach until SIDING is selected. Westbound is held until Eastbound is
inside the siding. Eastbound leaves only after Westbound clears the main and
west turnout. Every transition checks exclusive ownership of its next block.
The west entry selection controls admission; an admitted route remains committed.
Exit switches and Westbound's main route are automatic. Changing the selection
after admission affects the indicator, not the route already committed to a train.
Any occupied turnout locks the selector, including the automatic east turnout.

`Tests/main.m` checks indefinite waiting, a successful meet after waiting,
occupied-turnout rejection, paused progress, reset/replay equivalence against a
fresh model, and exclusive occupancy during repeated route clicks.

## Verification and Ycode workflow notes

Terminal GNUstep app build (Clang) and `make check` passed. A GCC build was
also attempted, but the installed GNUstep configuration supplies Clang-only
`-fobjc-runtime=gnustep-2.2` and `-fblocks` options, so GCC could not compile.
A GCC-compatible GNUstep environment is needed to verify that variant. Sources were formatted with
clang-format 19 and the repository formatter's GNUstep spacing/token checks,
without running its repository-wide mutation pass.

Live Ycode verification used an isolated Xvfb GNUstep display: project opened,
Build reported success, Run launched the GUI, and waiting, siding selection,
pause and occupied-turnout rejection were observed. A subsequent direct GUI
launch on Xvfb verified both arrivals, the completion message, and Reset
returning to the original MAIN-route waiting state.

Workflow friction: the installed Window Maker could not start because it looks
for an unavailable `libgnustep-base.so.1.31`. Verification therefore used explicit
X11 window focus without a window manager. Ycode emitted work-area and a
negative-view-width warning; the project still opened, built and ran. No IDE or
libs-xcode changes were made. Debugger/Gorm workflows are not part of this check.
