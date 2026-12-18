/*
   Project: Ycode

   Copyright (C) 2026 Free Software Foundation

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

#import "YCodeDebuggerBackend.h"

@interface YCodeLLDBDebugger
    : NSObject <YCodeDebuggerBackend, YCodeDebuggerVariableSource>
{
  id<YCodeDebuggerBackendDelegate> _delegate;
  NSString *_program, *_directory, *_storageKey;
  NSMutableData *_input;
  NSMutableDictionary *_pending, *_breakpoints, *_conditions;
  NSArray *_threads, *_watches;
  NSMutableArray *_frames, *_groups;
  NSNumber *_thread;
  NSUInteger _sequence, _level, _generation, _stop;
  BOOL _ready, _started, _configured, _running, _restart, _inspect;
}

- (void) handleMessage: (NSDictionary *)message;
- (void) refreshVariables;
- (void) syncBreakpoints: (NSString *)file;
@end

@implementation YCodeLLDBDebugger
+ (NSUInteger) debuggerAPIVersion
{
  return YCodeDebuggerBackendAPIVersion;
}

+ (NSString *) debuggerIdentifier
{
  return @"lldb";
}

+ (NSString *) debuggerDisplayName
{
  return @"LLDB";
}

- (id) init
{
  if ((self = [super init]))
    {
      _input = [NSMutableData new];
      _pending = [NSMutableDictionary new];
      _breakpoints = [NSMutableDictionary new];
      _conditions = [NSMutableDictionary new];
      _frames = [NSMutableArray new];
      _groups = [NSMutableArray new];
      _watches = [NSArray new];
    }
  return self;
}

- (void) dealloc
{
  [_program release];
  [_directory release];
  [_storageKey release];
  [_input release];
  [_pending release];
  [_breakpoints release];
  [_conditions release];
  [_frames release];
  [_threads release];
  [_thread release];
  [_groups release];
  [_watches release];
  [super dealloc];
}

- (void) setDelegate: (id<YCodeDebuggerBackendDelegate>)delegate
{
  _delegate = delegate;
}

- (void) changed
{
  [_delegate debuggerBackendDidChange: self];
}

- (void) setSourceDirectory: (NSString *)directory
{
  id copy = [directory copy];
  [_directory release];
  _directory = copy;
}

- (NSString *) launchCommandForExecutable: (NSString *)executable
{
  NSString *path =
      [[NSUserDefaults standardUserDefaults] stringForKey: @"LLDBDAPPath"];
  return [path length] ? path : @"lldb-dap";
}

- (NSArray *) launchArgumentsForExecutable: (NSString *)executable
{
  id copy = [executable copy];
  [_program release];
  _program = copy;
  return [NSArray array];
}

- (void) clearFrames
{
  _stop++;
  _generation++;
  _level = 0;
  [_frames removeAllObjects];
  [_groups removeAllObjects];
}

- (void) reset
{
  _ready = _started = _configured = _running = _restart = NO;
  [_input setLength: 0];
  [_pending removeAllObjects];
  [_thread release];
  _thread = nil;
  [_threads release];
  _threads = nil;
  [self clearFrames];
  [self changed];
}

- (BOOL) isReady
{
  return _ready;
}

- (BOOL) isRunning
{
  return _running;
}

// The adapter replies asynchronously. Keep local UI context out of the JSON.
- (void) request: (NSString *)command
      arguments: (NSDictionary *)arguments
        context: (id)context
{
  NSNumber *seq = [NSNumber numberWithUnsignedInteger: ++_sequence];
  NSDictionary *request = [NSDictionary
      dictionaryWithObjectsAndKeys: seq, @"seq", @"request", @"type", command,
                                   @"command",
                                   arguments ?: [NSDictionary dictionary],
                                   @"arguments", nil];
  NSData *data = [NSJSONSerialization dataWithJSONObject: request
                                                 options: 0
                                                   error: NULL];
  NSString *json =
      [[[NSString alloc] initWithData: data
                             encoding: NSUTF8StringEncoding] autorelease];
  [_pending setObject: [NSDictionary
                          dictionaryWithObjectsAndKeys:
                              command, @"command",
                              [NSNumber numberWithUnsignedInteger: _generation],
                              @"generation",
                              [NSNumber numberWithUnsignedInteger: _stop],
                              @"stop", context, @"context", nil]
               forKey: seq];
  [_delegate
      debuggerBackend: self
          sendCommand: [NSString
                          stringWithFormat: @"Content-Length: %lu\r\n\r\n%@",
                                           (unsigned long)[data length],
                                           json]];
}

- (void) request: (NSString *)command arguments: (NSDictionary *)arguments
{
  [self request: command arguments: arguments context: nil];
}

- (void) debuggerDidLaunch
{
  [self request: @"initialize"
      arguments: [NSDictionary
                    dictionaryWithObjectsAndKeys: @"lldb", @"adapterID",
                                                 @"ycode", @"clientID",
                                                 @"path", @"pathFormat",
                                                 [NSNumber numberWithBool: YES],
                                                 @"supportsVariablePaging",
                                                 [NSNumber numberWithBool: YES],
                                                 @"linesStartAt1",
                                                 [NSNumber numberWithBool: YES],
                                                 @"columnsStartAt1", nil]];
}

- (void) disconnect
{
  _ready = _running = _configured = NO;
  [self request: @"disconnect"
      arguments: [NSDictionary
                    dictionaryWithObject: [NSNumber numberWithBool: YES]
                                  forKey: @"terminateDebuggee"]];
  [self changed];
}

- (void) receiveData: (NSData *)data
{
  [_input appendData: data];
  NSData *separator = [@"\r\n\r\n" dataUsingEncoding: NSASCIIStringEncoding];
  while ([_input length])
    {
      NSRange end = [_input rangeOfData: separator
                                options: 0
                                  range: NSMakeRange (0, [_input length])];
      if (end.location == NSNotFound && [_input length] < 8192)
        return;
      NSUInteger offset = end.location == NSNotFound ? 0 : NSMaxRange (end);
      NSString *header =
          [[[NSString alloc] initWithBytes: [_input bytes]
                                    length: offset
                                  encoding: NSASCIIStringEncoding] autorelease];
      NSScanner *scanner = [NSScanner scannerWithString: header ?: @""];
      NSInteger length = 0;
      if (![scanner scanString: @"Content-Length:" intoString: NULL]
          || ![scanner scanInteger: &length] || length <= 0
          || length > 64 * 1024 * 1024)
        {
          [_input setLength: 0];
          [_delegate debuggerBackend: self
                              output: @"Invalid lldb-dap message header.\n"];
          [self disconnect];
          return;
        }
      if ([_input length] - offset < (NSUInteger)length)
        return;
      NSData *body = [_input subdataWithRange: NSMakeRange (offset, length)];
      [_input replaceBytesInRange: NSMakeRange (0, offset + length)
                        withBytes: NULL
                           length: 0];
      id message = [NSJSONSerialization JSONObjectWithData: body
                                                   options: 0
                                                     error: NULL];
      if ([message isKindOfClass: [NSDictionary class]])
        [self handleMessage: message];
      else
        [_delegate debuggerBackend: self output: @"Invalid lldb-dap JSON.\n"];
    }
}

- (BOOL) canPerformAction: (YCodeDebuggerAction)action
{
  if (action == YCodeDebuggerStop)
    return YES;
  if (!_ready)
    return NO;
  switch (action)
    {
    case YCodeDebuggerRun:
      return !_started;
    case YCodeDebuggerPause:
      return _running && _configured;
    case YCodeDebuggerRestart:
      return _restart && _configured;
    case YCodeDebuggerFrameUp:
      return _level + 1 < [_frames count];
    case YCodeDebuggerFrameDown:
      return _level > 0;
    default:
      return _started && !_running && _thread != nil;
    }
}

- (void) resume
{
  _running = YES;
  [self clearFrames];
  [_threads release];
  _threads = nil;
  [self changed];
}

- (void) performAction: (YCodeDebuggerAction)action
{
  if (![self canPerformAction: action])
    return;
  NSDictionary *args =
      [NSDictionary dictionaryWithObject: _thread ?: [NSNumber numberWithInt: 0]
                                  forKey: @"threadId"];
  switch (action)
    {
    case YCodeDebuggerStop:
      [self disconnect];
      return;
    case YCodeDebuggerFrameUp:
      [self selectFrame: _level + 1];
      return;
    case YCodeDebuggerFrameDown:
      [self selectFrame: _level - 1];
      return;
    case YCodeDebuggerPause:
      [self request: @"pause" arguments: args];
      return;
    case YCodeDebuggerRun:
      _started = YES;
      [self resume];
      [self request: @"launch"
          arguments: [NSDictionary
                        dictionaryWithObjectsAndKeys: _program, @"program",
                                                     [NSNumber
                                                         numberWithBool: NO],
                                                     @"disableASLR",
                                                     _directory, @"cwd", nil]];
      return;
    case YCodeDebuggerRestart:
      [self resume];
      [self request: @"restart" arguments: nil];
      return;
    default:
      [self resume];
      [self request: action == YCodeDebuggerNext     ? @"next"
                    : action == YCodeDebuggerStep   ? @"stepIn"
                    : action == YCodeDebuggerFinish ? @"stepOut"
                                                    : @"continue"
          arguments: args];
    }
}

- (BOOL) canSetBreakpointAtFile: (NSString *)file
{
  return [[NSArray arrayWithObjects: @"c", @"m", @"mm", @"cc", @"cp", @"cpp",
                                    @"cxx", @"c++", @"swift", @"s", @"asm",
                                    @"l", @"lm", @"y", @"ym", nil]
      containsObject: [[file pathExtension] lowercaseString]];
}

- (NSString *) sourcePath: (NSString *)file
{
  if (![file length])
    return nil;
  if (![file isAbsolutePath])
    file =
        [(_directory ?: [[NSFileManager defaultManager] currentDirectoryPath])
            stringByAppendingPathComponent: file];
  return [file stringByStandardizingPath];
}

- (NSString *) location: (NSString *)file line: (NSUInteger)line
{
  return [NSString
      stringWithFormat: @"%@:%lu", [self sourcePath: file], (unsigned long)line];
}

- (NSString *) fileForLocation: (NSString *)location
{
  NSRange colon = [location rangeOfString: @":" options: NSBackwardsSearch];
  return colon.location == NSNotFound
             ? nil
             : [location substringToIndex: colon.location];
}

// Share GDB's file:line defaults, including older arrays of enabled locations.
- (void) setBreakpointStorageKey: (NSString *)key
{
  NSString *keyCopy = [key copy];
  [_storageKey release];
  _storageKey = keyCopy;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  [_breakpoints removeAllObjects];
  [_conditions removeAllObjects];
  id saved = key ? [defaults objectForKey: key] : nil;
  BOOL dictionary = [saved isKindOfClass: [NSDictionary class]];
  NSDictionary *conditions
      = key ? [defaults
                  dictionaryForKey: [key
                                       stringByAppendingString: @".conditions"]]
            : nil;
  if (dictionary || [saved isKindOfClass: [NSArray class]])
    {
      NSEnumerator *keys
          = dictionary ? [saved keyEnumerator] : [saved objectEnumerator];
      id location;
      while ((location = [keys nextObject]))
        if ([location isKindOfClass: [NSString class]] &&
            [self fileForLocation: location])
          {
            id enabled = dictionary ? [saved objectForKey: location]
                                    : [NSNumber numberWithBool: YES];
            if ([enabled respondsToSelector: @selector (boolValue)])
              [_breakpoints setObject: enabled forKey: location];
            id condition = [conditions objectForKey: location];
            if ([condition isKindOfClass: [NSString class]])
              [_conditions setObject: condition forKey: location];
          }
    }
  NSArray *watches
      = key ? [defaults
                  stringArrayForKey: [key stringByAppendingString: @".watches"]]
            : nil;
  id copy = [(watches ?: [NSArray array]) copy];
  [_watches release];
  _watches = copy;
  [self changed];
}

- (NSDictionary *) breakpointLinesForFile: (NSString *)file
{
  file = [self sourcePath: file];
  NSMutableDictionary *lines = [NSMutableDictionary dictionary];
  NSEnumerator *e = [_breakpoints keyEnumerator];
  NSString *location;
  while ((location = [e nextObject]))
    if ([[self fileForLocation: location] isEqual: file])
      {
        NSInteger line =
            [[location substringFromIndex: [file length] + 1] integerValue];
        BOOL enabled = [[_breakpoints objectForKey: location] boolValue];
        if (line > 0)
          [lines setObject: [NSNumber
                               numberWithInt: enabled ? YCodeBreakpointEnabled
                                                     : YCodeBreakpointInactive]
                    forKey: [NSNumber numberWithInteger: line]];
      }
  return lines;
}

- (YCodeBreakpointState) breakpointStateAtFile: (NSString *)file
                                         line: (NSUInteger)line
{
  return [[[self breakpointLinesForFile: file]
      objectForKey: [NSNumber numberWithUnsignedInteger: line]] intValue];
}

// DAP replaces the entire set for one source, including when the last is removed.
- (void) syncBreakpoints: (NSString *)file
{
  if (!_configured)
    return;
  NSDictionary *lines = [self breakpointLinesForFile: file];
  NSMutableArray *points = [NSMutableArray array];
  NSEnumerator *e = [lines keyEnumerator];
  NSNumber *line;
  while ((line = [e nextObject]))
    if ([[lines objectForKey: line] intValue] == YCodeBreakpointEnabled)
      {
        NSString *condition = [_conditions
            objectForKey: [self location: file
                                   line: [line unsignedIntegerValue]]];
        [points addObject: [NSDictionary
                              dictionaryWithObjectsAndKeys: line, @"line",
                                                           condition,
                                                           @"condition", nil]];
      }
  [self request: @"setBreakpoints"
      arguments: [NSDictionary dictionaryWithObjectsAndKeys:
                                  [NSDictionary dictionaryWithObject: file
                                                              forKey: @"path"],
                                  @"source", points, @"breakpoints", nil]];
}

- (void) updateBreakpoints: (NSString *)location
{
  if (_storageKey)
    {
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      [defaults setObject: _breakpoints forKey: _storageKey];
      [defaults
          setObject: _conditions
             forKey: [_storageKey stringByAppendingString: @".conditions"]];
    }
  [self syncBreakpoints: [self fileForLocation: location]];
  [self changed];
}

- (void) toggleBreakpointAtFile: (NSString *)file line: (NSUInteger)line
{
  if (!line || ![self canSetBreakpointAtFile: file])
    return;
  NSString *location = [self location: file line: line];
  if ([_breakpoints objectForKey: location])
    {
      [_breakpoints removeObjectForKey: location];
      [_conditions removeObjectForKey: location];
    }
  else
    [_breakpoints setObject: [NSNumber numberWithBool: YES] forKey: location];
  [self updateBreakpoints: location];
}

- (void) toggleBreakpointEnabledAtFile: (NSString *)file line: (NSUInteger)line
{
  NSString *location = [self location: file line: line];
  NSNumber *enabled = [_breakpoints objectForKey: location];
  if (!enabled)
    return;
  [_breakpoints setObject: [NSNumber numberWithBool: ![enabled boolValue]]
                   forKey: location];
  [self updateBreakpoints: location];
}

- (NSArray *) breakpointDetails
{
  NSMutableArray *rows = [NSMutableArray array];
  NSEnumerator *e = [[[_breakpoints allKeys]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  NSString *location;
  while ((location = [e nextObject]))
    [rows addObject: [NSDictionary
                        dictionaryWithObjectsAndKeys: location, @"location",
                                                     [_conditions
                                                         objectForKey: location]
                                                         ?: @"",
                                                     @"condition",
                                                     [[_breakpoints
                                                         objectForKey: location]
                                                         boolValue]
                                                         ? @"Enabled"
                                                         : @"Disabled",
                                                     @"status", nil]];
  return rows;
}

- (void) setCondition: (NSString *)condition forBreakpoint: (NSString *)location
{
  if (![_breakpoints objectForKey: location])
    return;
  if ([condition length])
    [_conditions setObject: condition forKey: location];
  else
    [_conditions removeObjectForKey: location];
  [self updateBreakpoints: location];
}

- (NSArray *) threads
{
  return _threads;
}

- (NSArray *) stackFrames
{
  return _frames;
}

- (NSDictionary *) frame
{
  return _level < [_frames count] ? [_frames objectAtIndex: _level] : nil;
}

- (NSString *) executionFile
{
  return [[self frame] objectForKey: @"fullname"];
}

- (NSUInteger) executionLine
{
  return [[[self frame] objectForKey: @"line"] unsignedIntegerValue];
}

- (void) selectThread: (NSString *)identifier
{
  if (_running || !identifier)
    return;
  [self clearFrames];
  long long threadID = [identifier longLongValue];
  [_thread release];
  _thread = [[NSNumber alloc] initWithLongLong: threadID];
  [self request: @"stackTrace"
      arguments: [NSDictionary
                    dictionaryWithObjectsAndKeys: _thread, @"threadId",
                                                 [NSNumber numberWithInt: 200],
                                                 @"levels", nil]];
  [self changed];
}

- (void) selectFrame: (NSUInteger)level
{
  if (level >= [_frames count])
    return;
  _level = level;
  if ([self executionFile] && [self executionLine])
    [_delegate debuggerBackend: self
                 stoppedAtFile: [self executionFile]
                          line: [self executionLine]];
  [self refreshVariables];
}

- (id<YCodeDebuggerVariableSource>) variables
{
  return self;
}

- (NSArray *) groups
{
  return _groups;
}

- (NSArray *) watchExpressions
{
  return _watches;
}

- (void) setWatchExpressions: (NSArray *)expressions
{
  id copy = [(expressions ?: [NSArray array]) copy];
  [_watches release];
  _watches = copy;
  if (_storageKey)
    [[NSUserDefaults standardUserDefaults]
        setObject: _watches
           forKey: [_storageKey stringByAppendingString: @".watches"]];
  [self refreshVariables];
}

- (void) setEnabled: (BOOL)enabled
{
  if (_inspect == enabled)
    return;
  _inspect = enabled;
  [self refreshVariables];
}

- (void) evaluate: (NSString *)expression watch: (NSMutableDictionary *)watch
{
  [self request: @"evaluate"
      arguments: [NSDictionary
                    dictionaryWithObjectsAndKeys: expression, @"expression",
                                                 watch ? @"watch" : @"repl",
                                                 @"context",
                                                 [[self frame]
                                                     objectForKey: @"id"],
                                                 @"frameId", nil]
        context: watch];
}

- (void) consoleCommand: (NSString *)command
{
  if (_ready && !_running && [command length])
    [self evaluate: [@"`" stringByAppendingString: command] watch: nil];
}

- (void) refreshVariables
{
  _generation++;
  [_groups removeAllObjects];
  if (_inspect && [self frame])
    [self request: @"scopes"
        arguments: [NSDictionary
                      dictionaryWithObject: [[self frame] objectForKey: @"id"]
                                    forKey: @"frameId"]];
  if (_inspect && [_watches count])
    {
      NSMutableArray *children = [NSMutableArray array];
      [_groups addObject: [NSDictionary
                             dictionaryWithObjectsAndKeys: @"Watches", @"name",
                                                          children,
                                                          @"children", nil]];
      NSEnumerator *e = [_watches objectEnumerator];
      NSString *expression;
      while ((expression = [e nextObject]))
        {
          NSMutableDictionary *node =
              [NSMutableDictionary dictionaryWithObject: expression
                                                 forKey: @"name"];
          [children addObject: node];
          if ([self frame])
            [self evaluate: expression watch: node];
        }
    }
  [self changed];
}

- (void) loadChildren: (NSMutableDictionary *)node
{
  NSNumber *reference = [node objectForKey: @"variablesReference"];
  if (![reference integerValue] || [node objectForKey: @"children"])
    return;
  [node setObject: [NSMutableArray array] forKey: @"children"];
  [self request: @"variables"
      arguments: [NSDictionary
                    dictionaryWithObjectsAndKeys: reference,
                                                 @"variablesReference",
                                                 [NSNumber numberWithInt: 200],
                                                 @"count", nil]
        context: node];
}

- (void) handleEvent: (NSString *)event body: (NSDictionary *)body
{
  if ([event isEqual: @"initialized"])
    {
      _configured = YES;
      NSMutableSet *files = [NSMutableSet set];
      NSEnumerator *e = [_breakpoints keyEnumerator];
      NSString *location;
      while ((location = [e nextObject]))
        [files addObject: [self fileForLocation: location]];
      e = [files objectEnumerator];
      NSString *file;
      while ((file = [e nextObject]))
        [self syncBreakpoints: file];
      [self request: @"configurationDone" arguments: nil];
      [self changed];
    }
  else if ([event isEqual: @"output"])
    {
      NSString *category = [body objectForKey: @"category"];
      NSString *output = [body objectForKey: @"output"] ?: @"";
      if ([category isEqual: @"stdout"] || [category isEqual: @"stderr"])
        [_delegate debuggerBackend: self targetOutput: output];
      else
        [_delegate debuggerBackend: self output: output];
    }
  else if ([event isEqual: @"continued"])
    [self resume];
  else if ([event isEqual: @"stopped"])
    {
      if ([[body objectForKey: @"preserveFocusHint"] boolValue] && !_running
          && _thread)
        return;
      _running = NO;
      [_thread release];
      _thread = nil;
      [self clearFrames];
      [self request: @"threads" arguments: nil];
      [self selectThread: [body objectForKey: @"threadId"]];
      [_delegate
          debuggerBackend: self
                   output: [NSString stringWithFormat:
                                        @"Stopped: %@\n",
                                        [body objectForKey: @"description"]
                                            ?: [body objectForKey: @"reason"]]];
      [self changed];
    }
  else if ([event isEqual: @"terminated"] && _ready)
    [self disconnect];
}

- (void) handleMessage: (NSDictionary *)message
{
  NSDictionary *body = [message objectForKey: @"body"];
  if ([message objectForKey: @"event"])
    {
      [self handleEvent: [message objectForKey: @"event"] body: body];
      return;
    }
  NSNumber *seq = [message objectForKey: @"request_seq"];
  NSDictionary *pending
      = seq ? [[[_pending objectForKey: seq] retain] autorelease] : nil;
  if (!pending)
    return;
  [_pending removeObjectForKey: seq];
  NSString *command = [pending objectForKey: @"command"];
  NSMutableDictionary *node = [pending objectForKey: @"context"];
  // Ignore replies for a previous stop, frame or variable tree.
  if ([command isEqual: @"stackTrace"] &&
      [[pending objectForKey: @"stop"] unsignedIntegerValue] != _stop)
    return;
  if ((node || [command isEqual: @"scopes"]) &&
      [[pending objectForKey: @"generation"] unsignedIntegerValue]
          != _generation)
    return;
  if (![[message objectForKey: @"success"] boolValue])
    {
      NSString *error = [message objectForKey: @"message"] ?: @"Request failed";
      if (node)
        [node setObject: error forKey: @"value"];
      else
        [_delegate debuggerBackend: self
                            output: [NSString stringWithFormat: @"LLDB %@: %@\n",
                                                              command, error]];
      if ([command isEqual: @"initialize"] || [command isEqual: @"launch"] ||
          [command isEqual: @"configurationDone"])
        [self disconnect];
      else if ([command isEqual: @"next"] || [command isEqual: @"stepIn"] ||
               [command isEqual: @"stepOut"] || [command isEqual: @"continue"] ||
               [command isEqual: @"restart"])
        {
          _running = NO;
          [self selectThread: [_thread stringValue]];
        }
    }
  else if ([command isEqual: @"initialize"])
    {
      _ready = YES;
      [_delegate debuggerBackend: self
                          output: @"LLDB ready — choose Go to run.\n"];
      _restart = [[body objectForKey: @"supportsRestartRequest"] boolValue];
    }
  else if ([command isEqual: @"threads"] && !_running)
    {
      [_threads release];
      _threads = [[body objectForKey: @"threads"] retain];
      if (!_thread && [_threads count])
        [self selectThread: [[_threads objectAtIndex: 0] objectForKey: @"id"]];
    }
  else if ([command isEqual: @"stackTrace"])
    {
      NSEnumerator *e = [[body objectForKey: @"stackFrames"] objectEnumerator];
      NSDictionary *frame;
      while ((frame = [e nextObject]))
        {
          NSString *file = [self sourcePath: [[frame objectForKey: @"source"]
                                                objectForKey: @"path"]];
          [_frames
              addObject:
                  [NSDictionary
                      dictionaryWithObjectsAndKeys:
                          [NSNumber numberWithUnsignedInteger: [_frames count]],
                          @"level", [frame objectForKey: @"id"], @"id",
                          [frame objectForKey: @"name"], @"func",
                          [frame objectForKey: @"line"], @"line",
                          [frame objectForKey: @"instructionPointerReference"]
                              ?: @"",
                          @"addr", file, @"fullname", nil]];
        }
      [self selectFrame: 0];
    }
  else if ([command isEqual: @"scopes"] || [command isEqual: @"variables"])
    {
      NSMutableArray *children
          = node ? [node objectForKey: @"children"] : _groups;
      NSEnumerator *e = [[body objectForKey: command] objectEnumerator];
      NSDictionary *item;
      while ((item = [e nextObject]))
        {
          NSMutableDictionary *child =
              [NSMutableDictionary dictionaryWithDictionary: item];
          [child setObject: [item objectForKey: @"variablesReference"]
                    forKey: @"numchild"];
          [children addObject: child];
        }
    }
  else if ([command isEqual: @"evaluate"])
    {
      NSString *result = [body objectForKey: @"result"] ?: @"";
      if (node)
        {
          [node addEntriesFromDictionary: body];
          [node setObject: result forKey: @"value"];
          [node setObject: [body objectForKey: @"variablesReference"]
                   forKey: @"numchild"];
        }
      else
        [_delegate debuggerBackend: self
                            output: [result stringByAppendingString: @"\n"]];
    }
  else if ([command isEqual: @"setBreakpoints"])
    {
      NSEnumerator *e = [[body objectForKey: @"breakpoints"] objectEnumerator];
      NSDictionary *point;
      while ((point = [e nextObject]))
        if (![[point objectForKey: @"verified"] boolValue])
          [_delegate
              debuggerBackend: self
                       output: [NSString
                                  stringWithFormat:
                                      @"Unresolved breakpoint: %@\n",
                                      [point objectForKey: @"message"]
                                          ?: [point objectForKey: @"line"]]];
    }
  [self changed];
}

@end
