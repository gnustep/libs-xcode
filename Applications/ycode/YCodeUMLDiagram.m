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

#import "YCodeUMLDiagram.h"
#import "YCodeProject.h"
#import "YCodeProjectNavigatorController.h"
#import "YCodeWorkspace.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"

/* Work on source text, including unsaved edits. No compilation, project
   scripts or installed SDK are required to explore a class hierarchy. */
static NSArray *
YCMatches (NSString *pattern, NSString *text)
{
  NSRegularExpression *regex =
      [NSRegularExpression regularExpressionWithPattern: pattern
                                                options: 0
                                                  error: NULL];
  return [regex matchesInString: text
                        options: 0
                          range: NSMakeRange (0, [text length])];
}

static NSString *
YCPart (NSString *text, NSTextCheckingResult *match, NSUInteger index)
{
  NSRange range = [match rangeAtIndex: index];
  return range.location == NSNotFound ? nil : [text substringWithRange: range];
}

static NSString *
YCCompact (NSString *text)
{
  NSMutableArray *parts = [NSMutableArray array];
  NSEnumerator *words = [[text
      componentsSeparatedByCharactersInSet:
          [NSCharacterSet whitespaceAndNewlineCharacterSet]] objectEnumerator];
  NSString *word;
  while ((word = [words nextObject]))
    if ([word length])
      [parts addObject: word];
  return [parts componentsJoinedByString: @" "];
}

static void
YCAddUnique (NSMutableArray *list, NSString *value)
{
  if ([value length] && ![list containsObject: value])
    [list addObject: value];
}

/* Collect names before resolving them, since definitions can occur in
   later files. Only pointer types identify class references here. */
static void
YCReferences (NSMutableArray *names, NSString *declaration)
{
  if ([declaration rangeOfString: @"*"].location == NSNotFound)
    return;
  NSEnumerator *matches =
      [YCMatches (@"\\b([A-Za-z_]\\w*)(?=\\s*(?:<[^<>]*>\\s*)?\\*)",
                  declaration) objectEnumerator];
  NSTextCheckingResult *match;
  while ((match = [matches nextObject]))
    YCAddUnique (names, YCPart (declaration, match, 1));
}

static void
YCField (NSDictionary *type, NSString *field)
{
  YCAddUnique ([type objectForKey: @"fields"], YCCompact (field));
  YCReferences ([type objectForKey: @"associations"], field);
}

static void
YCMembers (NSMutableDictionary *type, NSString *body)
{
  NSTextCheckingResult *ivars =
      [YCMatches (@"^\\s*\\{([^{}]*)\\}", body) firstObject];
  if (ivars)
    {
      NSString *fields = YCPart (body, ivars, 1);
      NSEnumerator *items =
          [[fields componentsSeparatedByString: @";"] objectEnumerator];
      NSString *field;
      while ((field = [items nextObject]))
        YCField (type, field);
    }
  NSEnumerator *props =
      [YCMatches (@"@property\\s*(?:\\([^)]*\\))?\\s*([^;{}]+);", body)
          objectEnumerator];
  NSTextCheckingResult *item;
  while ((item = [props nextObject]))
    YCField (type, YCPart (body, item, 1));

  NSEnumerator *methods = [YCMatches (
      @"(?:^|[;{}\\n])\\s*([-+])\\s*\\(([^()]+)\\)\\s*([A-Za-z_]\\w*[^;{}]*)",
      body) objectEnumerator];
  while ((item = [methods nextObject]))
    {
      NSString *signature = YCPart (body, item, 3);
      NSMutableArray *dependencies = [type objectForKey: @"dependencies"];
      YCReferences (dependencies, YCPart (body, item, 2));
      NSEnumerator *arguments =
          [YCMatches (@":\\s*\\(([^()]*)\\)", signature) objectEnumerator];
      NSTextCheckingResult *argument;
      while ((argument = [arguments nextObject]))
        YCReferences (dependencies, YCPart (signature, argument, 1));
      NSMutableString *selector = [NSMutableString string];
      NSEnumerator *parts =
          [YCMatches (@"\\b([A-Za-z_]\\w*)\\s*:", signature) objectEnumerator];
      NSTextCheckingResult *part;
      while ((part = [parts nextObject]))
        [selector appendFormat: @"%@:", YCPart (signature, part, 1)];
      if (![selector length])
        [selector
            appendString: [[YCCompact (signature)
                             componentsSeparatedByString: @" "] firstObject]];
      YCAddUnique (
          [type objectForKey: @"methods"],
          [NSString stringWithFormat: @"%@ (%@) %@", YCPart (body, item, 1),
                                     YCCompact (YCPart (body, item, 2)),
                                     selector]);
    }
}

static void
YCScan (NSMutableDictionary *types, NSString *source, NSString *path)
{
  /* Mask literals, directives and comments before finding declaration
     boundaries. Preserve UTF-16 offsets for source navigation. */
  if ([source rangeOfString: @"@interface"].location == NSNotFound &&
      [source rangeOfString: @"@implementation"].location == NSNotFound &&
      [source rangeOfString: @"@protocol"].location == NSNotFound)
    return;
  NSMutableString *text = [NSMutableString stringWithString: source];
  NSArray *ignored = YCMatches (
      @"(?m)^[ \\t]*#(?:\\\\\\r?\\n|[^\\n])*|//[^\\n]*|/\\*[\\s\\S]*?\\*/|\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*'",
      source);
  NSEnumerator *items = [ignored reverseObjectEnumerator];
  NSTextCheckingResult *match;
  while ((match = [items nextObject]))
    {
      NSRange r = [match range];
      [text replaceCharactersInRange: r
                          withString: [@"" stringByPaddingToLength: r.length
                                                       withString: @" "
                                                  startingAtIndex: 0]];
    }
  NSArray *starts = YCMatches (
      @"@(interface|implementation|protocol)\\s+([A-Za-z_]\\w*)\\b(?!\\s*[,;])(?:\\s*\\(([^)]*)\\))?(?:\\s*:\\s*([A-Za-z_]\\w*))?(?:\\s*<([^>]+)>)?|@end\\b",
      text);
  NSUInteger i;
  for (i = 0; i < [starts count]; i++)
    {
      match = [starts objectAtIndex: i];
      NSString *kind = YCPart (text, match, 1);
      if (!kind)
        continue;
      NSString *name = YCPart (text, match, 2);
      BOOL protocol = [kind isEqual: @"protocol"];
      NSString *key
          = protocol ? [NSString stringWithFormat: @"<%@>", name] : name;
      NSMutableDictionary *type = [types objectForKey: key];
      if (!type)
        {
          type = [NSMutableDictionary
              dictionaryWithObjectsAndKeys: [NSMutableArray array], @"methods",
                                           [NSMutableArray array], @"fields",
                                           [NSMutableArray array],
                                           @"protocols",
                                           [NSMutableArray array],
                                           @"associations",
                                           [NSMutableArray array],
                                           @"dependencies", nil];
          [types setObject: type forKey: key];
        }
      if (![type objectForKey: @"path"]
          || (![kind isEqual: @"implementation"] && !YCPart (text, match, 3)))
        {
          [type setObject: path forKey: @"path"];
          [type setObject: [NSValue valueWithRange: [match rangeAtIndex: 2]]
                   forKey: @"range"];
        }
      NSString *parent = YCPart (text, match, 4);
      if (parent)
        [type setObject: parent forKey: @"parent"];
      NSString *adopted = YCPart (text, match, 5);
      NSEnumerator *names =
          [[adopted componentsSeparatedByString: @","] objectEnumerator];
      NSString *entry;
      while ((entry = [names nextObject]))
        YCAddUnique ([type objectForKey: @"protocols"], YCCompact (entry));
      NSUInteger start = NSMaxRange ([match range]);
      NSUInteger end = i + 1 < [starts count]
                           ? [[starts objectAtIndex: i + 1] range].location
                           : [text length];
      YCMembers (type,
                 [text substringWithRange: NSMakeRange (start, end - start)]);
    }
}

@interface YCodeUMLDiagram (Navigation)
- (void) openType: (NSString *)key;
@end

@interface YCodeUMLCanvas : NSView
{
  YCodeUMLDiagram *_owner;
  NSMutableDictionary *_frames;
  NSMutableDictionary *_links;
  NSMutableDictionary *_references;
  NSMutableDictionary *_lines;
  NSSize _size;
  NSPoint _offset;
}

- (id) initWithOwner: (YCodeUMLDiagram *)owner;
- (void) arrange: (NSDictionary *)types
           focus: (NSString *)focus
         members: (BOOL)members
    associations: (BOOL)associations
    dependencies: (BOOL)dependencies;
- (void) zoom: (CGFloat)scale;
- (NSString *) svg;
@end

static NSColor *
YCInk (CGFloat r, CGFloat g, CGFloat b)
{
  return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1];
}

static NSDictionary *
YCStyle (BOOL title, NSColor *color)
{
  return [NSDictionary
      dictionaryWithObjectsAndKeys: title ? [NSFont boldSystemFontOfSize: 14]
                                         : [NSFont systemFontOfSize: 12],
                                   NSFontAttributeName, color,
                                   NSForegroundColorAttributeName, nil];
}

static NSString *
YCXML (NSString *value)
{
  value = [value stringByReplacingOccurrencesOfString: @"&"
                                           withString: @"&amp;"];
  value = [value stringByReplacingOccurrencesOfString: @"<" withString: @"&lt;"];
  return [value stringByReplacingOccurrencesOfString: @">" withString: @"&gt;"];
}

/* Leave five tracks between boxes, with clearance for arrowheads. */
enum
{
  YCSpacing = 12,
  YCGutter = 6 * YCSpacing,
  YCReach = YCGutter - YCSpacing
};

/* Try well separated tracks first. A track can serve disjoint spans.
   When every track is occupied, minimize the length drawn over other
   lines. Store each interval as a pair of coordinates. */
static CGFloat
YCTrack (NSMutableDictionary *tracks, CGFloat origin, CGFloat extent,
         CGFloat a, CGFloat b)
{
  CGFloat low = MIN (a, b), high = MAX (a, b);
  CGFloat best = CGFLOAT_MAX;
  NSNumber *choice = nil;
  CGFloat step = extent < 0 ? -YCSpacing : YCSpacing;
  CGFloat offset;
  /* Only try halfway between tracks if all full spacings are taken. */
  int pass;
  for (pass = 0; pass < 2 && best > 0; pass++)
    {
      for (offset = pass ? 1.5 * step : step;
           fabs (offset) <= fabs (extent) - 10; offset += step)
        {
          NSNumber *key = [NSNumber numberWithDouble: origin + offset];
          NSEnumerator *items = [[tracks objectForKey: key] objectEnumerator];
          NSValue *value;
          CGFloat overlap = 0;
          while ((value = [items nextObject]))
            {
              NSPoint span = [value pointValue];
              overlap += MAX (0, MIN (span.y, high) - MAX (span.x, low));
            }
          if (overlap < best)
            {
              choice = key;
              best = overlap;
              if (best == 0)
                break;
            }
        }
    }
  NSMutableArray *spans = [tracks objectForKey: choice];
  if (!spans)
    {
      spans = [NSMutableArray array];
      [tracks setObject: spans forKey: choice];
    }
  [spans addObject: [NSValue valueWithPoint: NSMakePoint (low, high)]];
  return [choice doubleValue];
}

static void
YCDrawReference (NSRect from, NSRect to, NSString *kind, NSMutableString *svg,
                 NSMutableDictionary *horizontal,
                 NSMutableDictionary *vertical)
{
  BOOL dashed = [kind isEqual: @"dependency"];
  BOOL forward
      = NSMinX (from) < NSMinX (to)
        || (NSMinX (from) == NSMinX (to) && NSMinY (from) < NSMinY (to));
  CGFloat side = forward ? 1 : -1;
  CGFloat entry = NSMinX (from) == NSMinX (to) ? side : -side;
  CGFloat start = forward ? NSMaxX (from) : NSMinX (from);
  CGFloat end = entry > 0 ? NSMaxX (to) : NSMinX (to);
  BOOL distant = fabs (start - end) > YCGutter + 0.5;
  BOOL straight = !distant && NSMinY (from) == NSMinY (to);
  CGFloat available
      = straight ? MIN (NSHeight (from), NSHeight (to)) : NSHeight (from);
  CGFloat y = YCTrack (horizontal, NSMinY (from), available, start,
                       straight ? end : start + side * YCReach);
  CGFloat tip = straight ? y
                         : YCTrack (horizontal, NSMinY (to), NSHeight (to),
                                    end, end + entry * YCReach);
  CGFloat first = side > 0 ? start : start - YCGutter;
  CGFloat last = entry > 0 ? end : end - YCGutter;
  NSPoint points[6];
  NSUInteger count = 0, i;
  points[count++] = NSMakePoint (start, y);
  if (distant)
    {
      /* Reserve through the outermost possible bends in both gutters. */
      CGFloat lane = YCTrack (horizontal, NSMinY (to), -YCGutter,
                              MIN (first, last) + YCSpacing,
                              MAX (first, last) + YCReach);
      CGFloat out = YCTrack (vertical, first, YCGutter, y, lane);
      CGFloat inX = YCTrack (vertical, last, YCGutter, lane, tip);
      points[count++] = NSMakePoint (out, y);
      points[count++] = NSMakePoint (out, lane);
      points[count++] = NSMakePoint (inX, lane);
      points[count++] = NSMakePoint (inX, tip);
    }
  else if (!straight)
    {
      CGFloat bend = YCTrack (vertical, first, YCGutter, y, tip);
      points[count++] = NSMakePoint (bend, y);
      points[count++] = NSMakePoint (bend, tip);
    }
  points[count++] = NSMakePoint (end, tip);
  NSPoint a = NSMakePoint (end + entry * 9, tip - 5);
  NSPoint b = NSMakePoint (a.x, tip + 5);
  if (svg)
    {
      [svg
          appendFormat:
              @"<g class=\"%@\" stroke=\"%@\" fill=\"none\" stroke-width=\"1.5\"><polyline points=\"",
              kind, dashed ? @"#a35418" : @"#7446a0"];
      for (i = 0; i < count; i++)
        [svg appendFormat: @"%g,%g ", points[i].x, points[i].y];
      [svg appendFormat: @"\"%@/><path d=\"M %g %g L %g %g L %g %g\"/></g>\n",
                        dashed ? @" stroke-dasharray=\"6 4\"" : @"", a.x, a.y,
                        end, tip, b.x, b.y];
      return;
    }
  [(dashed ? YCInk (0.64, 0.33, 0.09) : YCInk (0.45, 0.27, 0.63)) setStroke];
  NSBezierPath *edge = [NSBezierPath bezierPath];
  [edge setLineWidth: 1.5];
  [edge moveToPoint: points[0]];
  for (i = 1; i < count; i++)
    [edge lineToPoint: points[i]];
  if (dashed)
    {
      CGFloat pattern[] = { 6, 4 };
      [edge setLineDash: pattern count: 2 phase: 0];
    }
  [edge stroke];
  NSBezierPath *arrow = [NSBezierPath bezierPath];
  [arrow setLineWidth: 1.5];
  [arrow moveToPoint: a];
  [arrow lineToPoint: NSMakePoint (end, tip)];
  [arrow lineToPoint: b];
  [arrow stroke];
}

/* Exchanging adjacent boxes reverses only the order of their own links.
   Count inversions at the other end of each pair connecting the same two
   rows. Shared endpoints do not cross. Break ties by shortening references
   within the row, where a longer span requires a detour around more boxes. */
static BOOL
YCShouldSwap (NSString *left, NSString *right, NSDictionary *neighbors,
              NSDictionary *positions)
{
  NSPoint here = [[positions objectForKey: left] pointValue];
  NSArray *a = [neighbors objectForKey: left];
  NSArray *b = [neighbors objectForKey: right];
  NSInteger crossings = 0, shorter = 0;
  NSUInteger i, j;
  for (i = 0; i < [a count]; i++)
    {
      NSValue *value = [positions objectForKey: [a objectAtIndex: i]];
      if (!value)
        continue; /* Outside the focused diagram. */
      NSPoint p = [value pointValue];
      if (p.y == here.y)
        {
          if (p.x != here.x + 1)
            shorter += p.x > here.x ? 1 : -1;
          continue;
        }
      for (j = 0; j < [b count]; j++)
        {
          NSValue *other = [positions objectForKey: [b objectAtIndex: j]];
          if (other)
            {
              NSPoint q = [other pointValue];
              if (p.y == q.y && p.x != q.x)
                crossings += p.x > q.x ? 1 : -1;
            }
        }
    }
  if (crossings)
    return crossings > 0;
  for (j = 0; j < [b count]; j++)
    {
      NSValue *value = [positions objectForKey: [b objectAtIndex: j]];
      if (value)
        {
          NSPoint q = [value pointValue];
          if (q.y == here.y && q.x != here.x)
            shorter += q.x < here.x ? 1 : -1;
        }
    }
  return shorter > 0;
}

static NSArray *
YCOrderRows (NSArray *rows, NSDictionary *neighbors)
{
  NSMutableDictionary *positions = [NSMutableDictionary dictionary];
  NSMutableArray *ordered = [NSMutableArray array];
  NSUInteger i, j, pass;
  for (i = 0; i < [rows count]; i++)
    {
      NSArray *row = [rows objectAtIndex: i];
      [ordered addObject: [NSMutableArray arrayWithArray: row]];
      for (j = 0; j < [row count]; j++)
        [positions setObject: [NSValue valueWithPoint: NSMakePoint (j, i)]
                      forKey: [row objectAtIndex: j]];
    }

  /* Alternate directions so boxes can travel either way in one sweep.
     Bound the work on wide hierarchies during interactive refreshes. */
  for (pass = 0; pass < 16; pass++)
    {
      BOOL changed = NO;
      for (i = 0; i < [ordered count]; i++)
        {
          NSMutableArray *row =
              [ordered objectAtIndex: pass % 2 ? [ordered count] - i - 1 : i];
          for (j = 1; j < [row count]; j++)
            {
              NSUInteger index = pass % 2 ? [row count] - j : j;
              NSString *left = [row objectAtIndex: index - 1];
              NSString *right = [row objectAtIndex: index];
              if (YCShouldSwap (left, right, neighbors, positions))
                {
                  NSValue *position = RETAIN ([positions objectForKey: left]);
                  [positions setObject: [positions objectForKey: right]
                                forKey: left];
                  [positions setObject: position forKey: right];
                  RELEASE (position);
                  [row exchangeObjectAtIndex: index - 1
                           withObjectAtIndex: index];
                  changed = YES;
                }
            }
        }
      if (!changed)
        break;
    }
  return ordered;
}

@implementation YCodeUMLCanvas
- (id) initWithOwner: (YCodeUMLDiagram *)owner
{
  if ((self = [super initWithFrame: NSZeroRect]))
    {
      _owner = owner;
      _frames = [NSMutableDictionary new];
      _references = [NSMutableDictionary new];
      _links = [NSMutableDictionary new];
      _lines = [NSMutableDictionary new];
    }
  return self;
}

- (void) dealloc
{
  RELEASE (_frames);
  RELEASE (_links);
  RELEASE (_references);
  RELEASE (_lines);
  [super dealloc];
}

- (BOOL) isFlipped
{
  return YES;
}

- (void) zoom: (CGFloat)scale
{
  NSSize visible = [[self enclosingScrollView] contentSize];
  NSSize extent = NSMakeSize (MAX (visible.width / scale, _size.width),
                              MAX (visible.height / scale, _size.height));
  NSPoint offset = NSMakePoint (floor ((extent.width - _size.width) / 2),
                                floor ((extent.height - _size.height) / 2));
  NSEnumerator *keys = [[_frames allKeys] objectEnumerator];
  NSString *key;
  while ((key = [keys nextObject]))
    {
      NSRect box = [[_frames objectForKey: key] rectValue];
      box = NSOffsetRect (box, offset.x - _offset.x, offset.y - _offset.y);
      [_frames setObject: [NSValue valueWithRect: box] forKey: key];
    }
  _offset = offset;
  [self setFrameSize: NSMakeSize (extent.width * scale, extent.height * scale)];
  [self setBoundsSize: extent];
  [self setNeedsDisplay: YES];
}

/* Pack separate hierarchies independently so a large project of unrelated
   classes does not become a single very wide row. */
- (void) arrange: (NSDictionary *)types
           focus: (NSString *)focus
         members: (BOOL)members
    associations: (BOOL)associations
    dependencies: (BOOL)dependencies
{
  [_frames removeAllObjects];
  [_lines removeAllObjects];
  [_links removeAllObjects];
  [_references removeAllObjects];
  NSArray *keys =
      [[types allKeys] sortedArrayUsingSelector: @selector (compare:)];
  NSMutableDictionary *neighbors = [NSMutableDictionary dictionary];
  NSEnumerator *items = [keys objectEnumerator];
  NSString *key;
  while ((key = [items nextObject]))
    [neighbors setObject: [NSMutableArray array] forKey: key];
  items = [keys objectEnumerator];
  while ((key = [items nextObject]))
    {
      NSDictionary *type = [types objectForKey: key];
      NSString *parent = [type objectForKey: @"parent"];
      NSMutableArray *links = [NSMutableArray array];
      NSMutableArray *lines = [NSMutableArray array];
      if (parent && [types objectForKey: parent])
        [links addObject: parent];
      else if (parent)
        [lines addObject: [@"extends " stringByAppendingString: parent]];
      NSEnumerator *protocols =
          [[type objectForKey: @"protocols"] objectEnumerator];
      NSString *name;
      while ((name = [protocols nextObject]))
        {
          NSString *target = [NSString stringWithFormat: @"<%@>", name];
          if ([types objectForKey: target])
            [links addObject: target];
          else
            [lines addObject: target];
        }
      [_links setObject: links forKey: key];
      /* References affect grouping and focus, never inheritance order.
         Prefer an association when both kinds connect the same pair. */
      NSMutableDictionary *references = [NSMutableDictionary dictionary];
      if (dependencies)
        {
          NSEnumerator *uses =
              [[type objectForKey: @"dependencies"] objectEnumerator];
          while ((name = [uses nextObject]))
            if (![name isEqual: key] && [types objectForKey: name])
              [references setObject: @"dependency" forKey: name];
        }
      if (associations)
        {
          NSEnumerator *fields =
              [[type objectForKey: @"associations"] objectEnumerator];
          while ((name = [fields nextObject]))
            if (![name isEqual: key] && [types objectForKey: name])
              [references setObject: @"association" forKey: name];
        }
      [_references setObject: references forKey: key];
      NSArray *other =
          [[references allKeys] sortedArrayUsingSelector: @selector (compare:)];
      NSArray *targets = [links arrayByAddingObjectsFromArray: other];
      NSEnumerator *parents = [targets objectEnumerator];
      while ((name = [parents nextObject]))
        {
          [[neighbors objectForKey: key] addObject: name];
          [[neighbors objectForKey: name] addObject: key];
        }
      if (members)
        {
          [lines addObjectsFromArray: [type objectForKey: @"fields"]];
          if ([[type objectForKey: @"methods"] count])
            {
              [lines addObject: @""];
              [lines addObjectsFromArray: [type objectForKey: @"methods"]];
            }
        }
      [_lines setObject: lines forKey: key];
    }
  NSMutableArray *remaining = [NSMutableArray arrayWithArray: keys];
  if (focus)
    {
      [remaining setArray: [[NSSet setWithArray: [neighbors objectForKey: focus]]
                              allObjects]];
      YCAddUnique (remaining, focus);
      [remaining sortUsingSelector: @selector (compare:)];
    }
  CGFloat x = 28, y = 28, bottom = 28, right = 28;
  while ([remaining count])
    {
      NSMutableArray *group =
          [NSMutableArray arrayWithObject: [remaining firstObject]];
      [remaining removeObject: [group firstObject]];
      NSUInteger i;
      for (i = 0; i < [group count]; i++)
        {
          items = [[neighbors objectForKey: [group objectAtIndex: i]]
              objectEnumerator];
          while ((key = [items nextObject]))
            if ([remaining containsObject: key])
              {
                [group addObject: key];
                [remaining removeObject: key];
              }
        }
      NSMutableDictionary *local = [NSMutableDictionary dictionary];
      BOOL referenced = NO;
      CGFloat width = 252;
      items = [group objectEnumerator];
      while ((key = [items nextObject]))
        {
          if ([[_references objectForKey: key] count])
            referenced = YES;
          NSMutableArray *edges =
              [NSMutableArray arrayWithArray: [_links objectForKey: key]];
          if (focus)
            {
              [edges removeAllObjects];
              NSEnumerator *parents =
                  [[_links objectForKey: key] objectEnumerator];
              NSString *parent;
              while ((parent = [parents nextObject]))
                if ([group containsObject: parent])
                  [edges addObject: parent];
            }
          [local setObject: edges forKey: key];
          width = MAX (
              width,
              [key sizeWithAttributes: YCStyle (YES, [NSColor blackColor])]
                      .width
                  + 32);
          NSEnumerator *lines = [[_lines objectForKey: key] objectEnumerator];
          NSString *line;
          while ((line = [lines nextObject]))
            width = MAX (
                width,
                [line sizeWithAttributes: YCStyle (NO, [NSColor blackColor])]
                        .width
                    + 28);
        }
      NSArray *rows
          = YCWaves (group, local) ?: [NSArray arrayWithObject: group];
      /* Wrap groups of peers without introducing artificial parent links. */
      if ([rows count] == 1 && [group count] > 3)
        {
          NSMutableArray *wrapped = [NSMutableArray array];
          for (i = 0; i < [group count]; i += 3)
            {
              NSRange range = NSMakeRange (i, MIN (3, [group count] - i));
              [wrapped addObject: [group subarrayWithRange: range]];
            }
          rows = wrapped;
        }
      rows = YCOrderRows (rows, neighbors);
      CGFloat gap = referenced ? YCGutter : 28;
      CGFloat rowGap = referenced ? YCGutter : 68;
      /* Outer columns and the first row can also carry detours. */
      CGFloat padding = referenced ? YCReach - 10 : 0;
      CGFloat span = 0;
      NSEnumerator *levels = [rows objectEnumerator];
      NSArray *row;
      while ((row = [levels nextObject]))
        span = MAX (span, [row count] * (width + gap) - gap);
      if (x > 28 && x + span + 2 * padding > 940)
        {
          y = bottom + 32;
          x = 28;
        }
      x += padding;
      CGFloat top = y + padding;
      levels = [rows objectEnumerator];
      while ((row = [levels nextObject]))
        {
          CGFloat left
              = referenced
                    ? x
                    : x + (span - ([row count] * (width + gap) - gap)) / 2;
          CGFloat height = 0;
          items = [row objectEnumerator];
          while ((key = [items nextObject]))
            {
              CGFloat h = 46 + 18 * [[_lines objectForKey: key] count];
              if (referenced)
                h = MAX (
                    h,
                    YCSpacing * MIN (6, [[neighbors objectForKey: key] count])
                        + 10);
              [_frames setObject: [NSValue valueWithRect: NSMakeRect (left, top,
                                                                    width, h)]
                          forKey: key];
              height = MAX (height, h);
              left += width + gap;
            }
          top += height + rowGap;
        }
      bottom = MAX (bottom, top - rowGap);
      right = MAX (right, x + span + padding);
      x += span + padding + 32;
    }
  _offset = NSZeroPoint;
  _size = NSMakeSize (right + 28, bottom + 28);
}

- (void) render: (NSRect)dirty svg: (NSMutableString *)svg
{
  if (!svg)
    {
      [YCInk (0.95, 0.965, 0.98) setFill];
      NSRectFill (dirty);
    }
  NSColor *ink = YCInk (0.12, 0.20, 0.31);
  NSColor *blue = YCInk (0.19, 0.38, 0.61);
  NSColor *teal = YCInk (0.04, 0.43, 0.39);
  NSMutableDictionary *horizontal = [NSMutableDictionary dictionary];
  NSMutableDictionary *vertical = [NSMutableDictionary dictionary];
  NSEnumerator *items = [[[_frames allKeys]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  NSString *key;
  while ((key = [items nextObject]))
    {
      NSRect child = [[_frames objectForKey: key] rectValue];
      NSDictionary *references = [_references objectForKey: key];
      NSEnumerator *targets = [[[references allKeys]
          sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
      NSString *target;
      while ((target = [targets nextObject]))
        if ([_frames objectForKey: target])
          YCDrawReference (child, [[_frames objectForKey: target] rectValue],
                           [references objectForKey: target], svg, horizontal,
                           vertical);
      NSEnumerator *parents = [[_links objectForKey: key] objectEnumerator];
      NSString *parent;
      while ((parent = [parents nextObject]))
        {
          if (![_frames objectForKey: parent])
            continue;
          NSRect box = [[_frames objectForKey: parent] rectValue];
          CGFloat px = NSMidX (box), py = NSMaxY (box);
          if (py >= NSMinY (child))
            continue;
          BOOL realization = [parent hasPrefix: @"<"] && ![key hasPrefix: @"<"];
          if (svg)
            {
              NSString *color = realization ? @"#0a6e63" : @"#30619c";
              [svg
                  appendFormat:
                      @"<path d=\"M %g %g C %g %g %g %g %g %g\" stroke=\"%@\" fill=\"none\" stroke-width=\"1.6\" %@/>\n",
                      NSMidX (child), NSMinY (child), NSMidX (child),
                      NSMinY (child) - 42, px, py + 48, px, py + 13, color,
                      realization ? @"stroke-dasharray=\"6 4\"" : @""];
              [svg
                  appendFormat:
                      @"<path d=\"M %g %g l -7 13 h 14 Z\" fill=\"white\" stroke=\"%@\" stroke-width=\"1.5\"/>\n",
                      px, py, color];
              continue;
            }
          NSBezierPath *edge = [NSBezierPath bezierPath];
          [edge moveToPoint: NSMakePoint (NSMidX (child), NSMinY (child))];
          [edge curveToPoint: NSMakePoint (px, py + 13)
               controlPoint1: NSMakePoint (NSMidX (child), NSMinY (child) - 42)
               controlPoint2: NSMakePoint (px, py + 48)];
          if (realization)
            {
              CGFloat pattern[] = { 6, 4 };
              [edge setLineDash: pattern count: 2 phase: 0];
            }
          [(realization ? teal : blue) setStroke];
          [edge setLineWidth: 1.6];
          [edge stroke];
          NSBezierPath *arrow = [NSBezierPath bezierPath];
          [arrow moveToPoint: NSMakePoint (px, py)];
          [arrow lineToPoint: NSMakePoint (px - 7, py + 13)];
          [arrow lineToPoint: NSMakePoint (px + 7, py + 13)];
          [arrow closePath];
          [[NSColor whiteColor] setFill];
          [arrow fill];
          [arrow setLineWidth: 1.5];
          [arrow stroke];
        }
    }
  items = [_frames keyEnumerator];
  while ((key = [items nextObject]))
    {
      NSRect box = [[_frames objectForKey: key] rectValue];
      if (!NSIntersectsRect (box, dirty))
        continue;
      BOOL protocol = [key hasPrefix: @"<"];
      if (svg)
        {
          [svg
              appendFormat:
                  @"<g transform=\"translate(%g %g)\"><rect width=\"%g\" height=\"%g\" fill=\"white\"/><rect width=\"%g\" height=\"34\" fill=\"%@\"/><rect width=\"%g\" height=\"%g\" fill=\"none\" stroke=\"%@\"/><text x=\"%g\" y=\"22\" font-size=\"14\" font-weight=\"bold\" text-anchor=\"middle\">%@</text>\n",
                  NSMinX (box), NSMinY (box), NSWidth (box), NSHeight (box),
                  NSWidth (box), protocol ? @"#d6f2ed" : @"#dbe8fa",
                  NSWidth (box), NSHeight (box),
                  protocol ? @"#0a6e63" : @"#30619c", NSWidth (box) / 2,
                  YCXML (key)];
        }
      else
        {
          NSColor *accent = protocol ? teal : blue;
          [[NSColor whiteColor] setFill];
          NSRectFill (box);
          [(protocol ? YCInk (0.84, 0.95, 0.93)
                     : YCInk (0.86, 0.91, 0.98)) setFill];
          NSRectFill (
              NSMakeRect (NSMinX (box), NSMinY (box), NSWidth (box), 34));
          [accent setStroke];
          [NSBezierPath strokeRect: box];
          NSDictionary *title = YCStyle (YES, ink);
          [key drawAtPoint: NSMakePoint (
                               NSMidX (box) -
                                   [key sizeWithAttributes: title].width / 2,
                               NSMinY (box) + 8)
              withAttributes: title];
        }
      CGFloat y = NSMinY (box) + 39;
      NSEnumerator *lines = [[_lines objectForKey: key] objectEnumerator];
      NSString *line;
      while ((line = [lines nextObject]))
        {
          if (svg)
            {
              if ([line length])
                [svg appendFormat: @"<text x=\"12\" y=\"%g\">%@</text>\n",
                                  y - NSMinY (box) + 13, YCXML (line)];
              else
                [svg appendFormat:
                         @"<path d=\"M 0 %g h %g\" stroke=\"#c2cfdc\"/>\n",
                         y - NSMinY (box) + 8, NSWidth (box)];
            }
          else if ([line length])
            [line drawAtPoint: NSMakePoint (NSMinX (box) + 12, y)
                withAttributes: YCStyle (NO, ink)];
          else
            {
              [YCInk (0.76, 0.81, 0.86) setStroke];
              [NSBezierPath
                  strokeLineFromPoint: NSMakePoint (NSMinX (box), y + 8)
                              toPoint: NSMakePoint (NSMaxX (box), y + 8)];
            }
          y += 18;
        }
      [svg appendString: @"</g>\n"];
    }
}

- (void) drawRect: (NSRect)dirty
{
  [self render: dirty svg: nil];
}

- (NSString *) svg
{
  NSMutableString *result = [NSMutableString
      stringWithFormat:
          @"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%g %g %g %g\" width=\"%g\" height=\"%g\" font-family=\"sans-serif\" font-size=\"12\" fill=\"#1f334f\">\n",
          _offset.x, _offset.y, _size.width, _size.height, _size.width,
          _size.height];
  [self render: [self bounds] svg: result];
  [result appendString: @"</svg>\n"];
  return result;
}

- (void) mouseDown: (NSEvent *)event
{
  if ([event clickCount] != 2)
    return;
  NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
  NSEnumerator *keys = [_frames keyEnumerator];
  NSString *key;
  while ((key = [keys nextObject]))
    if (NSPointInRect (point, [[_frames objectForKey: key] rectValue]))
      {
        [_owner openType: key];
        break;
      }
}

@end

static NSButton *
YCButton (NSView *content, id owner, NSString *title, SEL action, CGFloat x,
          CGFloat width)
{
  NSButton *button = AUTORELEASE (
      [[NSButton alloc] initWithFrame: NSMakeRect (x, 576, width, 32)]);
  [button setTitle: title];
  [button setTarget: owner];
  [button setAction: action];
  [button setAutoresizingMask: NSViewMinYMargin];
  [content addSubview: button];
  return button;
}

static NSButton *
YCSwitch (NSView *content, id owner, NSString *title, CGFloat x, CGFloat width,
          BOOL enabled)
{
  NSButton *button
      = YCButton (content, owner, title, @selector (layout:), x, width);
  [button setFrame: NSMakeRect (x, 545, width, 26)];
  [button setButtonType: NSSwitchButton];
  [button setState: enabled ? NSOnState : NSOffState];
  return button;
}

@implementation YCodeUMLDiagram

- (id) initWithProject: (YCodeProject *)project
{
  if ((self = [super init]))
    {
      _project = project;
      _types = [NSMutableDictionary new];
      _zoom = 1;
      _panel = [[NSPanel alloc]
          initWithContentRect: NSMakeRect (70, 90, 950, 620)
                    styleMask: NSTitledWindowMask | NSClosableWindowMask
                              | NSResizableWindowMask
                      backing: NSBackingStoreBuffered
                        defer: NO];
      [_panel setReleasedWhenClosed: NO];
      [[NSNotificationCenter defaultCenter]
          addObserver: self
             selector: @selector (resized:)
                 name: NSWindowDidResizeNotification
               object: _panel];
      [_panel setContentMinSize: NSMakeSize (840, 330)];
      NSView *content = [_panel contentView];
      _focus = AUTORELEASE ([[NSPopUpButton alloc]
          initWithFrame: NSMakeRect (14, 578, 375, 28)
              pullsDown: NO]);
      [_focus setAutoresizingMask: NSViewMinYMargin];
      [_focus setTarget: self];
      [_focus setAction: @selector (layout:)];
      [content addSubview: _focus];
      _members = YCSwitch (content, self, @"Members", 14, 110, YES);
      _associations = YCSwitch (content, self, @"Associations", 130, 134, YES);
      _dependencies = YCSwitch (content, self, @"Dependencies", 270, 150, NO);
      [YCButton (content, self, @"-", @selector (changeZoom:), 406, 43)
          setTag: -1];
      YCButton (content, self, @"100%", @selector (changeZoom:), 452, 72);
      [YCButton (content, self, @"+", @selector (changeZoom:), 527, 43)
          setTag: 1];
      YCButton (content, self, @"Refresh", @selector (refresh:), 588, 104);
      _export = YCButton (content, self, @"Export SVG...",
                          @selector (exportDiagram:), 704, 128);
      _scroll = AUTORELEASE (
          [[NSScrollView alloc] initWithFrame: NSMakeRect (12, 40, 926, 498)]);
      [_scroll setBorderType: NSBezelBorder];
      [_scroll setHasHorizontalScroller: YES];
      [_scroll setHasVerticalScroller: YES];
      [_scroll setBackgroundColor: YCInk (0.95, 0.965, 0.98)];
      [_scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      _canvas = [[YCodeUMLCanvas alloc] initWithOwner: self];
      [_scroll setDocumentView: _canvas];
      [content addSubview: _scroll];
      _summary = AUTORELEASE (
          [[NSTextField alloc] initWithFrame: NSMakeRect (15, 8, 920, 23)]);
      [_summary setAutoresizingMask: NSViewWidthSizable];
      [_summary setEditable: NO];
      [_summary setBezeled: NO];
      [_summary setDrawsBackground: NO];
      [content addSubview: _summary];
    }
  return self;
}

- (void) close
{
  [_panel orderOut: nil];
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [self close];
  RELEASE (_panel);
  RELEASE (_canvas);
  RELEASE (_types);
  [super dealloc];
}

- (void) resized: (NSNotification *)note
{
  [_canvas zoom: _zoom];
}

- (void) layout: (id)sender
{
  NSString *focus = [[_focus selectedItem] representedObject];
  [_canvas arrange: _types
             focus: focus
           members: [_members state] == NSOnState
      associations: [_associations state] == NSOnState
      dependencies: [_dependencies state] == NSOnState];
  [_canvas zoom: _zoom];
  [_canvas scrollPoint: NSZeroPoint];
  [_export setEnabled: [_types count] > 0];
  NSString *notice =
      [_types count]
          ? [NSString
                stringWithFormat:
                    @"%lu types   •   Triangles: inheritance / conformance    •   Purple: association    Orange: dependency    •   Double-click to open.",
                    (unsigned long)[_types count]]
          : @"No Objective-C classes or protocols found in project sources. Add a .h, .m or .mm file and refresh.";
  if (_unreadable)
    notice = [notice stringByAppendingFormat: @"   Skipped %lu files.",
                                             (unsigned long)_unreadable];
  [_summary setStringValue: notice];
}

- (void) changeZoom: (NSButton *)sender
{
  _zoom =
      [sender tag] ? MIN (2.0, MAX (0.25, _zoom + [sender tag] * 0.25)) : 1;
  [_canvas zoom: _zoom];
}

- (void) scanProject: (YCodeProject *)project visited: (NSMutableSet *)visited
{
  NSString *root = [project projectDirectoryPath];
  NSEnumerator *items = [[project diagramSourcePaths] objectEnumerator];
  NSString *path;
  while ((path = [items nextObject]))
    {
      NSAutoreleasePool *pool = [NSAutoreleasePool new];
      YCodeEditorDocument *document =
          [[project editorController] documentForFilePath: path];
      NSString *source = [document content];
      if (!source)
        source = [NSString stringWithContentsOfFile: path
                                           encoding: NSUTF8StringEncoding
                                              error: NULL];
      if (source)
        YCScan (_types, source, path);
      else
        _unreadable++;
      [pool drain];
    }
  NSArray *children = nil;
  if ([project isWorkspace])
    children = [project workspaceProjects];
  else if ([project isProjectCenterProject])
    children = [project subprojectPaths];
  items = [children objectEnumerator];
  NSString *node;
  while ((node = [items nextObject]))
    {
      path = [project isWorkspace]
                 ? [project workspaceMember: node]
                 : ([node isAbsolutePath]
                        ? node
                        : [root stringByAppendingPathComponent: node]);
      if ([[NSArray
              arrayWithObjects: @"GNUmakefile", @"Makefile", @"makefile", nil]
              containsObject: [path lastPathComponent]])
        path = [path stringByDeletingLastPathComponent];
      if ([[path pathExtension] isEqual: @"subproj"])
        {
          NSString *metadata =
              [path stringByAppendingPathComponent: @"PC.project"];
          if ([[NSFileManager defaultManager] fileExistsAtPath: metadata])
            path = metadata;
          else
            {
              NSEnumerator *entries = [[[[NSFileManager defaultManager]
                  contentsOfDirectoryAtPath: path
                                      error: NULL]
                  sortedArrayUsingSelector: @selector (compare:)]
                  objectEnumerator];
              NSString *entry;
              while ((entry = [entries nextObject]))
                if ([[entry pathExtension] isEqual: @"pcproj"])
                  {
                    path = [path stringByAppendingPathComponent: entry];
                    break;
                  }
            }
        }
      path = [path stringByResolvingSymlinksInPath];
      if ([visited containsObject: path])
        continue;
      [visited addObject: path];
      NSURL *url = [NSURL fileURLWithPath: path];
      YCodeProject *child =
          [[NSDocumentController sharedDocumentController] documentForURL: url];
      if ([child isKindOfClass: [YCodeProject class]])
        [self scanProject: child visited: visited];
      else
        {
          child = [YCodeProject new];
          if ([child readFromURL: url
                          ofType: @"YCodeMakeProjectType"
                           error: NULL])
            [self scanProject: child visited: visited];
          else
            _unreadable++;
          [child close];
          [[child editorController] setProject: nil];
          [[child navigatorController] setProject: nil];
          RELEASE (child);
        }
    }
}

- (void) refresh: (id)sender
{
  NSString *selection
      = AUTORELEASE ([[[_focus selectedItem] representedObject] copy]);
  [_types removeAllObjects];
  _unreadable = 0;
  NSMutableSet *visited = [NSMutableSet set];
  if ([_project projectPath])
    [visited
        addObject: [[_project projectPath] stringByResolvingSymlinksInPath]];
  [self scanProject: _project visited: visited];
  [_focus removeAllItems];
  [_focus addItemWithTitle: @"All classes and protocols"];
  NSEnumerator *items = [[[_types allKeys]
      sortedArrayUsingSelector: @selector (compare:)] objectEnumerator];
  NSString *key;
  while ((key = [items nextObject]))
    {
      [_focus addItemWithTitle: key];
      [[_focus lastItem] setRepresentedObject: key];
      if ([selection isEqual: key])
        [_focus selectItem: [_focus lastItem]];
    }
  [self layout: sender];
}

- (void) show
{
  [_panel setTitle: [NSString stringWithFormat: @"UML Diagram - %@",
                                              [[_project projectPath]
                                                  lastPathComponent]]];
  [self refresh: nil];
  [_panel makeKeyAndOrderFront: nil];
}

- (void) openType: (NSString *)key
{
  NSDictionary *type = [_types objectForKey: key];
  NSString *path = [type objectForKey: @"path"];
  YCodeEditorController *editor = [_project editorController];
  if (![editor openFile: path])
    {
      [_summary
          setStringValue:
              @"Cannot open source. Refresh the diagram to check for moved files."];
      return;
    }
  YCodeEditorDocument *document = [editor currentDocument];
  NSRange range = [[type objectForKey: @"range"] rangeValue];
  NSString *name =
      [key hasPrefix: @"<"]
          ? [key substringWithRange: NSMakeRange (1, [key length] - 2)]
          : key;
  if (NSMaxRange (range) <= [[document content] length] &&
      [[[document content] substringWithRange: range] isEqual: name])
    {
      [document setSelectedRange: range];
      [[document textView] scrollRangeToVisible: range];
    }
  if ([[_project windowControllers] count])
    [[[[_project windowControllers] firstObject] window]
        makeKeyAndOrderFront: nil];
}

- (void) exportDiagram: (id)sender
{
  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setAllowedFileTypes: [NSArray arrayWithObject: @"svg"]];
  [panel setNameFieldStringValue: @"UML Diagram.svg"];
  if ([panel runModal] != NSModalResponseOK)
    return;
  NSError *error = nil;
  if (![[_canvas svg] writeToURL: [panel URL]
                      atomically: YES
                        encoding: NSUTF8StringEncoding
                           error: &error])
    [_summary setStringValue: [error localizedDescription]
                                 ?: @"Could not export SVG."];
}

@end
