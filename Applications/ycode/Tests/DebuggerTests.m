/*
   Project: Ycode

   Copyright (C) 2025 Free Software Foundation

   Author: Gregory Casamento

   Created: 2025-01-15

   This application is free software; you can redistribute it and/or
   modify it under the terms of the GNU General Public
   License as published by the Free Software Foundation; either
   version 3 of the License, or (at your option) any later version.

   This application is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   General Public License for more details.

   You should have received a copy of the GNU General Public
   License along with this application; if not, see
   <https://www.gnu.org/licenses/>.
*/

#import "TestSupport.h"

void
waitForBuild (YCodeBuildSystem *build, BOOL running)
{
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 10];
  while ([deadline timeIntervalSinceNow] > 0 && [build isBusy])
    {
      if (running && [build isRunning] &&
          [[build buildOutput] rangeOfString: @"application output"].location
              != NSNotFound
          && [[build buildErrors] rangeOfString: @"application-output"].location
                 != NSNotFound)
        break;
      [[NSRunLoop currentRunLoop]
          runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }
}

void
writeExecutable (NSString *path, NSString *contents)
{
  [contents writeToFile: path
             atomically: YES
               encoding: NSUTF8StringEncoding
                  error: NULL];
  [[NSFileManager defaultManager]
      setAttributes: [NSDictionary
                        dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                      forKey: NSFilePosixPermissions]
       ofItemAtPath: path
              error: NULL];
}

@interface YCodeDebuggerProbe : NSObject <YCodeDebuggerDelegate>
{
@public
  NSMutableString *commands;
  NSUInteger inspectionInterrupts;
  NSMutableString *output;
  NSString *file;
  NSUInteger line;
}

@end
@implementation YCodeDebuggerProbe
- (id) init
{
  if ((self = [super init]))
    {
      commands = [NSMutableString new];
      output = [NSMutableString new];
    }
  return self;
}

- (void) dealloc
{
  [commands release];
  [output release];
  [file release];
  [super dealloc];
}

- (void) debuggerInterruptInspection: (YCodeDebugger *)debugger
{
  inspectionInterrupts++;
  [commands appendString: @"<interrupt inspection>\n"];
}

- (void) debugger: (YCodeDebugger *)debugger sendCommand: (NSString *)command
{
  [commands appendString: command];
}

- (void) debugger: (YCodeDebugger *)debugger output: (NSString *)text
{
  [output appendString: text];
}

- (void) debugger: (YCodeDebugger *)debugger
    stoppedAtFile: (NSString *)path
             line: (NSUInteger)number
{
  ASSIGN (file, path);
  line = number;
}

@end

@interface YCodeDebuggerChangeProbe : NSObject
{
@public
  id sender;
  NSUInteger count;
}

- (void) changed: (NSNotification *)notification;
@end
@implementation YCodeDebuggerChangeProbe
- (void) changed: (NSNotification *)notification
{
  sender = [notification object];
  count++;
}

@end

static NSData *
dapMessage (NSString *json)
{
  NSData *body = [json dataUsingEncoding: NSUTF8StringEncoding];
  NSString *header = [NSString stringWithFormat: @"Content-Length: %lu\r\n\r\n",
                                                (unsigned long)[body length]];
  NSMutableData *message = [NSMutableData
      dataWithData: [header dataUsingEncoding: NSASCIIStringEncoding]];
  [message appendData: body];
  return message;
}

static void
testLLDB (void)
{
  YCodeDebugger *debugger =
      [[YCodeDebugger alloc] initWithBackendIdentifier: @"lldb"];
  YCodeDebuggerProbe *probe = [YCodeDebuggerProbe new];
  [debugger setDelegate: probe];
  [debugger setSourceDirectory: @"/tmp/source tree"];
  [debugger launchArgumentsForExecutable: @"/tmp/Product With Spaces"];
  [debugger toggleBreakpointAtFile: @"Main.m" line: 7];
  [debugger toggleBreakpointAtFile: @"Main.m" line: 9];
  [debugger toggleBreakpointEnabledAtFile: @"Main.m" line: 9];
  [debugger setCondition: @"i > 2" forBreakpoint: @"/tmp/source tree/Main.m:7"];
  [debugger debuggerDidLaunch];
  testAssert ([[debugger displayName] isEqual: @"LLDB"] &&
                  [debugger supportsInspection] &&
                  [probe->commands hasPrefix: @"Content-Length: "] &&
                  [probe->commands containsString: @"initialize"]
                  && ![debugger isReady],
              @"LLDB initiates the DAP handshake before enabling Go");
  NSData *reply = dapMessage (
      @"{\"type\":\"response\",\"request_seq\":1,\"success\":true,\"body\":{\"supportsRestartRequest\":true}}");
  [debugger receiveData: [reply subdataWithRange: NSMakeRange (0, 10)]];
  testAssert (![debugger isReady], @"LLDB waits for a complete header");
  [debugger receiveData: [reply subdataWithRange: NSMakeRange (10, [reply length]
                                                                     - 10)]];
  testAssert ([debugger canPerformAction: YCodeDebuggerRun],
              @"LLDB waits for Go after initialize");
  [debugger performAction: YCodeDebuggerRun];
  testAssert ([probe->commands containsString: @"Product With Spaces"],
              @"LLDB launches the executable as a single JSON value");
  [probe->commands setString: @""];
  [debugger receiveData: dapMessage (@"{\"event\":\"initialized\"}")];
  NSRange separator = [probe->commands rangeOfString: @"\r\n\r\n"];
  NSRange second = [probe->commands rangeOfString: @"Content-Length:"
                                          options: NSBackwardsSearch];
  NSDictionary *request = nil;
  if (separator.location != NSNotFound && second.location != NSNotFound
      && second.location > NSMaxRange (separator))
    {
      NSString *json = [probe->commands
          substringWithRange: NSMakeRange (NSMaxRange (separator),
                                          second.location
                                              - NSMaxRange (separator))];
      request = [NSJSONSerialization
          JSONObjectWithData: [json dataUsingEncoding: NSUTF8StringEncoding]
                     options: 0
                       error: NULL];
    }
  NSArray *points =
      [[request objectForKey: @"arguments"] objectForKey: @"breakpoints"];
  testAssert (
      [[request objectForKey: @"command"] isEqual: @"setBreakpoints"] &&
          [points count] == 1 &&
          [[[points lastObject] objectForKey: @"condition"] isEqual: @"i > 2"] &&
          [probe->commands containsString: @"configurationDone"] &&
          [debugger canPerformAction: YCodeDebuggerPause],
      @"LLDB configures only enabled breakpoints with conditions before running");
  NSMutableData *events = [NSMutableData
      dataWithData:
          dapMessage (
              @"{\"event\":\"output\",\"body\":{\"output\":\"héllo\"}}")];
  [events
      appendData:
          dapMessage (
              @"{\"event\":\"stopped\",\"body\":{\"threadId\":42,\"reason\":\"breakpoint\"}}")];
  [debugger receiveData: events];
  testAssert (
      [probe->output containsString: @"héllo"] &&
          [probe->commands containsString: @"stackTrace"]
          && ![debugger isRunning],
      @"LLDB consumes multiple UTF-8 messages and requests the stopped stack");
  [[debugger variables] setEnabled: YES];
  [debugger
      receiveData:
          dapMessage (
              @"{\"request_seq\":6,\"success\":true,\"body\":{\"stackFrames\":[{\"id\":12,\"name\":\"main\",\"line\":7,\"source\":{\"path\":\"Main.m\"}}]}}")];
  testAssert ([probe->file isEqual: @"/tmp/source tree/Main.m"]
                  && probe->line == 7 &&
                  [probe->commands containsString: @"scopes"],
              @"LLDB navigates to the selected frame and requests variables");
  [debugger performAction: YCodeDebuggerNext];
  [debugger
      receiveData:
          dapMessage (
              @"{\"request_seq\":7,\"success\":true,\"body\":{\"scopes\":[{\"name\":\"Locals\",\"variablesReference\":1}]}}")];
  testAssert ([debugger isRunning] && ![debugger executionLine]
                  && ![[[debugger variables] groups] count],
              @"Resuming discards late LLDB inspection responses");
  [debugger reset];
  testAssert (![debugger isReady] &&
                  [debugger breakpointStateAtFile: @"Main.m" line: 9]
                      == YCodeBreakpointInactive,
              @"LLDB reset retains disabled breakpoints");
  [debugger setDelegate: nil];
  [debugger release];
  [probe release];
}

static void
testProjectDebuggerSelection (NSString *directory)
{
  NSString *root =
      [directory stringByAppendingPathComponent: @"DebuggerSelection"];
  [[NSFileManager defaultManager] createDirectoryAtPath: root
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSString *path = [root stringByAppendingPathComponent: @".ycode.plist"];
  YCodeProject *project = [YCodeProject new];
  [project
      setProjectPath: [root stringByAppendingPathComponent: @"Test.xcodeproj"]];
  YCodeBuildSystem *build = [[YCodeBuildSystem alloc] initWithProject: project];
  testAssert ([[[build debugger] backendIdentifier] isEqual: @"gdb"],
              @"Missing .ycode.plist selects GDB despite a user default");
  [build release];
  [[NSDictionary dictionary] writeToFile: path atomically: YES];
  build = [[YCodeBuildSystem alloc] initWithProject: project];
  testAssert ([[[build debugger] backendIdentifier] isEqual: @"gdb"],
              @"Missing DebuggerBackend selects GDB");
  [build release];
  [[NSDictionary dictionaryWithObject: @"lldb"
                               forKey: @"DebuggerBackend"] writeToFile: path
                                                           atomically: YES];
  build = [[YCodeBuildSystem alloc] initWithProject: project];
  testAssert ([[[build debugger] backendIdentifier] isEqual: @"lldb"],
              @"Project can opt into LLDB");
  [build release];
  [project release];
  [[NSFileManager defaultManager] removeItemAtPath: root error: NULL];
}

void
testDebuggerBundles (NSString *directory)
{
  testLLDB ();
  NSString *resources = [[NSBundle mainBundle] pathForResource: @"Debuggers"
                                                        ofType: nil];
  testAssert ([resources length] > 0,
              @"Debugger bundles are packaged as application resources");
  if (!resources)
    return;
  YCodeDebuggerRegistry *registry = [[YCodeDebuggerRegistry alloc]
      initWithSearchPaths: [NSArray arrayWithObject: resources]];
  testAssert ([[registry backendIdentifiers] containsObject: @"gdb"],
              @"Discover GDB by loading its executable bundle");
  id<YCodeDebuggerBackend> backend =
      [registry newBackendWithIdentifier: @"gdb"];
  testAssert (
      backend != nil &&
          [[NSBundle bundleForClass: [backend class]] bundlePath] != nil &&
          [[[NSBundle bundleForClass: [backend class]] bundlePath]
              hasSuffix: @"GDB.bundle"],
      @"GDB implementation lives in the bundle rather than the application executable");
  YCodeDebugger *first = [[YCodeDebugger alloc] initWithBackend: backend];
  [backend release];
  YCodeDebugger *second =
      [[YCodeDebugger alloc] initWithBackendIdentifier: @"gdb"];
  testAssert ([[first displayName] isEqual: @"GDB"] &&
                  [[first backendIdentifier] isEqual: @"gdb"],
              @"Facade exposes selected backend metadata");
  [first setSourceDirectory: @"/tmp/debugger-bundle-one"];
  [second setSourceDirectory: @"/tmp/debugger-bundle-two"];
  [first toggleBreakpointAtFile: @"Example.m" line: 8];
  testAssert (
      [first breakpointStateAtFile: @"Example.m" line: 8]
              == YCodeBreakpointEnabled
          && [second breakpointStateAtFile: @"Example.m" line: 8]
                 == YCodeBreakpointNone,
      @"Separate projects retain independent backend breakpoint state");
  testAssert ([first canSetBreakpointAtFile: @"Example.m"]
                  && ![first canSetBreakpointAtFile: @"Example.h"],
              @"Breakpoint eligibility comes from selected backend");
  NSString *executable = @"/tmp/Product With Spaces.app/Product With Spaces";
  testAssert (
      [[[first launchArgumentsForExecutable: executable] lastObject]
          isEqual: executable],
      @"Backend launch arguments preserve executable paths without shell splitting");
  YCodeDebuggerProbe *probe = [YCodeDebuggerProbe new];
  YCodeDebuggerChangeProbe *changes = [YCodeDebuggerChangeProbe new];
  [[NSNotificationCenter defaultCenter]
      addObserver: changes
         selector: @selector (changed:)
             name: YCodeDebuggerDidChangeNotification
           object: first];
  [first setDelegate: probe];
  testAssert (![first canPerformAction: YCodeDebuggerRun],
              @"Run is disabled until the backend is ready");
  [first receiveData: [@"(gdb) \n" dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [first isReady] && ![second isReady] && changes->sender == first
          && changes->count > 0,
      @"Backend events preserve facade notification identity and session isolation");
  [probe->commands setString: @""];
  [first performAction: YCodeDebuggerNext];
  [first performAction: YCodeDebuggerFrameUp];
  testAssert (
      [probe->commands rangeOfString: @"-exec-next\n"].location != NSNotFound &&
          [probe->commands rangeOfString: @"-interpreter-exec console \"up\"\n"]
                  .location
              != NSNotFound,
      @"Generic step and frame actions are translated inside the GDB backend");
  [first receiveData: [@"*running,thread-id=\"all\"\n"
                         dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([first canPerformAction: YCodeDebuggerPause]
                  && ![first canPerformAction: YCodeDebuggerNext],
              @"Backend capabilities reflect running state");
  [first performAction: YCodeDebuggerPause];
  testAssert (
      [probe->commands rangeOfString: @"-exec-interrupt --all\n"].location
          != NSNotFound,
      @"Generic pause reaches backend transport");
  [first reset];
  testAssert (![first isReady] && ![first isRunning] &&
                  [first breakpointStateAtFile: @"Example.m" line: 8]
                      == YCodeBreakpointEnabled,
              @"Reset clears session state and preserves source breakpoints");
  [[NSNotificationCenter defaultCenter] removeObserver: changes];
  [first setDelegate: nil];
  [first release];
  [second release];
  [probe release];
  [changes release];
  testAssert (
      [registry newBackendWithIdentifier: @"missing-backend"] == nil,
      @"Missing explicit backend does not silently launch a different debugger");
  id saved = [[[NSUserDefaults standardUserDefaults]
      objectForKey: @"YCodeDebuggerBackend"] retain];
  [[NSUserDefaults standardUserDefaults] setObject: @"missing-backend"
                                            forKey: @"YCodeDebuggerBackend"];
  testProjectDebuggerSelection (directory);
  YCodeDebugger *missing = [YCodeDebugger new];
  testAssert (missing == nil,
              @"Unavailable default backend fails session creation safely");
  [missing release];
  if (saved)
    [[NSUserDefaults standardUserDefaults] setObject: saved
                                              forKey: @"YCodeDebuggerBackend"];
  else
    [[NSUserDefaults standardUserDefaults]
        removeObjectForKey: @"YCodeDebuggerBackend"];
  [saved release];

  NSString *bad = [directory stringByAppendingPathComponent: @"Invalid.bundle"];
  [[NSFileManager defaultManager] createDirectoryAtPath: directory
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  NSError *error = nil;
  BOOL copied = [[NSFileManager defaultManager]
      copyItemAtPath: [resources stringByAppendingPathComponent: @"GDB.bundle"]
              toPath: bad
               error: &error];
  testAssert (copied, @"Prepare incompatible debugger bundle fixture");
  if (copied)
    {
      NSString *manifest =
          [[NSBundle bundleWithPath: bad] pathForResource: @"Debugger"
                                                  ofType: @"plist"];
      NSMutableDictionary *info =
          [NSMutableDictionary dictionaryWithContentsOfFile: manifest];
      [info setObject: [NSNumber numberWithInt: 99] forKey: @"APIVersion"];
      [[NSPropertyListSerialization
          dataWithPropertyList: info
                        format: NSPropertyListXMLFormat_v1_0
                       options: 0
                         error: NULL] writeToFile: manifest atomically: YES];
      testAssert (
          ![registry loadBundleAtPath: bad] &&
              [[registry backendIdentifiers] containsObject: @"gdb"],
          @"Reject incompatible debugger API before loading code, preserving working registrations");
    }
  [registry release];
}

static NSString *
variableRequestToken (YCodeDebuggerProbe *probe, NSString *fragment)
{
  NSEnumerator *lines = [[probe->commands componentsSeparatedByString: @"\n"]
      reverseObjectEnumerator];
  NSString *line;
  while ((line = [lines nextObject]) != nil)
    {
      if ([line rangeOfString: fragment].location == NSNotFound)
        continue;
      NSRange dash = [line rangeOfString: @"-"];
      if (dash.location != NSNotFound)
        return [line substringToIndex: dash.location];
    }
  testAssert (
      NO, [@"Missing variable request: " stringByAppendingString: fragment]);
  return @"0";
}
static void
variableReply (YCodeDebugger *debugger, YCodeDebuggerProbe *probe,
               NSString *command, NSString *fields)
{
  NSString *reply = [NSString
      stringWithFormat: @"%@^done%@\n", variableRequestToken (probe, command),
                       fields];
  [debugger receiveData: [reply dataUsingEncoding: NSUTF8StringEncoding]];
}
void
testDebuggerInspection (void)
{
  YCodeDebugger *debugger = [YCodeDebugger new];
  YCodeDebuggerProbe *probe = [YCodeDebuggerProbe new];
  [debugger setDelegate: probe];
  NSString *storage = [[NSProcessInfo processInfo] globallyUniqueString];
  [debugger setBreakpointStorageKey: storage];
  [debugger toggleBreakpointAtFile: @"/tmp/Inspection.m" line: 4];
  [debugger setCondition: @"counter > 2" forBreakpoint: @"/tmp/Inspection.m:4"];
  [debugger setWatchExpressions: [NSArray arrayWithObject: @"counter + 1"]];
  testAssert ([debugger supportsInspection] &&
                  [[debugger sessionDescription] isEqual: @"Starting debugger"],
              @"Inspection is optional and reports debugger initialization");
  [debugger receiveData: [@"(gdb)\n" dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([probe->commands rangeOfString: @"-c \"counter > 2\""].location
                  != NSNotFound,
              @"Saved conditions are included in breakpoint insertion");
  [debugger
      receiveData:
          [@"^done,bkpt={number=\"1\",original-location=\"/tmp/Inspection.m:4\",addr=\"<PENDING>\",pending=\"/tmp/Inspection.m:4\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([[[[debugger breakpointDetails] objectAtIndex: 0]
                  objectForKey: @"status"] isEqual: @"Pending"],
              @"Accepted unresolved breakpoints are visibly pending");
  [debugger
      receiveData:
          [@"=breakpoint-modified,bkpt={number=\"1\",fullname=\"/tmp/Inspection.m\",line=\"4\",addr=\"0x1234\"}\n*stopped,reason=\"breakpoint-hit\",thread-id=\"1\",frame={level=\"0\",func=\"main\",fullname=\"/tmp/Inspection.m\",line=\"4\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([[[[debugger breakpointDetails] objectAtIndex: 0]
                  objectForKey: @"status"] isEqual: @"Resolved"],
              @"Library loading resolves pending breakpoint state");
  variableReply (
      debugger, probe, @"-stack-list-frames",
      @",stack=[frame={level=\"0\",func=\"main\",fullname=\"/tmp/Inspection.m\",line=\"4\"},frame={level=\"1\",func=\"caller\",fullname=\"/tmp/Inspection.m\",line=\"8\"}]");
  variableReply (
      debugger, probe, @"-thread-info",
      @",threads=[{id=\"1\",state=\"stopped\",frame={func=\"main\"}},{id=\"2\",state=\"stopped\",frame={func=\"worker\"}}]");
  testAssert ([[debugger stackFrames] count] == 2 &&
                  [[debugger threads] count] == 2,
              @"Stopped sessions expose stack frames and threads");
  NSScrollView *transcript =
      [[NSScrollView alloc] initWithFrame: NSMakeRect (0, 0, 800, 320)];
  YCodeVariablesView *view =
      [[YCodeVariablesView alloc] initWithFrame: [transcript frame]
                                     transcript: transcript];
  [view setDebugger: debugger];
  NSPopUpButton *mode = [view valueForKey: @"_inspectionMode"];
  [mode selectItemAtIndex: 1];
  [mode sendAction: [mode action] to: [mode target]];
  NSOutlineView *outline = [view valueForKey: @"_outline"];
  testAssert ([outline numberOfRows] == 2,
              @"Stack selector displays backend frames");
  NSString *inspectionImage = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_TEST_INSPECTION_IMAGE"];
  if ([inspectionImage length])
    {
      NSWindow *host =
          [[NSWindow alloc] initWithContentRect: NSMakeRect (100, 100, 900, 360)
                                      styleMask: NSTitledWindowMask
                                        backing: NSBackingStoreBuffered
                                          defer: NO];
      [host setReleasedWhenClosed: NO];
      [host setContentView: view];
      [host makeKeyAndOrderFront: nil];
      [host display];
      NSBitmapImageRep *bitmap =
          [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
      [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: inspectionImage
           atomically: YES];
      [host setContentView: [[[NSView alloc]
                               initWithFrame: NSMakeRect (0, 0, 100, 100)]
                               autorelease]];
      [host close];
      [host release];
    }
  [outline selectRowIndexes: [NSIndexSet indexSetWithIndex: 1]
       byExtendingSelection: NO];
  [outline sendAction: [outline doubleAction] to: [outline target]];
  testAssert ([probe->commands rangeOfString: @"-stack-select-frame 1"].location
                  != NSNotFound,
              @"Activating a stack row selects that frame");
  variableReply (debugger, probe, @"-stack-select-frame", @"");
  [debugger
      receiveData:
          [@"^done,frame={level=\"1\",func=\"caller\",fullname=\"/tmp/Inspection.m\",line=\"8\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([debugger executionLine] == 8,
              @"Selected frame updates source navigation");
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/Inspection.m\",line=\"8\"}");
  variableReply (debugger, probe, @"\"counter + 1\"",
                 @",numchild=\"0\",value=\"4\",type=\"int\"");
  NSDictionary *watchGroup = [[[debugger variables] groups] objectAtIndex: 0];
  testAssert ([[watchGroup objectForKey: @"name"] isEqual: @"Watches"] &&
                  [[[[watchGroup objectForKey: @"children"] objectAtIndex: 0]
                      objectForKey: @"value"] isEqual: @"4"],
              @"Watch expressions evaluate in the selected frame");
  [debugger selectThread: @"2"];
  variableReply (debugger, probe, @"-thread-select", @"");
  testAssert ([probe->commands rangeOfString: @"-thread-select 2"].location
                  != NSNotFound,
              @"Thread selection uses a structured debugger command");
  [debugger setCondition: @"bad expression"
           forBreakpoint: @"/tmp/Inspection.m:4"];
  NSString *error = [NSString
      stringWithFormat: @"%@^error,msg=\"Invalid condition\"\n",
                       variableRequestToken (probe, @"-break-condition")];
  [debugger receiveData: [error dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([[[[debugger breakpointDetails] objectAtIndex: 0]
                  objectForKey: @"condition"] isEqual: @"counter > 2"],
              @"Rejected conditions do not replace the saved condition");
  [debugger setCondition: @"counter == 3" forBreakpoint: @"/tmp/Inspection.m:4"];
  variableReply (debugger, probe, @"-break-condition", @"");
  testAssert ([[[[debugger breakpointDetails] objectAtIndex: 0]
                  objectForKey: @"condition"] isEqual: @"counter == 3"],
              @"Accepted conditions are applied and saved");
  NSString *stale = [NSString
      stringWithFormat: @"%@^done,stack=[frame={level=\"0\",func=\"stale\"}]\n",
                       variableRequestToken (probe, @"-stack-list-frames")];
  [debugger receiveData: [@"*running,thread-id=\"all\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  [debugger receiveData: [stale dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([[debugger stackFrames] count] == 0 &&
                  [[debugger threads] count] == 0,
              @"Late stack responses cannot repopulate running-session views");
  [debugger receiveData: [@"*stopped,reason=\"exited-normally\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [[debugger sessionDescription] rangeOfString: @"Program exited"].location
          != NSNotFound,
      @"Inferior exit is distinct from an ordinary stopped frame");
  [debugger
      receiveData:
          [@"*stopped,reason=\"breakpoint-hit\",frame={level=\"0\",func=\"library_call\",addr=\"0x1234\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-list-frames",
                 @",stack=[frame={level=\"0\",func=\"library_call\"}]");
  testAssert ([[debugger sessionDescription] isEqual: @"Stopped"] &&
                  [[debugger stackFrames] count] == 1 &&
                  [debugger executionLine] == 0,
              @"Stops without source information still expose the call stack");
  YCodeDebugger *restored = [YCodeDebugger new];
  [restored setBreakpointStorageKey: storage];
  testAssert ([[restored watchExpressions] containsObject: @"counter + 1"] &&
                  [[[[restored breakpointDetails] objectAtIndex: 0]
                      objectForKey: @"condition"] isEqual: @"counter == 3"],
              @"Watches and conditions survive a new project session");
  [restored release];
  [view setDebugger: nil];
  [view release];
  [transcript release];
  [debugger setDelegate: nil];
  [debugger release];
  [probe release];
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  [defaults removeObjectForKey: storage];
  [defaults
      removeObjectForKey: [storage stringByAppendingString: @".conditions"]];
  [defaults removeObjectForKey: [storage stringByAppendingString: @".watches"]];
}

static void
testDebuggerVariableCancellation (void)
{
  NSArray *commands = [NSArray
      arrayWithObjects: @"-exec-run", @"-exec-interrupt", @"-exec-continue",
                       @"-exec-run", @"-exec-next", @"-exec-step",
                       @"-exec-finish", @"console \"up\"", @"console \"down\"",
                       @"-gdb-exit", @"console \"print 1\"",
                       @"-stack-select-frame", @"-thread-select", nil];
  NSUInteger action;
  for (action = 0; action < [commands count]; action++)
    {
      if (action == YCodeDebuggerPause)
        continue;
      YCodeDebugger *debugger = [YCodeDebugger new];
      YCodeDebuggerProbe *probe = [YCodeDebuggerProbe new];
      [debugger setDelegate: probe];
      id<YCodeDebuggerVariableSource> variables = [debugger variables];
      [variables setEnabled: YES];
      [debugger receiveData: [@"(gdb)\n*stopped,reason=\"breakpoint-hit\"\n"
                                dataUsingEncoding: NSUTF8StringEncoding]];
      variableReply (debugger, probe, @"-stack-info-frame",
                     @",frame={fullname=\"/tmp/cancel.c\",line=\"1\"}");
      variableReply (
          debugger, probe, @"-stack-list-variables",
          @",variables=[{name=\"first\"},{name=\"second\"},{name=\"third\"}]");
      testAssert (
          [probe->commands rangeOfString: @"\"first\""].location != NSNotFound
              && [probe->commands rangeOfString: @"\"second\""].location
                     == NSNotFound
              && [probe->commands rangeOfString: @"-symbol-info-variables"]
                         .location
                     == NSNotFound,
          @"Only one value read is sent; remaining values and globals stay cancellable");
      NSString *lateToken = [variableRequestToken (probe, @"\"first\"") copy];
      [debugger performAction: YCodeDebuggerPause];
      testAssert (
          probe->inspectionInterrupts == 0,
          @"Unavailable debugger actions do not cancel variable reads");
      [probe->commands setString: @""];
      if (action <= YCodeDebuggerStop)
        [debugger performAction: action];
      else if (action == 10)
        [debugger consoleCommand: @"print 1"];
      else if (action == 11)
        [debugger selectFrame: 1];
      else
        [debugger selectThread: @"2"];
      NSString *command = [commands objectAtIndex: action];
      testAssert (
          probe->inspectionInterrupts == 1 &&
              [probe->commands hasPrefix: @"<interrupt inspection>\n"] &&
              [probe->commands rangeOfString: command].location != NSNotFound &&
              [probe->commands rangeOfString: @"-var-"].location == NSNotFound,
          @"Debugger controls interrupt inspection and bypass queued lookups and cleanup");
      NSString *controlToken = [variableRequestToken (probe, command) copy];
      [probe->commands setString: @""];
      [debugger
          receiveData:
              [[NSString
                  stringWithFormat:
                      @"%@^done,value=\"42\",type=\"int\",numchild=\"0\"\n^done\n",
                      lateToken] dataUsingEncoding: NSUTF8StringEncoding]];
      testAssert (
          [probe->commands length] == 0,
          @"Late value replies and unrelated completions cannot restart cancelled lookups");
      if (action == YCodeDebuggerNext)
        {
          [debugger
              receiveData:
                  [@"*stopped,reason=\"signal-received\",signal-name=\"SIGINT\"\n"
                      dataUsingEncoding: NSUTF8StringEncoding]];
          testAssert (
              [probe->commands length] == 0,
              @"Interrupting inspection neither exits GDB nor restarts reads ahead of the step");
        }
      if (action == YCodeDebuggerNext)
        {
          [debugger
              receiveData: [[NSString
                              stringWithFormat:
                                  @"%@^running\n*running,thread-id=\"all\"\n",
                                  controlToken]
                              dataUsingEncoding: NSUTF8StringEncoding]];
          testAssert (
              [probe->commands length] == 0,
              @"Acknowledging a step does not restart reads while the inferior runs");
          [debugger receiveData: [@"*stopped,reason=\"end-stepping-range\"\n"
                                    dataUsingEncoding: NSUTF8StringEncoding]];
        }
      else
        {
          // Failed commands must restore inspection without a stopped event.
          [debugger
              receiveData: [[NSString
                              stringWithFormat:
                                  @"%@^error,msg=\"Test command rejected\"\n",
                                  controlToken]
                              dataUsingEncoding: NSUTF8StringEncoding]];
        }
      testAssert (
          [probe->commands rangeOfString: @"-stack-info-frame"].location
              != NSNotFound,
          @"A new stop or rejected control command resumes stopped-frame inspection");
      variableReply (debugger, probe, @"-stack-info-frame",
                     @",frame={fullname=\"/tmp/cancel.c\",line=\"2\"}");
      variableReply (debugger, probe, @"-stack-list-variables",
                     @",variables=[]");
      variableReply (debugger, probe, @"-symbol-info-variables",
                     @",symbols={debug=[]}");
      [debugger performAction: YCodeDebuggerNext];
      testAssert (probe->inspectionInterrupts == 1,
                  @"Completed inspection does not signal GDB when stepping");
      [lateToken release];
      [controlToken release];
      [debugger setDelegate: nil];
      [debugger release];
      [probe release];
    }
}

void
testDebuggerVariables (void)
{
  testDebuggerVariableCancellation ();
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  id savedFraction =
      [[defaults objectForKey: @"YCodeDebuggerVariablesFraction"] retain];
  id savedHidden =
      [[defaults objectForKey: @"YCodeDebuggerVariablesHidden"] retain];
  [defaults removeObjectForKey: @"YCodeDebuggerVariablesFraction"];
  [defaults removeObjectForKey: @"YCodeDebuggerVariablesHidden"];
  YCodeDebugger *debugger = [YCodeDebugger new];
  YCodeDebuggerProbe *probe = [YCodeDebuggerProbe new];
  [debugger setDelegate: probe];
  id<YCodeDebuggerVariableSource> variables = [debugger variables];
  [variables setEnabled: YES];
  [debugger
      receiveData:
          [@"(gdb)\n*stopped,reason=\"breakpoint-hit\",frame={fullname=\"/tmp/vars.c\",line=\"5\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/vars.c\",line=\"5\"}");
  variableReply (
      debugger, probe, @"-stack-list-variables",
      @",variables=[{name=\"counter\",value=\"3\"},{name=\"pair\",value=\"{...}\"}]");
  variableReply (
      debugger, probe, @"\"counter\"",
      @",name=\"counterObject\",numchild=\"0\",value=\"3\",type=\"int\"");
  variableReply (
      debugger, probe, @"\"pair\"",
      @",name=\"pairObject\",numchild=\"2\",value=\"{...}\",type=\"struct Pair\"");
  variableReply (
      debugger, probe, @"-symbol-info-variables",
      @",symbols={debug=[{fullname=\"/tmp/vars.c\",symbols=[{name=\"counter\",type=\"int\"}]},{fullname=\"/tmp/other.c\",symbols=[{name=\"unrelated\",type=\"int\"}]}]}");
  variableReply (debugger, probe, @"'::counter",
                 @",numchild=\"0\",value=\"7\",type=\"int\"");
  NSArray *groups = [variables groups];
  testAssert (
      [groups count] == 2 &&
          [[[groups objectAtIndex: 0] objectForKey: @"children"] count] == 2 &&
          [[[groups objectAtIndex: 1] objectForKey: @"children"] count] == 1,
      @"Variables separate locals from current-file globals");
  NSMutableDictionary *counter =
      [[[groups objectAtIndex: 0] objectForKey: @"children"] objectAtIndex: 0];
  testAssert ([[counter objectForKey: @"value"] isEqual: @"3"] &&
                  [[counter objectForKey: @"type"] isEqual: @"int"],
              @"Token routing retains variable values and types");
  NSMutableDictionary *pair =
      [[[groups objectAtIndex: 0] objectForKey: @"children"] objectAtIndex: 1];
  [variables loadChildren: pair];
  variableReply (
      debugger, probe, @"-var-list-children",
      @",children=[child={name=\"p.x\",exp=\"x\",numchild=\"0\",value=\"11\",type=\"int\"},child={name=\"p.y\",exp=\"y\",numchild=\"0\",value=\"12\",type=\"int\"}]");
  testAssert ([[pair objectForKey: @"children"] count] == 2,
              @"Expanding a structured variable loads its children");
  [probe->commands setString: @""];
  [debugger
      receiveData:
          [@"*running,thread-id=\"all\"\n*stopped,reason=\"end-stepping-range\"\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/vars.c\",line=\"6\"}");
  variableReply (debugger, probe, @"-stack-list-variables",
                 @",variables=[{name=\"counter\"},{name=\"pair\"}]");
  variableReply (
      debugger, probe, @"-var-update",
      [NSString
          stringWithFormat:
              @",changelist=[{name=\"%@\",value=\"4\",in_scope=\"true\",type_changed=\"false\"},{name=\"p.x\",value=\"13\",in_scope=\"true\",type_changed=\"false\"}]",
              [counter objectForKey: @"object"]]);
  testAssert (
      [[counter objectForKey: @"value"] isEqual: @"4"] &&
          [[[[pair objectForKey: @"children"] objectAtIndex: 0]
              objectForKey: @"value"] isEqual: @"13"]
          && [[[[variables groups] objectAtIndex: 0] objectForKey: @"children"]
                 objectAtIndex: 0]
                 == counter,
      @"Stepping updates changed roots and children while retaining frame nodes");
  testAssert (
      [probe->commands rangeOfString: @"-var-create"].location == NSNotFound &&
          [probe->commands rangeOfString: @"-var-delete"].location == NSNotFound
          && [probe->commands rangeOfString: @"-symbol-info-variables"].location
                 == NSNotFound
          && [probe->commands rangeOfString: @"--no-values"].location
                 != NSNotFound,
      @"An unchanged scope uses one bulk update without recreating variables or rescanning globals");
  [debugger receiveData: [@"^done\n" dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/vars.c\",line=\"6\"}");
  variableReply (debugger, probe, @"-stack-list-variables",
                 @",variables=[{name=\"counter\"},{name=\"pair\"}]");
  variableReply (debugger, probe, @"-var-update", @",changelist=[]");
  testAssert ([[counter objectForKey: @"value"] isEqual: @"4"] &&
                  [[pair objectForKey: @"children"] count] == 2,
              @"An empty change list preserves values and loaded children");
  NSScrollView *transcript = AUTORELEASE (
      [[NSScrollView alloc] initWithFrame: NSMakeRect (0, 0, 640, 320)]);
  YCodeVariablesView *split =
      [[YCodeVariablesView alloc] initWithFrame: NSMakeRect (0, 0, 640, 320)
                                     transcript: transcript];
  [split setDebugger: debugger];
  NSOutlineView *outline = [split valueForKey: @"_outline"];
  testAssert (
      [split isVertical] && [outline gridStyleMask] == NSTableViewGridNone &&
          [[outline tableColumns] count] == 3,
      @"Debugger uses a vertical split and a grid-free three-column outline");
  [outline expandItem: pair];
  NSString *screenshot = [[[NSProcessInfo processInfo] environment]
      objectForKey: @"YCODE_VARIABLES_IMAGE"];
  if ([screenshot length])
    {
      NSWindow *window =
          [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 640, 320)
                                      styleMask: NSTitledWindowMask
                                        backing: NSBackingStoreBuffered
                                          defer: NO];
      [window setReleasedWhenClosed: NO];
      [window setContentView: split];
      [window makeKeyAndOrderFront: nil];
      [window display];
      [split lockFocus];
      NSBitmapImageRep *bitmap =
          [[NSBitmapImageRep alloc] initWithFocusedViewRect: [split bounds]];
      [split unlockFocus];
      [[bitmap representationUsingType: NSPNGFileType
                            properties: [NSDictionary dictionary]]
          writeToFile: screenshot
           atomically: YES];
      [bitmap release];
      [window setContentView: AUTORELEASE ([NSView new])];
      [window close];
      [window release];
    }
  [debugger receiveData: [@"^done\n" dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/vars.c\",line=\"6\"}");
  variableReply (debugger, probe, @"-stack-list-variables",
                 @",variables=[{name=\"counter\"},{name=\"pair\"}]");
  NSString *changedObject = [(NSString *)[pair objectForKey: @"object"] copy];
  NSString *updateToken = [variableRequestToken (probe, @"-var-update") copy];
  [probe->commands setString: @""];
  NSString *typeReply = [NSString
      stringWithFormat:
          @"%@^done,changelist=[{name=\"%@\",in_scope=\"true\",type_changed=\"true\",new_type=\"int\",new_num_children=\"0\"}]\n",
          updateToken, changedObject];
  [debugger receiveData: [typeReply dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [probe->commands rangeOfString: @"-var-delete"].location != NSNotFound &&
          [probe->commands rangeOfString: @"-stack-info-frame"].location
              != NSNotFound
          && [[variables groups] count] == 0,
      @"Type changes discard obsolete children and request a fresh frame");
  [updateToken release];
  [changedObject release];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/vars.c\",line=\"6\"}");
  variableReply (debugger, probe, @"-stack-list-variables", @",variables=[]");
  variableReply (debugger, probe, @"-symbol-info-variables",
                 @",symbols={debug=[]}");
  [debugger receiveData: [@"^done\n" dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/vars.c\",line=\"7\"}");
  NSString *scopeToken =
      [variableRequestToken (probe, @"-stack-list-variables") copy];
  [probe->commands setString: @""];
  [debugger
      receiveData: [[NSString stringWithFormat:
                                 @"%@^done,variables=[{name=\"newLocal\"}]\n",
                                 scopeToken]
                      dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [probe->commands rangeOfString: @"-stack-info-frame"].location
              != NSNotFound
          && [probe->commands rangeOfString: @"-var-update"].location
                 == NSNotFound,
      @"New locals invalidate the cached scope before updating values");
  [scopeToken release];
  [split setPosition: 380 ofDividerAtIndex: 0];
  CGFloat fraction = [defaults doubleForKey: @"YCodeDebuggerVariablesFraction"];
  testAssert (fraction > 0.5 && fraction < 0.7,
              @"Dragging the debugger divider saves its fraction");
  NSButton *toggle = AUTORELEASE ([NSButton new]);
  [split toggleVariables: toggle];
  testAssert (
      ![split variablesVisible]
          && NSWidth ([transcript frame]) == NSWidth ([split bounds]) &&
          [defaults boolForKey: @"YCodeDebuggerVariablesHidden"],
      @"Collapsing variables fills the split with output and persists visibility");
  YCodeVariablesView *restored = [[YCodeVariablesView alloc]
      initWithFrame: NSMakeRect (0, 0, 640, 320)
         transcript: AUTORELEASE ([NSScrollView new])];
  testAssert (![restored variablesVisible],
              @"A new debugger view restores collapsed state");
  [restored toggleVariables: toggle];
  testAssert (fabs (NSWidth ([[[restored subviews] objectAtIndex: 0] frame])
                        / (640 - [restored dividerThickness])
                    - fraction)
                  < 0.01,
              @"Reopening the variables pane restores the saved divider size");
  [restored release];
  [split toggleVariables: toggle];
  [debugger receiveData: [@"^done\n" dataUsingEncoding: NSUTF8StringEncoding]];
  NSString *stale = [variableRequestToken (probe, @"-stack-info-frame") copy];
  [debugger receiveData: [@"*running,thread-id=\"all\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  NSString *late = [NSString
      stringWithFormat:
          @"%@^done,frame={fullname=\"/tmp/vars.c\",line=\"5\"}\n", stale];
  [debugger receiveData: [late dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [[variables groups] count] == 0,
      @"Resume clears values and ignores late replies from an earlier stopped frame");
  [debugger receiveData: [@"*stopped,reason=\"end-stepping-range\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  variableReply (debugger, probe, @"-stack-info-frame",
                 @",frame={fullname=\"/tmp/other.c\",line=\"20\"}");
  testAssert ([[debugger executionFile] isEqual: @"/tmp/other.c"] &&
                  [debugger executionLine] == 20,
              @"Variable refresh uses and reports the selected stack frame");
  variableReply (debugger, probe, @"-stack-list-variables",
                 @",variables=[{name=\"missing\",value=\"<optimized out>\"}]");
  NSString *errorReply = [NSString
      stringWithFormat: @"%@^error,msg=\"Unavailable in this frame\"\n",
                       variableRequestToken (probe, @"\"missing\"")];
  [debugger receiveData: [errorReply dataUsingEncoding: NSUTF8StringEncoding]];
  NSDictionary *missing = [[[[variables groups] objectAtIndex: 0]
      objectForKey: @"children"] objectAtIndex: 0];
  testAssert (
      [[missing objectForKey: @"value"] isEqual: @"Unavailable in this frame"],
      @"Unavailable variable values are reported in the outline");
  [stale release];
  [split setDebugger: nil];
  [split release];
  [debugger release];
  [probe release];
  if (savedFraction)
    [defaults setObject: savedFraction
                 forKey: @"YCodeDebuggerVariablesFraction"];
  else
    [defaults removeObjectForKey: @"YCodeDebuggerVariablesFraction"];
  if (savedHidden)
    [defaults setObject: savedHidden forKey: @"YCodeDebuggerVariablesHidden"];
  else
    [defaults removeObjectForKey: @"YCodeDebuggerVariablesHidden"];
  [defaults synchronize];
  [savedFraction release];
  [savedHidden release];
}

void
testDebuggerRecords (void)
{
  YCodeDebugger *debugger = [YCodeDebugger new];
  YCodeDebuggerProbe *probe = [YCodeDebuggerProbe new];
  [debugger setDelegate: probe];
  NSString *storage = [@"YCodeDebuggerTest:"
      stringByAppendingString: [[NSProcessInfo processInfo]
                                  globallyUniqueString]];
  [debugger setBreakpointStorageKey: storage];
  [debugger toggleBreakpointAtFile: @"/tmp/A \"quoted\".m" line: 4];
  YCodeDebugger *restored = [YCodeDebugger new];
  [restored setBreakpointStorageKey: storage];
  [restored setDelegate: probe];
  [restored receiveData: [@"(gdb) \n" dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [probe->commands rangeOfString: @"-break-insert"].location != NSNotFound,
      @"A new session restores project source breakpoints from preferences");
  [restored release];
  [probe->commands setString: @""];
  NSString *records
      = @"(gdb) \r\n12^done,bkpt={number=\"3\",fullname=\"/tmp/A \\\"quoted\\\".m\",line=\"4\"}\n"
        @"*running,thread-id=\"all\"\n~\"café\\n\"\n"
        @"*stopped,reason=\"breakpoint-hit\",frame={fullname=\"/tmp/A \\\"quoted\\\".m\",line=\"4\",args=[{name=\"argc\",value=\"1\"}]}\n";
  NSData *bytes = [records dataUsingEncoding: NSUTF8StringEncoding];
  NSUInteger i;
  for (i = 0; i < [bytes length]; i++)
    [debugger receiveData: [bytes subdataWithRange: NSMakeRange (i, 1)]];
  testAssert ([debugger isReady] && ![debugger isRunning],
              @"Chunked MI records update ready/running/stopped state");
  testAssert ([probe->file isEqual: @"/tmp/A \"quoted\".m"] && probe->line == 4,
              @"Escaped source paths and nested frames navigate correctly");
  testAssert ([probe->output rangeOfString: @"café\n"].location != NSNotFound &&
                  [probe->output rangeOfString: @"thread-id"].location
                      == NSNotFound,
              @"Keep split UTF-8 stream output and hide MI bookkeeping");
  testAssert (
      [probe->commands
          rangeOfString: @"-break-insert -f \"/tmp/A \\\"quoted\\\".m:4\"\n"]
              .location
          != NSNotFound,
      @"Restore prelaunch breakpoints with MI quoting");
  testAssert (
      [[debugger executionFile] isEqual: probe->file] &&
          [debugger executionLine] == 4,
      @"Breakpoint stop records the execution arrow's source location");
  [debugger toggleBreakpointEnabledAtFile: probe->file line: 4];
  testAssert ([debugger breakpointStateAtFile: probe->file line: 4]
                      == YCodeBreakpointInactive
                  && [probe->commands hasSuffix: @"-break-disable 3\n"],
              @"Disable keeps a grey source breakpoint and tells GDB");
  YCodeDebugger *disabledSession = [YCodeDebugger new];
  [disabledSession setDelegate: probe];
  [disabledSession setBreakpointStorageKey: storage];
  [disabledSession
      receiveData: [@"(gdb)\n" dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [probe->commands rangeOfString: @"-break-insert -f -d"].location
          != NSNotFound,
      @"Disabled breakpoints remain disabled when restored in a new session");
  [disabledSession release];
  [debugger toggleBreakpointEnabledAtFile: probe->file line: 4];
  testAssert ([debugger breakpointStateAtFile: probe->file line: 4]
                      == YCodeBreakpointEnabled
                  && [probe->commands hasSuffix: @"-break-enable 3\n"],
              @"Re-enable makes the breakpoint red and tells GDB");
  [debugger toggleBreakpointAtFile: probe->file line: 4];
  testAssert ([probe->commands hasSuffix: @"-break-delete 3\n"],
              @"Delete breakpoint using debugger-assigned number");
  [debugger toggleBreakpointAtFile: @"/tmp/blank.m" line: 1];
  [debugger
      receiveData:
          [@"^done,bkpt={number=\"4\",fullname=\"/tmp/blank.m\",line=\"2\",original-location=\"/tmp/blank.m:1\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [[[debugger breakpointLinesForFile: @"/tmp/blank.m"]
          objectForKey: [NSNumber numberWithInt: 2]] intValue]
              == YCodeBreakpointEnabled
          && [[debugger breakpointLinesForFile: @"/tmp/blank.m"]
                 objectForKey: [NSNumber numberWithInt: 1]]
                 == nil,
      @"Draw relocated breakpoints at the executable line rather than the requested blank line");
  [debugger toggleBreakpointAtFile: @"/tmp/blank.m" line: 1];
  testAssert (
      [probe->commands hasSuffix: @"-break-delete 4\n"],
      @"Toggling the requested line removes a breakpoint relocated by GDB");
  [debugger receiveData: [@"*running,thread-id=\"all\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([debugger executionFile] == nil && [debugger executionLine] == 0,
              @"Resuming removes the old execution arrow");
  [debugger toggleBreakpointAtFile: @"/tmp/live.m" line: 5];
  testAssert (
      [debugger isRunning] &&
          [debugger breakpointStateAtFile: @"/tmp/live.m" line: 5]
              == YCodeBreakpointEnabled
          &&
          [probe->commands hasSuffix: @"-break-insert -f \"/tmp/live.m:5\"\n"],
      @"Running programs accept new source breakpoints without pausing first");
  [debugger
      receiveData:
          [@"^done,bkpt={number=\"9\",fullname=\"/tmp/live.m\",line=\"5\",enabled=\"y\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  [debugger toggleBreakpointEnabledAtFile: @"/tmp/live.m" line: 5];
  testAssert ([debugger isRunning] &&
                  [debugger breakpointStateAtFile: @"/tmp/live.m" line: 5]
                      == YCodeBreakpointInactive
                  && [probe->commands hasSuffix: @"-break-disable 9\n"],
              @"Running programs accept breakpoint disabling");
  [debugger toggleBreakpointEnabledAtFile: @"/tmp/live.m" line: 5];
  testAssert ([debugger breakpointStateAtFile: @"/tmp/live.m" line: 5]
                      == YCodeBreakpointEnabled
                  && [probe->commands hasSuffix: @"-break-enable 9\n"],
              @"Running programs accept breakpoint re-enabling");
  [debugger toggleBreakpointAtFile: @"/tmp/live.m" line: 5];
  testAssert ([debugger isRunning] &&
                  [debugger breakpointStateAtFile: @"/tmp/live.m" line: 5]
                      == YCodeBreakpointNone
                  && [probe->commands hasSuffix: @"-break-delete 9\n"],
              @"Running programs accept breakpoint removal");
  [debugger restart];
  testAssert ([probe->commands hasSuffix: @"-exec-interrupt --all\n"],
              @"Restart interrupts a running inferior first");
  [debugger receiveData: [@"*stopped,reason=\"signal-received\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([probe->commands hasSuffix: @"-exec-run\n"],
              @"Restart waits for the stopped event before running");
  [debugger receiveData: [@"*running,thread-id=\"all\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  [probe->commands setString: @""];
  [debugger performAction: YCodeDebuggerPause];
  testAssert ([probe->commands hasSuffix: @"-exec-interrupt --all\n"],
              @"Pause interrupts the running inferior");
  [probe->commands setString: @""];
  [debugger
      receiveData:
          [@"*stopped,reason=\"signal-received\",signal-name=\"SIGINT\"\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      ![debugger isRunning] &&
          [debugger canPerformAction: YCodeDebuggerContinue] &&
          [probe->commands rangeOfString: @"-gdb-exit"].location == NSNotFound
          && [probe->commands rangeOfString: @"-stack-list-frames"].location
                 != NSNotFound
          && [probe->commands rangeOfString: @"-thread-info"].location
                 != NSNotFound,
      @"Pause keeps an interrupted debugger session resumable");
  [debugger receiveData: [@"*running,thread-id=\"all\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  [probe->commands setString: @""];
  [debugger
      receiveData:
          [@"*stopped,reason=\"signal-received\",signal-name=\"SIGINT\"\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([probe->commands isEqual: @"-gdb-exit\n"],
              @"Manual Control-C closes the debugger session");
  [debugger receiveData: [@"9^error,msg=\"No symbol\\n\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [probe->output rangeOfString: @"Debugger error: No symbol"].location
          != NSNotFound,
      @"Display MI command failures in the console");
  NSDictionary *parsed = [NSClassFromString (@"YCodeGDBDebugger")
      parseRecord: @"24^done,stack=[frame={level=\"0\"},frame={level=\"1\"}]"];
  testAssert ([[parsed objectForKey: @"stack"] count] == 2,
              @"Parse MI result lists as well as value lists");
  [debugger setSourceDirectory: @"/tmp/Source Folder"];
  [debugger
      receiveData:
          [@"=breakpoint-created,bkpt={number=\"7\",file=\"main.c\",line=\"3\",enabled=\"y\"}\n"
           @"=breakpoint-modified,bkpt={number=\"7\",file=\"main.c\",line=\"3\",enabled=\"n\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [debugger breakpointStateAtFile: @"/tmp/Source Folder/main.c" line: 3]
          == YCodeBreakpointInactive,
      @"GDB console breakpoint changes update the correct absolute source path");
  [debugger receiveData: [@"=breakpoint-deleted,id=\"7\"\n"
                            dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([debugger breakpointStateAtFile: @"/tmp/Source Folder/main.c"
                                         line: 3]
                  == YCodeBreakpointNone,
              @"GDB deletion removes its source marker");
  [debugger toggleBreakpointAtFile: @"/tmp/later.c" line: 5];
  testAssert (
      [debugger breakpointStateAtFile: @"/tmp/later.c" line: 5]
          == YCodeBreakpointEnabled,
      @"New enabled breakpoints stay red while awaiting GDB confirmation");
  [debugger
      receiveData:
          [@"^done,bkpt={number=\"8\",addr=\"<PENDING>\",pending=\"/tmp/later.c:5\",original-location=\"/tmp/later.c:5\",enabled=\"y\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert (
      [probe->output rangeOfString: @"GDB accepted it"].location != NSNotFound
          && [probe->output rangeOfString: @"library loads after Go"].location
                 != NSNotFound,
      @"Accepted pending breakpoints explain deferred shared-library symbol loading");
  testAssert ([debugger breakpointStateAtFile: @"/tmp/later.c" line: 5]
                  == YCodeBreakpointEnabled,
              @"Enabled unresolved breakpoints remain red");
  [debugger toggleBreakpointEnabledAtFile: @"/tmp/later.c" line: 5];
  testAssert ([debugger breakpointStateAtFile: @"/tmp/later.c" line: 5]
                  == YCodeBreakpointInactive,
              @"Disabling an unresolved breakpoint makes it grey");
  [debugger toggleBreakpointEnabledAtFile: @"/tmp/later.c" line: 5];
  testAssert ([debugger breakpointStateAtFile: @"/tmp/later.c" line: 5]
                  == YCodeBreakpointEnabled,
              @"Re-enabling an unresolved breakpoint makes it red again");
  [debugger
      receiveData:
          [@"=breakpoint-modified,bkpt={number=\"8\",fullname=\"/tmp/later.c\",line=\"5\",addr=\"0x1234\",enabled=\"y\"}\n"
              dataUsingEncoding: NSUTF8StringEncoding]];
  testAssert ([debugger breakpointStateAtFile: @"/tmp/later.c" line: 5]
                  == YCodeBreakpointEnabled,
              @"Resolved breakpoints become red");
  [NSClassFromString (@"YCodeGDBDebugger") parseRecord: @"^done,bad=[garbage"];
  [debugger reset];
  testAssert (![debugger isReady] && ![debugger isRunning],
              @"Reset session state after termination");
  [[NSUserDefaults standardUserDefaults] removeObjectForKey: storage];
  [debugger release];
  [probe release];
}
