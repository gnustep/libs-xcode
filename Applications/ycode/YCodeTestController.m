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

#import "YCodeTestController.h"
#import "YCodeWindowControllerPrivate.h"
#import "YCodeEditorController.h"
#import "YCodeEditorDocument.h"
#import "YCodeProject.h"

@implementation YCodeTestController

- (id) initWithOwner: (YCodeWindowController *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (void) dealloc
{
  [_testResultsTable setTarget: nil];
  [_testResultsTable setDataSource: nil];
  [_testResultsTable setDelegate: nil];
  RELEASE (_testResults);
  RELEASE (_testOutput);
  RELEASE (_testErrors);
  [super dealloc];
}

- (void) installTable: (NSTableView *)table status: (NSTextField *)status
{
  _testResults = [NSMutableArray new];
  _testOutput = [NSMutableString new];
  _testErrors = [NSMutableString new];
  _testResultsTable = table;
  _testStatus = status;
  [table setTarget: self];
  [table setAction: @selector (openTestResult:)];
  [table setDoubleAction: @selector (openTestResult:)];
  [table setDataSource: (id)self];
  [table setDelegate: (id)self];
}

- (void) reset
{
  _collectingTests = NO;
  [_testResults removeAllObjects];
  [_testOutput setString: @""];
  [_testErrors setString: @""];
  [_testResultsTable reloadData];
  [_testStatus setStringValue: @"No tests run yet."];
}

- (void) tableViewSelectionDidChange: (NSNotification *)notification
{
  if ([notification object] == _testResultsTable)
    [self openTestResult: nil];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tableView
{
  return [_testResults count];
}

- (id) tableView: (NSTableView *)tableView
    objectValueForTableColumn: (NSTableColumn *)column
                          row: (NSInteger)row
{
  NSArray *results = _testResults;
  if (row < 0 || row >= (NSInteger)[results count])
    return nil;
  return [[results objectAtIndex: row] objectForKey: @"display"];
}

- (NSString *) tableView: (NSTableView *)tableView
         toolTipForCell: (NSCell *)cell
                   rect: (NSRectPointer)rect
            tableColumn: (NSTableColumn *)column
                    row: (NSInteger)row
          mouseLocation: (NSPoint)point
{
  return [self tableView: tableView objectValueForTableColumn: column row: row];
}

- (void) cancel
{
  if (_collectingTests)
    {
      _collectingTests = NO;
      [_testStatus setStringValue: @"Tests cancelled."];
    }
}

- (void) receive: (NSString *)text error: (BOOL)error
{
  if (_collectingTests)
    [self consumeTestOutput: text buffer: error ? _testErrors : _testOutput];
}

- (void) tableView: (NSTableView *)tableView
    willDisplayCell: (id)cell
     forTableColumn: (NSTableColumn *)column
                row: (NSInteger)row
{
  if (tableView != _testResultsTable)
    return;
  NSString *status = nil;
  if (row >= 0 && row < (NSInteger)[_testResults count])
    status = [[_testResults objectAtIndex: row] objectForKey: @"status"];
  NSColor *color = [NSColor controlTextColor];
  if ([status isEqualToString: @"Failed"])
    color = [NSColor redColor];
  else if ([status isEqualToString: @"Passed"])
    color = [NSColor greenColor];
  [cell setTextColor: color];
}

- (void) openTestResult: (id)sender
{
  NSInteger row = [_testResultsTable selectedRow];
  if (![_owner project] || row < 0 || row >= (NSInteger)[_testResults count])
    return;
  NSString *name = [[_testResults objectAtIndex: row] objectForKey: @"name"];
  NSString *className = nil, *methodName = nil;
  NSRegularExpression *identifier = [NSRegularExpression
      regularExpressionWithPattern: @"\\[([^ ]+) +([^] ]+)\\]"
                           options: 0
                             error: NULL];
  NSTextCheckingResult *identity =
      [identifier firstMatchInString: name
                             options: 0
                               range: NSMakeRange (0, [name length])];
  if (identity)
    {
      className = [name substringWithRange: [identity rangeAtIndex: 1]];
      methodName = [name substringWithRange: [identity rangeAtIndex: 2]];
    }
  else
    {
      NSArray *parts = [name componentsSeparatedByString: @"."];
      if ([parts count] >= 2)
        {
          className = [parts objectAtIndex: [parts count] - 2];
          methodName = [parts lastObject];
          if ([methodName hasSuffix: @"()"])
            methodName = [methodName substringToIndex: [methodName length] - 2];
        }
    }
  if (![className length] || ![methodName length])
    return;
  NSString *escapedClass =
      [NSRegularExpression escapedPatternForString: className];
  NSString *escapedMethod =
      [NSRegularExpression escapedPatternForString: methodName];
  NSRegularExpression *ignored = [NSRegularExpression
      regularExpressionWithPattern:
          @"//[^\\r\\n]*|/\\*[\\s\\S]*?\\*/|\"(?:\\\\[\\s\\S]|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'"
                           options: 0
                             error: NULL];
  NSMutableArray *locations = [NSMutableArray array];
  NSEnumerator *paths = [[_owner projectSearchPaths] objectEnumerator];
  NSString *path;
  while ((path = [paths nextObject]) != nil)
    {
      NSString *extension = [[path pathExtension] lowercaseString];
      BOOL swift = [extension isEqual: @"swift"];
      if (!swift && ![extension isEqual: @"m"] && ![extension isEqual: @"mm"])
        continue;
      NSString *text = nil;
      NSEnumerator *documents =
          [[[_owner editorController] openDocuments] objectEnumerator];
      YCodeEditorDocument *document;
      while ((document = [documents nextObject]) != nil)
        if ([[document filePath] isEqual: path])
          text = [document content];
      NSStringEncoding encoding;
      if (!text)
        text = [NSString stringWithContentsOfFile: path
                                     usedEncoding: &encoding
                                            error: NULL];
      if (!text)
        continue;
      // Mask comments and strings without changing source offsets.
      NSMutableString *source = [[text mutableCopy] autorelease];
      NSEnumerator *comments = [[ignored
          matchesInString: text
                  options: 0
                    range: NSMakeRange (0, [text length])] objectEnumerator];
      NSTextCheckingResult *match;
      while ((match = [comments nextObject]) != nil)
        {
          NSRange range = [match range];
          NSMutableString *spaces = [NSMutableString string];
          NSUInteger i;
          for (i = range.location; i < NSMaxRange (range); i++)
            {
              unichar c = [text characterAtIndex: i];
              [spaces
                  appendFormat: @"%C",
                               (unichar)((c == '\n' || c == '\r') ? c : ' ')];
            }
          [source replaceCharactersInRange: range withString: spaces];
        }
      NSString *classPattern
          = swift ? [NSString stringWithFormat:
                                  @"\\b(?:class|extension)\\s+%@\\b[^{}]*\\{",
                                  escapedClass]
                  : [NSString stringWithFormat: @"@implementation\\s+%@\\b",
                                               escapedClass];
      NSString *methodPattern
          = swift ? [NSString stringWithFormat: @"\\bfunc\\s+(%@)\\s*\\(",
                                               escapedMethod]
                  : [NSString stringWithFormat:
                                  @"-\\s*\\(\\s*void\\s*\\)\\s*(%@)\\s*\\{",
                                  escapedMethod];
      NSRegularExpression *classes =
          [NSRegularExpression regularExpressionWithPattern: classPattern
                                                    options: 0
                                                      error: NULL];
      NSRegularExpression *methods =
          [NSRegularExpression regularExpressionWithPattern: methodPattern
                                                    options: 0
                                                      error: NULL];
      NSEnumerator *implementations = [[classes
          matchesInString: source
                  options: 0
                    range: NSMakeRange (0, [source length])] objectEnumerator];
      while ((match = [implementations nextObject]) != nil)
        {
          NSUInteger start = NSMaxRange ([match range]), end = [source length];
          if (swift)
            {
              NSUInteger i, depth = 1;
              for (i = start; i < [source length]; i++)
                {
                  unichar c = [source characterAtIndex: i];
                  if (c == '{')
                    depth++;
                  else if (c == '}' && --depth == 0)
                    {
                      end = i;
                      break;
                    }
                }
            }
          else
            {
              NSRange close =
                  [source rangeOfString: @"@end"
                                options: 0
                                  range: NSMakeRange (start, end - start)];
              if (close.location == NSNotFound)
                continue;
              end = close.location;
            }
          NSTextCheckingResult *method =
              [methods firstMatchInString: source
                                  options: 0
                                    range: NSMakeRange (start, end - start)];
          if (method)
            [locations
                addObject: [NSDictionary
                              dictionaryWithObjectsAndKeys:
                                  path, @"path",
                                  [NSValue
                                      valueWithRange: [method rangeAtIndex: 1]],
                                  @"range", nil]];
        }
    }
  if ([locations count] != 1)
    {
      [_testStatus setStringValue: [locations count]
                                      ? @"Multiple test definitions found."
                                      : @"Test source could not be found."];
      return;
    }
  NSDictionary *location = [locations objectAtIndex: 0];
  if ([[_owner editorController] openFile: [location objectForKey: @"path"]])
    {
      YCodeEditorDocument *document =
          [[_owner editorController] currentDocument];
      NSRange range = [[location objectForKey: @"range"] rangeValue];
      [document setSelectedRange: range];
      NSTextView *textView = [document textView];
      [[_owner window] makeFirstResponder: textView];
      NSLayoutManager *layout = [textView layoutManager];
      NSRange glyphs = [layout glyphRangeForCharacterRange: range
                                      actualCharacterRange: NULL];
      NSRect methodRect =
          [layout boundingRectForGlyphRange: glyphs
                            inTextContainer: [textView textContainer]];
      methodRect.origin.y += [textView textContainerOrigin].y;
      NSRect visible = [textView visibleRect];
      CGFloat y = NSMidY (methodRect) - NSHeight (visible) / 2;
      y = MAX (NSMinY ([textView bounds]),
               MIN (y, NSMaxY ([textView bounds]) - NSHeight (visible)));
      [textView scrollPoint: NSMakePoint (NSMinX (visible), y)];
    }
}

- (IBAction) testProject: (id)sender
{
  if (![_owner project])
    {
      [_testStatus setStringValue: @"Open a project to run tests."];
      return;
    }
  if ([[[_owner project] buildSystem] isBusy])
    {
      [_testStatus setStringValue: @"Project is busy. Stop it first."];
      return;
    }
  if ([_owner prepareBuild])
    [[[_owner project] buildSystem] test];
  else
    [_testStatus setStringValue: @"Tests cancelled. See console."];
}

- (void) buildSystemDidStartTests: (id)buildSystem
{
  [_owner refreshTargetSelectors];
  [_testResults removeAllObjects];
  [_testOutput setString: @""];
  [_testErrors setString: @""];
  [_testResultsTable reloadData];
  _collectingTests = YES;
  [_testStatus setStringValue: @"Running tests…"];
  [[_owner navigatorTabView] selectTabViewItemWithIdentifier: @"test"];
  [_owner setBottomPanelVisible: YES];
}

- (void) consumeTestOutput: (NSString *)output buffer: (NSMutableString *)buffer
{
  [buffer appendString: output];
  NSRange newline;
  while ((newline = [buffer rangeOfString: @"\n"]).location != NSNotFound)
    {
      NSString *line = [buffer substringToIndex: newline.location];
      [buffer deleteCharactersInRange: NSMakeRange (0, NSMaxRange (newline))];
      NSString *name = nil;
      NSString *status = nil;
      NSRange start = [line rangeOfString: @"Test Case '"];
      if (start.location != NSNotFound)
        {
          NSString *tail = [line substringFromIndex: NSMaxRange (start)];
          NSRange quote = [tail rangeOfString: @"'"];
          if (quote.location == NSNotFound)
            continue;
          name = [tail substringToIndex: quote.location];
          NSString *state = [tail substringFromIndex: NSMaxRange (quote)];
          if ([state rangeOfString: @"passed"].location != NSNotFound)
            status = @"Passed";
          else if ([state rangeOfString: @"failed"].location != NSNotFound)
            status = @"Failed";
          else if ([state rangeOfString: @"skipped"].location != NSNotFound)
            status = @"Skipped";
          else if ([state rangeOfString: @"started"].location != NSNotFound)
            status = @"Running";
        }
      else
        {
          start = [line rangeOfString: @"XCTest:"];
          if (start.location == NSNotFound)
            continue;
          NSString *tail = [[line substringFromIndex: NSMaxRange (start)]
              stringByTrimmingCharactersInSet:
                  [NSCharacterSet whitespaceAndNewlineCharacterSet]];
          if ([tail hasSuffix: @" PASSED"])
            status = @"Passed";
          else if ([tail hasSuffix: @" FAILED"])
            status = @"Failed";
          if (status)
            name = [tail substringToIndex: [tail length] - 7];
        }
      if (!status)
        continue;
      NSDictionary *result = [NSDictionary
          dictionaryWithObjectsAndKeys: name, @"name", status, @"status",
                                       [NSString stringWithFormat: @"%@: %@",
                                                                  status,
                                                                  name],
                                       @"display", nil];
      NSUInteger index;
      for (index = 0; index < [_testResults count]; index++)
        if ([[[_testResults objectAtIndex: index] objectForKey: @"name"]
                isEqual: name])
          break;
      if (index == [_testResults count])
        [_testResults addObject: result];
      else
        [_testResults replaceObjectAtIndex: index withObject: result];
    }
  [_testResultsTable reloadData];
}

- (void) buildSystemDidFinishTests: (id)buildSystem success: (BOOL)success
{
  [_owner refreshTargetSelectors];
  [self consumeTestOutput: @"\n" buffer: _testOutput];
  [self consumeTestOutput: @"\n" buffer: _testErrors];
  _collectingTests = NO;
  NSUInteger passed = 0, failed = 0, skipped = 0;
  NSEnumerator *enumerator = [_testResults objectEnumerator];
  NSDictionary *result;
  while ((result = [enumerator nextObject]) != nil)
    {
      NSString *status = [result objectForKey: @"status"];
      if ([status isEqual: @"Passed"])
        passed++;
      else if ([status isEqual: @"Failed"])
        failed++;
      else if ([status isEqual: @"Skipped"])
        skipped++;
    }
  NSString *summary
      = success ? [NSString
                      stringWithFormat: @"%lu passed, %lu failed, %lu skipped",
                                       (unsigned long)passed,
                                       (unsigned long)failed,
                                       (unsigned long)skipped]
                : @"Tests failed. See console.";
  if (success && ![_testResults count])
    summary = @"No XCTest results. See console.";
  if (!success && ![_testResults count])
    {
      NSString *details = [[buildSystem buildErrors]
          stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if (![details length])
        details = @"Build or test runner failed. See console for details.";
      [_testResults
          addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                                      @"Test run", @"name", @"Failed",
                                      @"status",
                                      [@"Unable to run tests: "
                                          stringByAppendingString: details],
                                      @"display", nil]];
      [_testResultsTable reloadData];
    }
  [_testStatus setStringValue: summary];
  [_testStatus setToolTip: summary];
}

@end
