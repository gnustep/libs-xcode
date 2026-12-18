# GSWeb application (WebObjects compatibility)

Run in Ycode builds and starts the server, then opens its URL in a browser.
Ycode uses the OS default browser. In Preferences > Run, turn off
"Use OS default browser for GSWeb" to prefer a registered GNUstep browser
with the OS default as fallback.
The development server listens on `127.0.0.1:9001`. Stop it with Ycode's Stop
command before starting another application on the same port.

This project requires GNUstep Base, GNUstep make with `gswapp.make`, and the
installed WebObjects and WOExtensions compatibility frameworks from libs-gsweb. Build from a shell with
`make`; no installation of the generated application is required.

`Main.m` implements the initial page. `Main.wo/Main.html` is its HTML template,
`Main.wod` binds dynamic elements to Objective-C methods, and `Main.woo`
provides component metadata. The generated application Info.plist contains the
server defaults; change `WOPort` there to use another port. Run `make clean`
and rebuild after changing those defaults.

`.ycode.plist` selects the generated `.gswa` bundle for Run and Debug. These
settings and the GNUmakefile use relative paths so the project can be moved.

This is GSWeb's WebObjects compatibility mode, not Apple's WebObjects runtime.
It uses WO classes, WOApplicationMain(), and Auxiliary/gsweb_wo.make. GNUstep
make still produces a .gswa bundle; use the URL printed by the running server.
