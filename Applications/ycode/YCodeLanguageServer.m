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

#import "YCodeLanguageServer.h"
#import "YCodeLanguage.h"
#import "YCodePreferences.h"

/* A dedicated FIFO avoids blocking the UI and does not retain the client.
 * NSOperation dependencies can deadlock in some GNUstep KVO implementations. */
@interface YCodeLanguageServerWriter : NSObject
{
  NSFileHandle *_handle;
  NSCondition *_condition;
  NSMutableArray *_packets;
  BOOL _stopped;
}

- (id) initWithHandle: (NSFileHandle *)handle;
- (void) enqueueData: (NSData *)data;
- (void) stop;
@end

@implementation YCodeLanguageServerWriter
- (id) initWithHandle: (NSFileHandle *)handle
{
  if ((self = [super init]))
    {
      _handle = RETAIN (handle);
      _condition = [NSCondition new];
      _packets = [NSMutableArray new];
      [NSThread detachNewThreadSelector: @selector (run)
                               toTarget: self
                             withObject: nil];
    }
  return self;
}

- (void) dealloc
{
  RELEASE (_handle);
  RELEASE (_condition);
  RELEASE (_packets);
  [super dealloc];
}

- (void) enqueueData: (NSData *)data
{
  NSData *packet = [data copy];
  [_condition lock];
  if (!_stopped)
    {
      [_packets addObject: packet];
      [_condition signal];
    }
  [_condition unlock];
  [packet release];
}

- (void) stop
{
  [_condition lock];
  _stopped = YES;
  [_packets removeAllObjects];
  [_condition signal];
  [_condition unlock];
}

- (void) run
{
  NSAutoreleasePool *outerPool = [NSAutoreleasePool new];
  while (YES)
    {
      [_condition lock];
      while (!_stopped && ![_packets count])
        [_condition wait];
      if (_stopped)
        {
          [_condition unlock];
          break;
        }
      NSData *packet = [[_packets objectAtIndex: 0] retain];
      [_packets removeObjectAtIndex: 0];
      [_condition unlock];
      NSAutoreleasePool *pool = [NSAutoreleasePool new];
      NS_DURING
      [_handle writeData: packet];
      NS_HANDLER
      /* EOF, process exit, or a request timeout reports failure to the UI. */
      [self stop];
      NS_ENDHANDLER
      [packet release];
      [pool drain];
    }
  [outerPool drain];
}

@end

@interface YCodeLanguageServer (Private)
- (void) sendMethod: (NSString *)method
        parameters: (NSDictionary *)parameters
        identifier: (NSNumber *)identifier;
- (void) fail: (NSString *)message;
- (void) receiveMessage: (NSDictionary *)message;
- (void) sendMessage: (NSDictionary *)message;
- (void) requestTimeout: (NSNumber *)identifier;
@end

static BOOL
YCodeIsExecutableFile (NSString *path)
{
  BOOL directory = NO;
  NSFileManager *manager = [NSFileManager defaultManager];
  return [path isAbsolutePath] &&
         [manager fileExistsAtPath: path isDirectory: &directory] && !directory
         && [manager isExecutableFileAtPath: path];
}

@implementation YCodeLanguageServer
+ (NSString *) executablePath
{
  return
      [self executableForConfiguration: [NSDictionary
                                           dictionaryWithObject: @"clangd"
                                                         forKey: @"Command"]];
}

+ (NSString *) executablePathForPath: (NSString *)path
{
  return
      [self executableForConfiguration: [[[YCodeLanguageRegistry sharedRegistry]
                                           languageForFile: path]
                                           languageServerConfiguration]];
}

+ (NSString *) executableForConfiguration: (NSDictionary *)configuration
{
  NSString *command = [configuration objectForKey: @"Command"];
  if (![command length])
    return nil;
  NSString *mode = [YCodePreferences languageServerMode];
  if ([mode isEqual: @"disabled"])
    return nil;
  if ([mode isEqual: @"custom"] && [command isEqual: @"clangd"])
    {
      NSString *path =
          [[YCodePreferences languageServerPath] stringByExpandingTildeInPath];
      return YCodeIsExecutableFile (path) ? path : nil;
    }
  command = [command stringByExpandingTildeInPath];
  if ([command isAbsolutePath])
    return YCodeIsExecutableFile (command) ? command : nil;
  if (![[command lastPathComponent] isEqual: command])
    return nil;
  NSString *environmentPath =
      [[[NSProcessInfo processInfo] environment] objectForKey: @"PATH"];
#ifdef _WIN32
  NSString *separator = @";",
           *executableName = [[command pathExtension] length]
                                 ? command
                                 : [command stringByAppendingString: @".exe"];
#else
  NSString *separator = @":", *executableName = command;
#endif
  NSEnumerator *directories = [[environmentPath
      componentsSeparatedByString: separator] objectEnumerator];
  NSString *directory;
  while ((directory = [directories nextObject]))
    {
      if (![directory isAbsolutePath])
        continue;
      NSString *path =
          [directory stringByAppendingPathComponent: executableName];
      if (YCodeIsExecutableFile (path))
        return path;
    }
  return nil;
}

+ (NSString *) languageIDForPath: (NSString *)path
{
  NSDictionary *configuration = [[[YCodeLanguageRegistry sharedRegistry]
      languageForFile: path] languageServerConfiguration];
  if (![[configuration objectForKey: @"Command"] length])
    return nil;
  id identifier = [configuration objectForKey: @"LanguageID"];
  return [identifier isKindOfClass: [NSString class]] ? identifier : nil;
}

+ (NSDictionary *) positionForOffset: (NSUInteger)offset inText: (NSString *)text
{
  offset = MIN (offset, [text length]);
  NSUInteger start = 0, line = 0;
  while (start < offset)
    {
      NSUInteger end, contentsEnd;
      [text getLineStart: NULL
                     end: &end
             contentsEnd: &contentsEnd
                forRange: NSMakeRange (start, 0)];
      if (end > offset || end <= start || end == contentsEnd)
        break;
      start = end;
      line++;
    }
  return [NSDictionary
      dictionaryWithObjectsAndKeys: [NSNumber numberWithUnsignedInteger: line],
                                   @"line",
                                   [NSNumber numberWithUnsignedInteger: offset -
                                                                       start],
                                   @"character", nil];
}

+ (NSUInteger) offsetForPosition: (NSDictionary *)position
                         inText: (NSString *)text
{
  if (![position isKindOfClass: [NSDictionary class]])
    return NSNotFound;
  id row = [position objectForKey: @"line"];
  id column = [position objectForKey: @"character"];
  if (![row isKindOfClass: [NSNumber class]]
      || ![column isKindOfClass: [NSNumber class]] || [row doubleValue] < 0 ||
      [column doubleValue] < 0)
    return NSNotFound;
  NSUInteger start = 0, line = 0, requested = [row unsignedIntegerValue];
  while (start < [text length] && line < requested)
    {
      NSUInteger end, contentsEnd;
      [text getLineStart: NULL
                     end: &end
             contentsEnd: &contentsEnd
                forRange: NSMakeRange (start, 0)];
      if (end <= start || end == contentsEnd)
        return NSNotFound;
      start = end;
      line++;
    }
  if (line != requested)
    return NSNotFound;
  NSUInteger contentsEnd;
  [text getLineStart: NULL
                 end: NULL
         contentsEnd: &contentsEnd
            forRange: NSMakeRange (start, 0)];
  return start + MIN ([column unsignedIntegerValue], contentsEnd - start);
}

- (id) initWithDelegate: (id<YCodeLanguageServerDelegate>)delegate
{
  if ((self = [super init]))
    {
      _delegate = delegate;
      _buffer = [NSMutableData new];
      _documents = [NSMutableDictionary new];
      _fileStatus = [NSMutableDictionary new];
      _progress = [NSMutableDictionary new];
      _requests = [NSMutableDictionary new];
      _pending = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  [self stop];
  [_fileStatus release];
  [_progress release];
  RELEASE (_compilationDatabaseDirectory);
  RELEASE (_fallbackFlags);
  RELEASE (_serverConfiguration);
  RELEASE (_buffer);
  RELEASE (_documents);
  RELEASE (_requests);
  RELEASE (_pending);
  [super dealloc];
}

- (BOOL) isRunning
{
  return _task && !_failed && [_task isRunning];
}

- (void) setFallbackFlags: (NSArray *)flags
{
  ASSIGN (_fallbackFlags, flags);
}

- (void) setCompilationDatabaseDirectory: (NSString *)directory
{
  ASSIGN (_compilationDatabaseDirectory, directory);
}

- (void) setServerConfiguration: (NSDictionary *)configuration
{
  NSMutableDictionary *settings = [[configuration mutableCopy] autorelease];
  [settings removeObjectForKey: @"LanguageID"];
  if (![_serverConfiguration isEqual: settings])
    {
      [self stop];
      ASSIGNCOPY (_serverConfiguration, settings);
    }
}

- (BOOL) acceptsPath: (NSString *)path
{
  NSDictionary *configuration = [[[YCodeLanguageRegistry sharedRegistry]
      languageForFile: path] languageServerConfiguration];
  if (!configuration)
    return NO;
  if (!_serverConfiguration)
    return [[configuration objectForKey: @"Command"] isEqual: @"clangd"];
  NSMutableDictionary *settings = [[configuration mutableCopy] autorelease];
  [settings removeObjectForKey: @"LanguageID"];
  return [_serverConfiguration isEqual: settings];
}

- (BOOL) startInDirectory: (NSString *)directory
{
  if ([self isRunning])
    return YES;
  [self stop];
  NSString *executable
      = _serverConfiguration
            ? [[self class] executableForConfiguration: _serverConfiguration]
            : [[self class] executablePath];
  if (!executable)
    return NO;
  _failed = NO;
  _task = [NSTask new];
  [_task setLaunchPath: executable];
  BOOL clangd
      = !_serverConfiguration ||
        [[_serverConfiguration objectForKey: @"Command"] isEqual: @"clangd"];
  NSArray *arguments = [_serverConfiguration objectForKey: @"Arguments"];
  if (!arguments)
    arguments = clangd ? [NSArray arrayWithObjects: @"--background-index",
                                                   @"--use-dirty-headers",
                                                   @"--log=error", nil]
                       : [NSArray array];
  [_task setArguments: arguments];
  _syncKind = 1;
  _openClose = YES;
  _sendSave = YES;
  _saveIncludesText = NO;
  if (![directory isAbsolutePath])
    directory = [[[NSFileManager defaultManager] currentDirectoryPath]
        stringByAppendingPathComponent: directory ?: @""];
  [_task setCurrentDirectoryPath: directory];
  NSPipe *input = [NSPipe pipe], *output = [NSPipe pipe],
         *errors = [NSPipe pipe];
  [_task setStandardInput: input];
  [_task setStandardOutput: output];
  [_task setStandardError: errors];
  _input = RETAIN ([input fileHandleForWriting]);
  _output = RETAIN ([output fileHandleForReading]);
  _errors = RETAIN ([errors fileHandleForReading]);
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  [center addObserver: self
             selector: @selector (readOutput:)
                 name: NSFileHandleReadCompletionNotification
               object: _output];
  [center addObserver: self
             selector: @selector (readErrors:)
                 name: NSFileHandleReadCompletionNotification
               object: _errors];
  [center addObserver: self
             selector: @selector (taskExited:)
                 name: NSTaskDidTerminateNotification
               object: _task];
  NS_DURING
  [_task launch];
  [_output readInBackgroundAndNotify];
  [_errors readInBackgroundAndNotify];
  NS_HANDLER
  [self stop];
  return NO;
  NS_ENDHANDLER
  _writer = [[YCodeLanguageServerWriter alloc] initWithHandle: _input];
  NSDictionary *general =
      [NSDictionary dictionaryWithObject: [NSArray arrayWithObject: @"utf-16"]
                                  forKey: @"positionEncodings"];
  NSDictionary *parameters = [NSDictionary
      dictionaryWithObjectsAndKeys:
          [NSNumber
              numberWithInt: [[NSProcessInfo processInfo] processIdentifier]],
          @"processId", [[NSURL fileURLWithPath: directory] absoluteString],
          @"rootUri",
          [NSDictionary dictionaryWithObject: general forKey: @"general"],
          @"capabilities", nil];
  NSMutableDictionary *initialization =
      [NSMutableDictionary dictionaryWithDictionary: parameters];
  NSMutableDictionary *textCapabilities = [NSMutableDictionary
      dictionaryWithObject: [NSDictionary
                               dictionaryWithObject: [NSNumber
                                                        numberWithBool: YES]
                                             forKey: @"versionSupport"]
                    forKey: @"publishDiagnostics"];
  [textCapabilities
      setObject: [NSDictionary
                    dictionaryWithObject:
                        [NSDictionary
                            dictionaryWithObject: [NSNumber numberWithBool: YES]
                                          forKey: @"snippetSupport"]
                                  forKey: @"completionItem"]
         forKey: @"completion"];
  [initialization
      setObject: [NSDictionary
                    dictionaryWithObjectsAndKeys:
                        general, @"general", textCapabilities, @"textDocument",
                        [NSDictionary
                            dictionaryWithObject: [NSNumber numberWithBool: YES]
                                          forKey: @"workDoneProgress"],
                        @"window", nil]
         forKey: @"capabilities"];
  NSMutableDictionary *options = [NSMutableDictionary dictionary];
  if (clangd)
    {
      [options setObject: [NSNumber numberWithBool: YES]
                  forKey: @"clangdFileStatus"];
      if ([_compilationDatabaseDirectory length])
        [options setObject: _compilationDatabaseDirectory
                    forKey: @"compilationDatabasePath"];
      if ([_fallbackFlags count])
        [options setObject: _fallbackFlags forKey: @"fallbackFlags"];
    }
  if ([_serverConfiguration objectForKey: @"InitializationOptions"])
    [options
        addEntriesFromDictionary: [_serverConfiguration
                                     objectForKey: @"InitializationOptions"]];
  [initialization setObject: options forKey: @"initializationOptions"];
  parameters = initialization;
  [self sendMethod: @"initialize"
        parameters: parameters
        identifier: [NSNumber numberWithInt: 0]];
  [self performSelector: @selector (requestTimeout:)
             withObject: [NSNumber numberWithInt: 0]
             afterDelay: 15];
  return YES;
}

- (void) stop
{
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [_writer stop];
  DESTROY (_writer);
  if ([_task isRunning])
    [_task terminate];
  NS_DURING
  [_input closeFile];
  [_output closeFile];
  [_errors closeFile];
  NS_HANDLER
  NS_ENDHANDLER
  DESTROY (_task);
  DESTROY (_input);
  DESTROY (_output);
  DESTROY (_errors);
  [_buffer setLength: 0];
  [_documents removeAllObjects];
  [_requests removeAllObjects];
  [_pending removeAllObjects];
  _ready = NO;
  [_fileStatus removeAllObjects];
  [_progress removeAllObjects];
}

- (void) sendMethod: (NSString *)method
        parameters: (NSDictionary *)parameters
        identifier: (NSNumber *)identifier
{
  if (!_input || _failed)
    return;
  NSMutableDictionary *message = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: @"2.0", @"jsonrpc", method, @"method", nil];
  if (parameters)
    [message setObject: parameters forKey: @"params"];
  if (identifier)
    [message setObject: identifier forKey: @"id"];
  [self sendMessage: message];
}

- (void) sendMessage: (NSDictionary *)message
{
  NSData *body = [NSJSONSerialization dataWithJSONObject: message
                                                 options: 0
                                                   error: NULL];
  if (!body || !_input)
    return;
  NSMutableData *packet = [NSMutableData
      dataWithData: [[NSString stringWithFormat: @"Content-Length: %lu\r\n\r\n",
                                               (unsigned long)[body length]]
                       dataUsingEncoding: NSASCIIStringEncoding]];
  [packet appendData: body];
  [_writer enqueueData: packet];
}

- (void) readErrors: (NSNotification *)notification
{
  if ([[[notification userInfo] objectForKey: NSFileHandleNotificationDataItem]
          length])
    [_errors readInBackgroundAndNotify];
}

- (void) taskExited: (NSNotification *)notification
{
  [self
      fail:
          @"Language server stopped. Use Edit > Restart Code Intelligence to try again."];
}

- (void) fail: (NSString *)message
{
  if (_failed)
    return;
  _failed = YES;
  NSArray *contexts = [[_requests allValues] copy];
  [self stop];
  NSEnumerator *enumerator = [contexts objectEnumerator];
  id context;
  while ((context = [enumerator nextObject]))
    [_delegate languageServer: self
           receivedDefinition: nil
                      context: context
                        error: message];
  [contexts release];
}

- (void) requestTimeout: (NSNumber *)identifier
{
  if ([identifier integerValue] == 0)
    {
      [self
          fail:
              @"Language server initialization timed out. Check the executable in Preferences > Editor."];
      return;
    }
  id context = [[_requests objectForKey: identifier] retain];
  [_requests removeObjectForKey: identifier];
  if (context)
    {
      [self sendMethod: @"$/cancelRequest"
            parameters: [NSDictionary dictionaryWithObject: identifier
                                                   forKey: @"id"]
            identifier: nil];
      [_delegate
              languageServer: self
          receivedDefinition: nil
                     context: context
                       error:
                           @"Code intelligence request timed out. The language server may still be indexing this project."];
    }
  [context release];
}

- (void) readOutput: (NSNotification *)notification
{
  NSData *data =
      [[notification userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if (![data length])
    {
      [self
          fail:
              @"Language server disconnected. Use Edit > Restart Code Intelligence to try again."];
      return;
    }
  [_buffer appendData: data];
  NSData *separator = [@"\r\n\r\n" dataUsingEncoding: NSASCIIStringEncoding];
  while ([_buffer length])
    {
      NSRange boundary =
          [_buffer rangeOfData: separator
                       options: 0
                         range: NSMakeRange (0, [_buffer length])];
      if (boundary.location == NSNotFound)
        {
          if ([_buffer length] > 8192)
            [self fail: @"Invalid language server message header."];
          break;
        }
      NSString *header = AUTORELEASE ([[NSString alloc]
          initWithData: [_buffer
                           subdataWithRange: NSMakeRange (0, boundary.location)]
              encoding: NSASCIIStringEncoding]);
      NSEnumerator *lines =
          [[header componentsSeparatedByString: @"\r\n"] objectEnumerator];
      NSString *line;
      NSInteger length = -1;
      while ((line = [lines nextObject]))
        if ([[line lowercaseString] hasPrefix: @"content-length:"])
          {
            NSScanner *scanner =
                [NSScanner scannerWithString: [line substringFromIndex: 15]];
            if (![scanner scanInteger: &length] || ![scanner isAtEnd])
              length = -1;
          }
      if (length < 0 || length > 32 * 1024 * 1024)
        {
          [self fail: @"Invalid language server message length."];
          return;
        }
      NSUInteger start = NSMaxRange (boundary);
      if ([_buffer length] - start < (NSUInteger)length)
        break;
      NSData *body = [_buffer subdataWithRange: NSMakeRange (start, length)];
      [_buffer replaceBytesInRange: NSMakeRange (0, start + length)
                         withBytes: NULL
                            length: 0];
      id message = [NSJSONSerialization JSONObjectWithData: body
                                                   options: 0
                                                     error: NULL];
      if (![message isKindOfClass: [NSDictionary class]])
        {
          [self fail: @"Invalid JSON received from the language server."];
          return;
        }
      [self receiveMessage: message];
      if (_failed)
        return;
    }
  if (_output)
    [_output readInBackgroundAndNotify];
}

- (void) receiveMessage: (NSDictionary *)message
{
  NSNumber *identifier = [message objectForKey: @"id"];
  if ([message objectForKey: @"method"])
    {
      if ([[message objectForKey: @"method"]
              isEqual: @"window/workDoneProgress/create"]
          && identifier)
        {
          [self
              sendMessage: [NSDictionary
                              dictionaryWithObjectsAndKeys: @"2.0", @"jsonrpc",
                                                           identifier, @"id",
                                                           [NSNull null],
                                                           @"result", nil]];
          return;
        }
      if ([[message objectForKey: @"method"] isEqual: @"$/progress"])
        {
          id params = [message objectForKey: @"params"];
          if (![params isKindOfClass: [NSDictionary class]])
            return;
          id token = [params objectForKey: @"token"],
             value = [params objectForKey: @"value"];
          if ((![token isKindOfClass: [NSString class]]
               && ![token isKindOfClass: [NSNumber class]])
              || ![value isKindOfClass: [NSDictionary class]])
            return;
          if ([[value objectForKey: @"kind"] isEqual: @"end"])
            [_progress removeObjectForKey: token];
          else
            {
              id title = [value objectForKey: @"title"] ?: [_progress objectForKey: token] ?: @"Indexing";
              if ([title isKindOfClass: [NSString class]])
                [_progress setObject: title forKey: token];
            }
          return;
        }
      if ([[message objectForKey: @"method"]
              isEqual: @"textDocument/clangd.fileStatus"])
        {
          id params = [message objectForKey: @"params"];
          if ([params isKindOfClass: [NSDictionary class]] &&
              [[params objectForKey: @"uri"] isKindOfClass: [NSString class]] &&
              [[params objectForKey: @"state"] isKindOfClass: [NSString class]])
            [_fileStatus setObject: [params objectForKey: @"state"]
                            forKey: [params objectForKey: @"uri"]];
          return;
        }
      if ([[message objectForKey: @"method"]
              isEqual: @"textDocument/publishDiagnostics"])
        {
          id params = [message objectForKey: @"params"];
          if (![params isKindOfClass: [NSDictionary class]])
            return;
          id uri = [params objectForKey: @"uri"];
          NSDictionary *document = [uri isKindOfClass: [NSString class]]
                                       ? [_documents objectForKey: uri]
                                       : nil;
          id version = [params objectForKey: @"version"];
          id diagnostics = [params objectForKey: @"diagnostics"];
          if (document && [diagnostics isKindOfClass: [NSArray class]]
              && (([version isKindOfClass: [NSNumber class]] &&
                   [version isEqual: [document objectForKey: @"version"]])
                  || (!version && _serverConfiguration
                      && ![[_serverConfiguration objectForKey: @"Command"]
                          isEqual: @"clangd"]))
              && [_delegate respondsToSelector: @selector
                            (languageServer:diagnostics:forPath:text:)])
            [(id)_delegate languageServer: self
                              diagnostics: diagnostics
                                  forPath: [[NSURL URLWithString: uri] path]
                                     text: [document objectForKey: @"text"]];
          return;
        }

      /* We advertise no server-request capabilities. Reply rather than hang. */
      if (identifier)
        [self sendMessage: [NSDictionary
                              dictionaryWithObjectsAndKeys:
                                  @"2.0", @"jsonrpc", identifier, @"id",
                                  [NSDictionary
                                      dictionaryWithObjectsAndKeys:
                                          [NSNumber numberWithInt: -32601],
                                          @"code", @"Method not supported",
                                          @"message", nil],
                                  @"error", nil]];
      return;
    }
  if (![identifier isKindOfClass: [NSNumber class]])
    return;
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector (requestTimeout:)
                                             object: identifier];
  if ([identifier integerValue] == 0 && !_ready)
    {
      id result = [message objectForKey: @"result"];
      if (![result isKindOfClass: [NSDictionary class]] ||
          [message objectForKey: @"error"])
        {
          [self fail: @"Language server initialization failed."];
          return;
        }
      id capabilities = [result objectForKey: @"capabilities"];
      NSString *encoding =
          [capabilities isKindOfClass: [NSDictionary class]]
              ? [capabilities objectForKey: @"positionEncoding"]
              : nil;
      if (encoding && ![encoding isEqual: @"utf-16"])
        {
          [self
              fail:
                  @"Language server selected an unsupported position encoding."];
          return;
        }
      id sync = [capabilities isKindOfClass: [NSDictionary class]]
                    ? [capabilities objectForKey: @"textDocumentSync"]
                    : nil;
      if ([sync isKindOfClass: [NSNumber class]])
        _syncKind = [sync integerValue];
      else if ([sync isKindOfClass: [NSDictionary class]])
        {
          _syncKind = [[sync objectForKey: @"change"] integerValue];
          _openClose = [[sync objectForKey: @"openClose"] boolValue];
          id save = [sync objectForKey: @"save"];
          _sendSave = [save isKindOfClass: [NSDictionary class]]
                      || ([save respondsToSelector: @selector (boolValue)] &&
                          [save boolValue]);
          _saveIncludesText = [save isKindOfClass: [NSDictionary class]] &&
                              [[save objectForKey: @"includeText"] boolValue];
        }
      _ready = YES;
      [self sendMethod: @"initialized"
            parameters: [NSDictionary dictionary]
            identifier: nil];
      NSEnumerator *documents = [_documents objectEnumerator];
      NSDictionary *document;
      while (_openClose && (document = [documents nextObject]))
        [self sendMethod: @"textDocument/didOpen"
              parameters: [NSDictionary dictionaryWithObject: document
                                                     forKey: @"textDocument"]
              identifier: nil];
      NSArray *pending = [[_pending copy] autorelease];
      [_pending removeAllObjects];
      NSEnumerator *requests = [pending objectEnumerator];
      NSDictionary *request;
      while ((request = [requests nextObject]))
        [self sendMessage: request];
      return;
    }
  id context = [[_requests objectForKey: identifier] retain];
  [_requests removeObjectForKey: identifier];
  id serverError = [message objectForKey: @"error"];
  NSString *errorMessage = [serverError isKindOfClass: [NSDictionary class]]
                               ? [serverError objectForKey: @"message"]
                               : nil;
  if (![errorMessage isKindOfClass: [NSString class]])
    errorMessage
        = @"Language server could not complete this request. Check the project's compiler settings.";
  if (context)
    [_delegate languageServer: self
           receivedDefinition: [message objectForKey: @"result"]
                      context: context
                        error: serverError ? errorMessage : nil];
  [context release];
}

- (void) synchronizePath: (NSString *)path text: (NSString *)text
{
  NSString *language = [[self class] languageIDForPath: path];
  if (!language || ![self acceptsPath: path] || ![self isRunning])
    return;
  NSString *uri = [[NSURL fileURLWithPath: path] absoluteString];
  NSDictionary *old = [_documents objectForKey: uri];
  if ([[old objectForKey: @"text"] isEqual: text])
    return;
  NSNumber *version = [NSNumber numberWithInteger: ++_documentVersion];
  NSDictionary *document = [NSDictionary
      dictionaryWithObjectsAndKeys: uri, @"uri", language, @"languageId",
                                   version, @"version",
                                   [[text copy] autorelease], @"text", nil];
  if (_ready)
    {
      if (!old && _openClose)
        [self sendMethod: @"textDocument/didOpen"
              parameters: [NSDictionary dictionaryWithObject: document
                                                     forKey: @"textDocument"]
              identifier: nil];
      else if (old && _syncKind)
        {
          NSMutableDictionary *change =
              [NSMutableDictionary dictionaryWithObject: text forKey: @"text"];
          if (_syncKind == 2)
            {
              NSString *previous = [old objectForKey: @"text"];
              [change
                  setObject: [NSDictionary
                                dictionaryWithObjectsAndKeys:
                                    [[self class] positionForOffset: 0
                                                             inText: previous],
                                    @"start",
                                    [[self class]
                                        positionForOffset: [previous length]
                                                   inText: previous],
                                    @"end", nil]
                     forKey: @"range"];
            }
          [self
              sendMethod: @"textDocument/didChange"
              parameters: [NSDictionary
                             dictionaryWithObjectsAndKeys:
                                 [NSDictionary
                                     dictionaryWithObjectsAndKeys: uri, @"uri",
                                                                  version,
                                                                  @"version",
                                                                  nil],
                                 @"textDocument",
                                 [NSArray arrayWithObject: change],
                                 @"contentChanges", nil]
              identifier: nil];
        }
    }
  [_documents setObject: document forKey: uri];
}

- (void) closePath: (NSString *)path
{
  NSString *uri = [[NSURL fileURLWithPath: path] absoluteString];
  if (_ready && _openClose && [_documents objectForKey: uri])
    [self sendMethod: @"textDocument/didClose"
          parameters: [NSDictionary
                         dictionaryWithObject: [NSDictionary
                                                  dictionaryWithObject: uri
                                                                forKey: @"uri"]
                                       forKey: @"textDocument"]
          identifier: nil];
  [_documents removeObjectForKey: uri];
}

- (void) savedPath: (NSString *)path
{
  NSString *uri = [[NSURL fileURLWithPath: path] absoluteString];
  NSDictionary *document = [_documents objectForKey: uri];
  if (_ready && _sendSave && document)
    {
      NSMutableDictionary *parameters = [NSMutableDictionary
          dictionaryWithObject: [NSDictionary dictionaryWithObject: uri
                                                           forKey: @"uri"]
                        forKey: @"textDocument"];
      if (_saveIncludesText)
        [parameters setObject: [document objectForKey: @"text"] forKey: @"text"];
      [self sendMethod: @"textDocument/didSave"
            parameters: parameters
            identifier: nil];
    }
}

- (void) definitionForPath: (NSString *)path
                   offset: (NSUInteger)offset
                  context: (id)context
{
  [self requestMethod: @"textDocument/definition"
                 path: path
               offset: offset
              context: context];
}

- (void) requestMethod: (NSString *)method
                 path: (NSString *)path
               offset: (NSUInteger)offset
              context: (id)context
{
  NSString *uri = [[NSURL fileURLWithPath: path] absoluteString];
  NSDictionary *document = [_documents objectForKey: uri];
  if (!document)
    return;
  NSNumber *identifier = [NSNumber numberWithInteger: ++_nextID];
  [_requests setObject: context forKey: identifier];
  NSMutableDictionary *parameters = [NSMutableDictionary
      dictionaryWithObjectsAndKeys:
          [NSDictionary dictionaryWithObject: uri forKey: @"uri"],
          @"textDocument",
          [[self class] positionForOffset: offset
                                   inText: [document objectForKey: @"text"]],
          @"position", nil];
  if ([method isEqual: @"textDocument/rename"] &&
      [context objectForKey: @"newName"])
    [parameters setObject: [context objectForKey: @"newName"] forKey: @"newName"];
  if ([method isEqual: @"textDocument/documentSymbol"])
    [parameters removeObjectForKey: @"position"];
  if ([method isEqual: @"textDocument/references"])
    [parameters
        setObject: [NSDictionary
                      dictionaryWithObject: [NSNumber numberWithBool: YES]
                                    forKey: @"includeDeclaration"]
           forKey: @"context"];
  if (_ready)
    [self sendMethod: method parameters: parameters identifier: identifier];
  else
    [_pending
        addObject: [NSDictionary
                      dictionaryWithObjectsAndKeys: @"2.0", @"jsonrpc",
                                                   identifier, @"id", method,
                                                   @"method", parameters,
                                                   @"params", nil]];
  [self performSelector: @selector (requestTimeout:)
             withObject: identifier
             afterDelay: 30];
}

+ (NSString *) textForSnippet: (NSString *)snippet selection: (NSRange *)selection
{
  if (![snippet isKindOfClass: [NSString class]])
    return nil;
  NSMutableString *text = [NSMutableString string];
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  NSUInteger i = 0, first = NSUIntegerMax;
  NSRange selected = NSMakeRange (NSNotFound, 0), final = selected;
  while (i < [snippet length])
    {
      unichar c = [snippet characterAtIndex: i++];
      if (c == '\\')
        {
          if (i == [snippet length])
            return nil;
          [text appendFormat: @"%C", [snippet characterAtIndex: i++]];
          continue;
        }
      if (c != '$')
        {
          [text appendFormat: @"%C", c];
          continue;
        }
      BOOL braced
          = i < [snippet length] && [snippet characterAtIndex: i] == '{';
      if (braced)
        i++;
      NSUInteger start = i;
      while (i < [snippet length] && [snippet characterAtIndex: i] >= '0' &&
             [snippet characterAtIndex: i] <= '9')
        i++;
      if (i == start)
        return nil;
      NSString *key =
          [snippet substringWithRange: NSMakeRange (start, i - start)];
      NSUInteger number = [key integerValue];
      NSString *value = [values objectForKey: key] ?: @"";
      if (braced)
        {
          if (i >= [snippet length])
            return nil;
          c = [snippet characterAtIndex: i++];
          if (c == ':')
            {
              NSMutableString *placeholder = [NSMutableString string];
              BOOL closed = NO;
              while (i < [snippet length])
                {
                  c = [snippet characterAtIndex: i++];
                  if (c == '}')
                    {
                      closed = YES;
                      break;
                    }
                  if (c == '$' || c == '{')
                    return nil;
                  if (c == '\\')
                    {
                      if (i == [snippet length])
                        return nil;
                      c = [snippet characterAtIndex: i++];
                    }
                  [placeholder appendFormat: @"%C", c];
                }
              if (!closed)
                return nil;
              value = placeholder;
            }
          else if (c != '}')
            return nil;
        }
      NSRange range = NSMakeRange ([text length], [value length]);
      if (number == 0)
        final = range;
      else if (number < first)
        {
          first = number;
          selected = range;
        }
      [values setObject: value forKey: key];
      [text appendString: value];
    }
  if (selected.location == NSNotFound)
    selected = final;
  if (selected.location == NSNotFound)
    selected = NSMakeRange ([text length], 0);
  if (selection)
    *selection = selected;
  return text;
}

- (NSDictionary *) documentVersions
{
  NSMutableDictionary *versions = [NSMutableDictionary dictionary];
  NSEnumerator *e = [_documents keyEnumerator];
  NSString *uri;
  while ((uri = [e nextObject]))
    [versions setObject: [[_documents objectForKey: uri] objectForKey: @"version"]
                 forKey: uri];
  return versions;
}

- (NSString *) statusDescriptionForPath: (NSString *)path
{
  if (_failed)
    return @"Code intelligence disconnected — restart to reconnect.";
  if (![self isRunning])
    return @"Code intelligence is not running.";
  if (!_ready)
    return @"Starting language server…";
  NSString *uri = path ? [[NSURL fileURLWithPath: path] absoluteString] : @"";
  return [NSString
      stringWithFormat: @"Language server: %@ — %lu pending requests\n%@",
                       [_fileStatus objectForKey: uri] ?: @"Ready",
                       (unsigned long)[_requests count],
                       [[_progress allValues] componentsJoinedByString: @", "]];
}

@end
