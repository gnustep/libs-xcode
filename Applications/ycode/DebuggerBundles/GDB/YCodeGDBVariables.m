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

#import "YCodeGDBVariables.h"
#import "YCodeGDBDebugger.h"

@interface YCodeGDBDebugger (VariableFrame)
- (void) updateSelectedFrame: (NSDictionary *)frame;
@end

@implementation YCodeGDBVariables
- (id) initWithDebugger: (YCodeGDBDebugger *)debugger
{
  if ((self = [super init]))
    {
      _debugger = debugger;
      _groups = [NSMutableArray new];
      _requests = [NSMutableDictionary new];
      _objects = [NSMutableArray new];
      _queuedRequests = [NSMutableArray new];
      _token = 1000000;
    }
  return self;
}

- (void) dealloc
{
  [_groups release];
  [_requests release];
  [_objects release];
  [_queuedRequests release];
  [_activeRequest release];
  [_file release];
  [_frameKey release];
  [_watchExpressions release];
  [super dealloc];
}

- (NSArray *) groups
{
  if (![_groups count] && (!_stopped || !_enabled) &&
      [_watchExpressions count])
    {
      NSMutableArray *children = [NSMutableArray array];
      NSEnumerator *e = [_watchExpressions objectEnumerator];
      NSString *expression;
      while ((expression = [e nextObject]))
        [children
            addObject: [NSDictionary
                          dictionaryWithObjectsAndKeys: expression, @"name",
                                                       @"Not stopped",
                                                       @"value", nil]];
      return [NSArray
          arrayWithObject: [NSDictionary
                              dictionaryWithObjectsAndKeys: @"Watches", @"name",
                                                           children,
                                                           @"children", nil]];
    }
  return _stopped && _enabled ? _groups : [NSArray array];
}

- (void) changed
{
  [_debugger notifyChange];
}

- (void) discardQueuedRequests
{
  NSEnumerator *e = [_queuedRequests objectEnumerator];
  NSString *token;
  while ((token = [e nextObject]))
    [_requests removeObjectForKey: token];
  [_queuedRequests removeAllObjects];
}

- (void) sendNextRequest
{
  if (_suspended || _processingRecord || _activeRequest
      || ![_queuedRequests count])
    return;
  _activeRequest = [[_queuedRequests objectAtIndex: 0] copy];
  [_queuedRequests removeObjectAtIndex: 0];
  NSDictionary *request = [_requests objectForKey: _activeRequest];
  if ([[request objectForKey: @"kind"] isEqual: @"value"])
    [_objects
        addObject: [[request objectForKey: @"node"] objectForKey: @"object"]];
  [_debugger command: [request objectForKey: @"command"]];
}

- (void) cancelPendingReads
{
  // Do not send cleanup commands ahead of the user's execution command.
  if ([self hasPendingReads])
    {
      [_frameKey release];
      _frameKey = nil;
    }
  BOOL interrupt = _activeRequest != nil && !_suspended;
  _suspended = YES;
  _generation++;
  [self discardQueuedRequests];
  [_activeRequest release];
  _activeRequest = nil;
  if (interrupt)
    [_debugger interruptVariableRead];
}

- (void) resumeReads
{
  _suspended = NO;
  [self refresh];
  [self sendNextRequest];
}

- (void) request: (NSString *)command
           kind: (NSString *)kind
           node: (NSMutableDictionary *)node
{
  NSString *token =
      [NSString stringWithFormat: @"%lu", (unsigned long)++_token];
  NSMutableDictionary *request = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: kind, @"kind",
                                   [NSNumber
                                       numberWithUnsignedInteger: _generation],
                                   @"generation", nil];
  if (node)
    [request setObject: node forKey: @"node"];
  [_requests setObject: request forKey: token];
  NSString *tagged = [token stringByAppendingString: command];
  if (![kind isEqual: @"delete"])
    {
      [request setObject: tagged forKey: @"command"];
      // Finish local values before the potentially expensive global scan.
      NSUInteger position = [_queuedRequests count];
      if ([kind isEqual: @"value"] && position &&
          [[[_requests objectForKey: [_queuedRequests lastObject]]
              objectForKey: @"kind"] isEqual: @"globals"])
        position--;
      [_queuedRequests insertObject: token atIndex: position];
      [self sendNextRequest];
    }
  else
    [_debugger command: tagged];
}

- (void) clear
{
  _generation++;
  [self discardQueuedRequests];
  [_activeRequest release];
  _activeRequest = nil;
  [_frameKey release];
  _frameKey = nil;
  NSEnumerator *objects = [_objects objectEnumerator];
  NSString *name;
  while ((name = [objects nextObject]) != nil)
    [self request: [@"-var-delete " stringByAppendingString: name]
             kind: @"delete"
             node: nil];
  [_objects removeAllObjects];
  [_groups removeAllObjects];
}

- (void) reset
{
  _generation++;
  _stopped = NO;
  _suspended = NO;
  [self discardQueuedRequests];
  [_activeRequest release];
  _activeRequest = nil;
  [_frameKey release];
  _frameKey = nil;
  [_groups removeAllObjects];
  [_objects removeAllObjects];
  [_requests removeAllObjects];
  [_file release];
  _file = nil;
}

- (NSArray *) watchExpressions
{
  return _watchExpressions ?: [NSArray array];
}

- (void) setWatchExpressions: (NSArray *)expressions
{
  NSMutableArray *valid = [NSMutableArray array];
  NSEnumerator *e = [expressions objectEnumerator];
  id expression;
  while ((expression = [e nextObject]))
    if ([expression isKindOfClass: [NSString class]] && [expression length]
        && ![valid containsObject: expression])
      [valid addObject: expression];
  if ([_watchExpressions isEqual: valid])
    return;
  [self clear];
  [_watchExpressions release];
  _watchExpressions = [valid copy];
  [self refresh];
  [self changed];
}

- (BOOL) hasPendingReads
{
  NSEnumerator *e = [_requests objectEnumerator];
  NSDictionary *request;
  while ((request = [e nextObject]))
    if ([[request objectForKey: @"generation"] unsignedIntegerValue]
            == _generation
        && ![[request objectForKey: @"kind"] isEqual: @"delete"])
      return YES;
  return NO;
}

- (void) indexNodes: (NSArray *)nodes into: (NSMutableDictionary *)index
{
  NSEnumerator *e = [nodes objectEnumerator];
  NSMutableDictionary *node;
  while ((node = [e nextObject]))
    {
      NSString *name = [node objectForKey: @"object"];
      if (name)
        [index setObject: node forKey: name];
      [self indexNodes: [node objectForKey: @"children"] into: index];
    }
}

- (void) refresh
{
  if (_suspended || !_enabled || !_stopped || ![_debugger isReady] ||
      [_debugger isRunning])
    return;
  // Incomplete reads cannot safely be reused after a context change.
  if ([self hasPendingReads])
    [self clear];
  [self request: @"-stack-info-frame" kind: @"frame" node: nil];
}

- (void) setEnabled: (BOOL)enabled
{
  if (_enabled == enabled)
    return;
  _enabled = enabled;
  if (enabled)
    [self refresh];
  else
    {
      [self clear];
      [self changed];
    }
}

- (NSMutableDictionary *) group: (NSString *)name
{
  NSMutableDictionary *group = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: name, @"name", [NSMutableArray array],
                                   @"children", @"", @"value", nil];
  [_groups addObject: group];
  return group;
}

- (void) addVariable: (NSDictionary *)variable
         expression: (NSString *)expression
              group: (NSMutableDictionary *)group
{
  NSMutableDictionary *node = [NSMutableDictionary
      dictionaryWithObjectsAndKeys: [variable objectForKey: @"name"]
                                       ?: expression,
                                   @"name",
                                   [variable objectForKey: @"value"]
                                       ?: @"Loading…",
                                   @"value",
                                   [variable objectForKey: @"type"] ?: @"",
                                   @"type", nil];
  [[group objectForKey: @"children"] addObject: node];
  NSString *name =
      [NSString stringWithFormat: @"yc_var_%lu", (unsigned long)++_token];
  [node setObject: name forKey: @"object"];
  // Floating objects follow the selected thread/frame, including a new
  // invocation of the same function. Fixed objects would retain the old frame.
  [self request: [NSString stringWithFormat: @"-var-create %@ @ %@", name,
                                           [YCodeGDBDebugger quote: expression]]
           kind: @"value"
           node: node];
}

- (void) loadChildren: (NSMutableDictionary *)node
{
  if (_suspended || !_enabled || !_stopped || [_debugger isRunning] ||
      [node objectForKey: @"children"] || ![node objectForKey: @"object"])
    return;
  [node setObject: [NSMutableArray array] forKey: @"children"];
  [self
      request: [NSString
                  stringWithFormat: @"-var-list-children --all-values %@ 0 200",
                                   [node objectForKey: @"object"]]
         kind: @"children"
         node: node];
}

- (BOOL) handleRecord: (NSDictionary *)record
{
  // Keep the slot occupied while processing replies so follow-up work queues.
  BOOL active = [[record objectForKey: @"token"] isEqual: _activeRequest];
  _processingRecord = YES;
  BOOL handled = [self processRecord: record];
  _processingRecord = NO;
  if (active)
    {
      [_activeRequest release];
      _activeRequest = nil;
    }
  [self sendNextRequest];
  return handled;
}

- (BOOL) processRecord: (NSDictionary *)record
{
  NSString *token = [record objectForKey: @"token"];
  NSDictionary *request = token ? [_requests objectForKey: token] : nil;
  NSString *event = [record objectForKey: @"event"];
  if (!request)
    {
      if ([event isEqual: @"running"])
        {
          _stopped = NO;
          if ([self hasPendingReads])
            [self clear];
          else
            _generation++;
          [self changed];
        }
      else if ([event isEqual: @"thread-group-exited"]
               || ([event isEqual: @"stopped"] &&
                   [[record objectForKey: @"reason"] hasPrefix: @"exited"]))
        {
          _stopped = NO;
          [self clear];
          [self changed];
        }
      else if ([event isEqual: @"stopped"])
        {
          _stopped = YES;
          _suspended = NO;
          [self refresh];
          [self sendNextRequest];
        }
      else if (_stopped
               && ([event isEqual: @"done"] ||
                   [event isEqual: @"thread-selected"]))
        {
          [self refresh];
        }
      return NO;
    }
  [request retain];
  [_requests removeObjectForKey: token];
  if ([[request objectForKey: @"generation"] unsignedIntegerValue]
      != _generation)
    {
      [request release];
      return YES;
    }
  NSString *kind = [request objectForKey: @"kind"];
  NSMutableDictionary *node = [request objectForKey: @"node"];
  if ([event isEqual: @"error"])
    {
      if ([kind isEqual: @"update"] || [kind isEqual: @"scope"])
        {
          [self clear];
          [self refresh];
        }
      if (node)
        [node setObject: [record objectForKey: @"msg"] ?: @"Unavailable"
                 forKey: @"value"];
      if ([kind isEqual: @"value"])
        {
          // Retry unavailable expressions on the next refresh.
          [_frameKey release];
          _frameKey = nil;
        }
      if ([kind isEqual: @"frame"])
        {
          [self clear];
          NSMutableDictionary *group = [self group: @"Variables"];
          [group setObject: @"No stopped frame available" forKey: @"value"];
        }
    }
  else if ([kind isEqual: @"frame"])
    {
      NSDictionary *frame = [record objectForKey: @"frame"];
      [_debugger updateSelectedFrame: frame];
      NSArray *key = [NSArray arrayWithObjects:
          [frame objectForKey: @"fullname"] ?: [frame objectForKey: @"file"] ?: @"",
          [frame objectForKey: @"func"] ?: @"",
          [frame objectForKey: @"level"] ?: @"0", nil];
      if ([_frameKey isEqual: key])
        {
          [self request: @"-stack-list-variables --no-values"
                   kind: @"scope"
                   node: nil];
          [request release];
          return YES;
        }
      [self clear];
      _frameKey = [key copy];
      do
        {
          id value = ([frame objectForKey: @"fullname"]
                          ?: [frame objectForKey: @"file"]);
          [value retain];
          [_file release];
          _file = value;
        }
      while (0);
      NSMutableDictionary *watches =
          [_watchExpressions count] ? [self group: @"Watches"] : nil;
      NSEnumerator *e = [_watchExpressions objectEnumerator];
      NSString *expression;
      while ((expression = [e nextObject]))
        [self addVariable: [NSDictionary dictionaryWithObject: expression
                                                      forKey: @"name"]
               expression: expression
                    group: watches];
      NSMutableDictionary *locals = [self group: @"Locals"];
      NSMutableDictionary *globals = [self group: @"Globals (current file)"];
      [self request: @"-stack-list-variables --no-values"
               kind: @"locals"
               node: locals];
      if ([_file length])
        [self request: @"-symbol-info-variables" kind: @"globals" node: globals];
      else
        [globals setObject: @"No source file for this frame" forKey: @"value"];
    }
  else if ([kind isEqual: @"scope"])
    {
      NSMutableArray *names = [NSMutableArray array];
      NSEnumerator *e = [[record objectForKey: @"variables"] objectEnumerator];
      NSDictionary *entry;
      while ((entry = [e nextObject]))
        if ([[entry objectForKey: @"name"] length])
          [names addObject: [entry objectForKey: @"name"]];
      NSMutableArray *oldNames = [NSMutableArray array];
      e = [_groups objectEnumerator];
      while ((entry = [e nextObject]))
        if ([[entry objectForKey: @"name"] isEqual: @"Locals"])
          {
            NSEnumerator *locals =
                [[entry objectForKey: @"children"] objectEnumerator];
            NSDictionary *local;
            while ((local = [locals nextObject]))
              [oldNames addObject: [local objectForKey: @"name"]];
          }
      if ([names isEqual: oldNames])
        [self request: @"-var-update --all-values *" kind: @"update" node: nil];
      else
        {
          [self clear];
          [self refresh];
        }
      [request release];
      return YES;
    }
  else if ([kind isEqual: @"update"])
    {
      BOOL changed = NO;
      NSMutableDictionary *index = [NSMutableDictionary dictionary];
      if ([[record objectForKey: @"changelist"] count])
        [self indexNodes: _groups into: index];
      NSEnumerator *e = [[record objectForKey: @"changelist"] objectEnumerator];
      NSDictionary *entry;
      while ((entry = [e nextObject]))
        {
          NSMutableDictionary *item =
              [index objectForKey: [entry objectForKey: @"name"]];
          if (!item)
            continue;
          // Rebuild on scope/type changes: GDB may have deleted descendants.
          if (([entry objectForKey: @"in_scope"]
               && ![[entry objectForKey: @"in_scope"] isEqual: @"true"])
              || [[entry objectForKey: @"type_changed"] isEqual: @"true"] ||
              [entry objectForKey: @"new_num_children"] ||
              [entry objectForKey: @"new_children"])
            {
              [self clear];
              [self refresh];
              [request release];
              return YES;
            }
          NSString *value = [entry objectForKey: @"value"];
          if (value && ![value isEqual: [item objectForKey: @"value"]])
            {
              [item setObject: value forKey: @"value"];
              changed = YES;
            }
        }
      if (changed)
        [self changed];
      [request release];
      return YES;
    }
  else if ([kind isEqual: @"locals"])
    {
      NSEnumerator *variables =
          [[record objectForKey: @"variables"] objectEnumerator];
      NSDictionary *variable;
      while ((variable = [variables nextObject]) != nil)
        if ([[variable objectForKey: @"name"] length])
          [self addVariable: variable
                 expression: [variable objectForKey: @"name"]
                      group: node];
    }
  else if ([kind isEqual: @"globals"])
    {
      NSEnumerator *files = [[[record objectForKey: @"symbols"]
          objectForKey: @"debug"] objectEnumerator];
      NSDictionary *file;
      while ((file = [files nextObject]) != nil)
        {
          NSString *path = [file objectForKey: @"fullname"]
                               ?: [file objectForKey: @"filename"];
          if (![[path stringByStandardizingPath]
                  isEqual: [_file stringByStandardizingPath]])
            continue;
          NSEnumerator *symbols =
              [[file objectForKey: @"symbols"] objectEnumerator];
          NSDictionary *symbol;
          while ((symbol = [symbols nextObject]) != nil)
            {
              NSString *name = [symbol objectForKey: @"name"];
              if (![name length])
                continue;
              // Qualify by source file so a local with the same name cannot shadow it.
              NSString *quotedFile =
                  [_file stringByReplacingOccurrencesOfString: @"'"
                                                   withString: @"\\'"];
              [self addVariable: symbol
                     expression: [NSString stringWithFormat: @"'%@'::%@",
                                                           quotedFile, name]
                          group: node];
            }
        }
    }
  else if ([kind isEqual: @"value"])
    {
      [node setObject: [record objectForKey: @"value"] ?: @"" forKey: @"value"];
      [node setObject: [record objectForKey: @"valueType"] ?: @""
               forKey: @"type"];
      [node setObject: [record objectForKey: @"numchild"] ?: @"0"
               forKey: @"numchild"];
    }
  else if ([kind isEqual: @"children"])
    {
      NSEnumerator *children =
          [[record objectForKey: @"children"] objectEnumerator];
      NSDictionary *entry;
      while ((entry = [children nextObject]) != nil)
        {
          NSDictionary *child = [entry objectForKey: @"child"] ?: entry;
          NSMutableDictionary *item = [NSMutableDictionary
              dictionaryWithObjectsAndKeys: [child objectForKey: @"exp"] ?: @"",
                                           @"name",
                                           [child objectForKey: @"value"]
                                               ?: @"",
                                           @"value",
                                           [child objectForKey: @"type"] ?: @"",
                                           @"type",
                                           [child objectForKey: @"numchild"]
                                               ?: @"0",
                                           @"numchild", nil];
          if ([child objectForKey: @"name"])
            [item setObject: [child objectForKey: @"name"] forKey: @"object"];
          [[node objectForKey: @"children"] addObject: item];
        }
      if ([[record objectForKey: @"has_more"] boolValue])
        [[node objectForKey: @"children"]
            addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
                                               @"…", @"name",
                                               @"First 200 children shown",
                                               @"value", nil]];
    }
  if (![kind isEqual: @"delete"])
    [self changed];
  [request release];
  return YES;
}

@end
