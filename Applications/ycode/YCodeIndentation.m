/*
    YCodeIndentation.m

    Source editing rules adapted from ProjectCenter PCEditorView.

    Copyright (C) 2005-2021 Free Software Foundation
      Saso Kiselkov
      Serg Stoyan
      Riccardo Mottola

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program; if not, write to the Free Software
    Foundation, Inc., 31 Milk Street #960789 Boston, MA 02196 USA
*/
#import "YCodeIndentation.h"

// Editing algorithms adapted from apps-projectcenter/Modules/Editors/ProjectCenter/PCEditorView.m.
#import "YCodeTextView.h"
#import "YCodePreferences.h"
#import "YCodeLanguage.h"

#define EDITOR_TAB_WIDTH 2

BOOL
YCodeIsClosingDelimiter (unichar c)
{
  return c == '}' || c == ']' || c == ')';
}

static unichar
OpeningDelimiterForClosingDelimiter (unichar c)
{
  if (c == '}')
    {
      return '{';
    }
  if (c == ']')
    {
      return '[';
    }
  if (c == ')')
    {
      return '(';
    }

  return 0;
}

/* Locate the header of a possibly multiline control condition. */
NSInteger
YCodeControlStatementIndex (NSString *string, NSInteger index)
{
  NSInteger target_index = MAX (0, index - 1);
  while (target_index > 0 &&
         [[NSCharacterSet whitespaceAndNewlineCharacterSet]
             characterIsMember: [string characterAtIndex: target_index]])
    target_index--;
  if ([string characterAtIndex: target_index] == ')')
    {
      NSInteger depth = 1, cursor = target_index;
      while (cursor > 0 && depth > 0)
        {
          unichar c = [string characterAtIndex: --cursor];
          if (c == ')')
            depth++;
          else if (c == '(')
            depth--;
        }
      if (depth == 0)
        target_index = cursor;
    }
  return target_index;
}

@interface YCodeTextView (Language)
- (YCodeLanguage *) languageDefinition;
- (NSString *) codeForText: (NSString *)text;
@end

@implementation YCodeIndentation

- (id) initWithOwner: (YCodeTextView *)owner
{
  self = [super init];
  if (self)
    {
      _owner = owner;
    }
  return self;
}

- (NSString *) indentStringForColumnCount: (NSUInteger)columns
{
  NSMutableString *indentString;
  NSUInteger tabWidth;

  indentString = [NSMutableString string];
  tabWidth = [_owner editorTabWidth];
  if (tabWidth == 0)
    {
      tabWidth = EDITOR_TAB_WIDTH;
    }

  if ([_owner editorUsesTabs])
    {
      while (columns >= tabWidth)
        {
          [indentString appendString: @"\t"];
          columns -= tabWidth;
        }
    }
  while (columns > 0)
    {
      [indentString appendString: @" "];
      columns--;
    }

  return indentString;
}

- (NSInteger) leadingWhitespaceLengthOfLineAtIndex: (NSInteger)index
                                        forString: (NSString *)string
{
  NSInteger line_start;
  NSInteger offset;
  NSInteger string_length;

  line_start = [self lineStartIndexForIndex: index forString: string];
  string_length = [string length];

  for (offset = line_start; offset < string_length; offset++)
    {
      unichar c = [string characterAtIndex: offset];

      if (c != ' ' && c != '\t')
        {
          break;
        }
    }

  return offset - line_start;
}

- (NSUInteger) indentColumnsForLineAtIndex: (NSUInteger)index
                                forString: (NSString *)string
{
  NSUInteger start = [self lineStartIndexForIndex: index forString: string];
  NSUInteger length = [self leadingWhitespaceLengthOfLineAtIndex: index
                                                       forString: string];
  NSUInteger columns = 0;
  NSUInteger tabWidth = [_owner editorTabWidth];
  NSUInteger i;
  for (i = start; i < start + length; i++)
    columns += [string characterAtIndex: i] == '\t'
                   ? tabWidth - columns % tabWidth
                   : 1;
  return columns;
}

- (NSInteger) indentForLineAtIndex: (NSInteger)index forString: (NSString *)string
{
  if (![[[_owner languageDefinition] indentationStyle] isEqual: @"braces"])
    return [self indentColumnsForLineAtIndex: index forString: string];
  NSInteger depth = 0;
  NSString *code = [_owner codeForText: string];
  NSInteger offset;
  index = MIN (index, (NSInteger)[string length]);
  for (offset = index - 1; offset >= 0; offset--)
    {
      unichar c = [code characterAtIndex: offset];
      if (c == '}')
        depth++;
      else if (c == '{')
        {
          if (depth == 0)
            {
              NSInteger indent = [self indentColumnsForLineAtIndex: offset
                                                         forString: string];
              if ([self lineStartIndexForIndex: offset forString: string] ==
                  [self lineStartIndexForIndex: index forString: string])
                return indent;
              return indent + [YCodePreferences controlIndentWidth];
            }
          depth--;
        }
    }
  // In the absence of an enclosing delimiter, retain the last nonblank indent.
  for (offset = index - 1; offset >= 0; offset--)
    if (![[NSCharacterSet whitespaceAndNewlineCharacterSet]
            characterIsMember: [string characterAtIndex: offset]])
      return [self indentColumnsForLineAtIndex: offset forString: string];
  return 0;
}

- (NSInteger) indentAfterNewlineAtIndex: (NSInteger)index
                             forString: (NSString *)string
{
  NSInteger offset = [self indentForLineAtIndex: index forString: string];
  NSString *code = [_owner codeForText: [string substringToIndex: index]];
  NSString *line = [[code
      substringFromIndex: [self lineStartIndexForIndex: index forString: string]]
      stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];

  NSString *style = [[_owner languageDefinition] indentationStyle];
  if ([style isEqual: @"colon"] || [style isEqual: @"blocks"])
    {
      NSRegularExpression *rule =
          [[_owner languageDefinition] patternForToken: @"indentAfter"];
      if ([rule firstMatchInString: line
                           options: 0
                             range: NSMakeRange (0, [line length])])
        offset += [YCodePreferences controlIndentWidth];
      return offset;
    }
  if (![style isEqual: @"braces"])
    return offset;
  if ([line hasSuffix: @"{"])
    offset = [self indentColumnsForLineAtIndex: index forString: string] +
             [YCodePreferences controlIndentWidth];
  else if ([line hasPrefix: @"}"])
    {
      NSInteger columns = [self indentColumnsForLineAtIndex: index
                                                  forString: string];
      offset = MAX (0, columns
                           - (NSInteger)[YCodePreferences controlIndentWidth]);
    }
  else if ([self lineBeforeIndexIsControlStatement: index forString: code])
    offset = [self indentColumnsForLineAtIndex: YCodeControlStatementIndex (
                                                   code, index)
                                     forString: string]
             + [YCodePreferences controlIndentWidth];

  return offset;
}

- (NSInteger) indentForClosingDelimiterAtIndex: (NSInteger)index
                                    forString: (NSString *)string
{
  NSInteger offset;
  NSInteger level;
  NSInteger string_length;
  unichar closing_delimiter;
  unichar opening_delimiter;

  string_length = [string length];
  if (string_length == 0 || index < 0 || index >= string_length)
    {
      return 0;
    }

  closing_delimiter = [string characterAtIndex: index];
  opening_delimiter = OpeningDelimiterForClosingDelimiter (closing_delimiter);
  if (opening_delimiter == 0)
    {
      return 0;
    }

  NSString *code = [_owner codeForText: string];
  level = 0;
  for (offset = index - 1; offset >= 0; offset--)
    {
      unichar c = [code characterAtIndex: offset];

      if (c == closing_delimiter)
        {
          level++;
        }
      else if (c == opening_delimiter)
        {
          if (level == 0)
            {
              return [self indentColumnsForLineAtIndex: offset
                                             forString: string];
            }
          level--;
        }
      else if (YCodeIsClosingDelimiter (c))
        {
          unichar other_opening_delimiter;

          other_opening_delimiter = OpeningDelimiterForClosingDelimiter (c);
          while (offset > 0)
            {
              offset--;
              c = [code characterAtIndex: offset];
              if (c == other_opening_delimiter)
                {
                  break;
                }
            }
        }
    }

  return 0;
}

- (BOOL) lineBeforeIndexIsControlStatement: (NSInteger)index
                                forString: (NSString *)string
{
  NSArray *keywords;
  NSInteger line_start;
  NSInteger line_end;
  NSInteger string_length;
  NSInteger target_index;
  NSString *line;
  NSString *keyword;
  NSEnumerator *e;

  if (![[[_owner languageDefinition] indentationStyle] isEqual: @"braces"])
    return NO;
  string = [_owner codeForText: string];
  string_length = [string length];
  if (string_length == 0 || index <= 0)
    {
      return NO;
    }

  if (index > string_length)
    {
      index = string_length;
    }

  target_index = index - 1;
  if (target_index < 0)
    {
      return NO;
    }

  target_index = YCodeControlStatementIndex (string, index);
  line_start = [self lineStartIndexForIndex: target_index forString: string];
  line_end = index;
  if (line_end <= line_start)
    {
      return NO;
    }

  line = [[string
      substringWithRange: NSMakeRange (line_start, line_end - line_start)]
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  if ([line length] == 0 || [line hasSuffix: @";"] || [line hasSuffix: @"{"])
    {
      return NO;
    }

  if ([[[_owner languageDefinition] standaloneControls] containsObject: line])
    return YES;
  if ([line hasPrefix: @"else "] || [line hasPrefix: @"else\t"])
    line = [[line substringFromIndex: 4]
        stringByTrimmingCharactersInSet: [NSCharacterSet
                                            whitespaceAndNewlineCharacterSet]];
  keywords = [[_owner languageDefinition] controlKeywords];
  e = [keywords objectEnumerator];
  while ((keyword = [e nextObject]) != nil)
    {
      if (![line hasPrefix: keyword])
        continue;
      NSString *condition = [[line substringFromIndex: [keyword length]]
          stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if (![condition hasPrefix: @"("])
        continue;
      NSInteger depth = 0;
      NSUInteger i;
      for (i = 0; i < [condition length]; i++)
        {
          unichar c = [condition characterAtIndex: i];
          if (c == '(')
            depth++;
          else if (c == ')')
            {
              depth--;
              if (depth == 0)
                return i == [condition length] - 1;
            }
        }
    }

  return NO;
}

- (NSInteger) lineStartIndexForIndex: (NSInteger)index
                          forString: (NSString *)string
{
  NSUInteger start;
  index = MAX (0, MIN (index, (NSInteger)[string length]));
  [string getLineStart: &start
                   end: NULL
           contentsEnd: NULL
              forRange: NSMakeRange (index, 0)];
  return start;
}

- (NSInteger) lineEndIndexForIndex: (NSInteger)index forString: (NSString *)string
{
  NSUInteger end;
  index = MAX (0, MIN (index, (NSInteger)[string length]));
  [string getLineStart: NULL
                   end: NULL
           contentsEnd: &end
              forRange: NSMakeRange (index, 0)];
  return end;
}

@end
