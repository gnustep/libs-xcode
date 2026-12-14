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

#import "YCodeANSITranscript.h"
#import "YCodePreferences.h"

@implementation YCodeANSITranscript
- (id) init
{
  return [self initWithFont: [YCodePreferences fontForPane: @"Console"]
            foregroundColor: [NSColor textColor]];
}

- (id) initWithFont: (NSFont *)font foregroundColor: (NSColor *)color
{
  if ((self = [super init]))
    {
      _font = RETAIN (font);
      _foregroundColor = RETAIN (color);
      _attributes = [NSMutableDictionary new];
      _sequence = [NSMutableString new];
      [_attributes setObject: _font forKey: NSFontAttributeName];
      [_attributes setObject: _foregroundColor
                      forKey: NSForegroundColorAttributeName];
    }
  return self;
}

- (void) dealloc
{
  [_font release];
  [_foregroundColor release];
  [_attributes release];
  [_sequence release];
  [super dealloc];
}

- (void) setFont: (NSFont *)font
{
  ASSIGN (_font, font);
  NSFont *styled
      = _bold ? [[NSFontManager sharedFontManager] convertFont: _font
                                                   toHaveTrait: NSBoldFontMask]
              : _font;
  [_attributes setObject: styled ?: _font forKey: NSFontAttributeName];
}

- (NSColor *) color: (NSInteger)index
{
  static const unsigned char palette[16][3] = {
    { 0, 0, 0 },     { 170, 0, 0 },    { 0, 170, 0 },    { 170, 85, 0 },
    { 0, 0, 170 },   { 170, 0, 170 },  { 0, 170, 170 },  { 170, 170, 170 },
    { 85, 85, 85 },  { 255, 85, 85 },  { 85, 255, 85 },  { 255, 255, 85 },
    { 85, 85, 255 }, { 255, 85, 255 }, { 85, 255, 255 }, { 255, 255, 255 }
  };
  if (index < 0 || index > 255)
    return nil;
  if (index < 16)
    return [NSColor colorWithCalibratedRed: palette[index][0] / 255.0
                                     green: palette[index][1] / 255.0
                                      blue: palette[index][2] / 255.0
                                     alpha: 1];
  if (index >= 232)
    return [NSColor colorWithCalibratedWhite: (8 + (index - 232) * 10) / 255.0
                                       alpha: 1];
  NSInteger n = index - 16;
  NSInteger r = n / 36, g = (n / 6) % 6, b = n % 6;
  return [NSColor colorWithCalibratedRed: (r ? 55 + r * 40 : 0) / 255.0
                                   green: (g ? 55 + g * 40 : 0) / 255.0
                                    blue: (b ? 55 + b * 40 : 0) / 255.0
                                   alpha: 1];
}

- (void) applyStyle
{
  NSArray *codes = [_sequence componentsSeparatedByString: @";"];
  NSUInteger i;
  for (i = 0; i < [codes count]; i++)
    {
      NSInteger code = [[codes objectAtIndex: i] integerValue];
      NSColor *color = nil;
      NSString *key = NSForegroundColorAttributeName;
      if (code == 0)
        {
          _bold = NO;
          [_attributes removeAllObjects];
          [_attributes setObject: _font forKey: NSFontAttributeName];
          [_attributes setObject: _foregroundColor
                          forKey: NSForegroundColorAttributeName];
        }
      else if (code == 1 || code == 22)
        {
          _bold = code == 1;
          [self setFont: _font];
        }
      else if (code == 4 || code == 24)
        [_attributes
            setObject: [NSNumber numberWithInt: code == 4
                                                  ? NSUnderlineStyleSingle
                                                  : NSUnderlineStyleNone]
               forKey: NSUnderlineStyleAttributeName];
      else if (code == 39)
        [_attributes setObject: _foregroundColor
                        forKey: NSForegroundColorAttributeName];
      else if (code == 49)
        [_attributes removeObjectForKey: NSBackgroundColorAttributeName];
      else if ((code >= 30 && code <= 37) || (code >= 90 && code <= 97))
        color = [self color: code >= 90 ? code - 90 + 8 : code - 30];
      else if ((code >= 40 && code <= 47) || (code >= 100 && code <= 107))
        {
          key = NSBackgroundColorAttributeName;
          color = [self color: code >= 100 ? code - 100 + 8 : code - 40];
        }
      else if ((code == 38 || code == 48) && i + 1 < [codes count])
        {
          key = code == 38 ? NSForegroundColorAttributeName
                           : NSBackgroundColorAttributeName;
          NSInteger mode = [[codes objectAtIndex: ++i] integerValue];
          if (mode == 5 && i + 1 < [codes count])
            color = [self color: [[codes objectAtIndex: ++i] integerValue]];
          else if (mode == 2 && i + 3 < [codes count])
            {
              NSInteger red = [[codes objectAtIndex: ++i] integerValue];
              NSInteger green = [[codes objectAtIndex: ++i] integerValue];
              NSInteger blue = [[codes objectAtIndex: ++i] integerValue];
              CGFloat r = MAX (0, MIN (255, red)) / 255.0;
              CGFloat g = MAX (0, MIN (255, green)) / 255.0;
              CGFloat b = MAX (0, MIN (255, blue)) / 255.0;
              color = [NSColor colorWithCalibratedRed: r
                                                green: g
                                                 blue: b
                                                alpha: 1];
            }
          else
            break;
        }
      if (color)
        [_attributes setObject: color forKey: key];
    }
}

- (NSAttributedString *) decode: (NSString *)text
{
  NSMutableAttributedString *result
      = AUTORELEASE ([[NSMutableAttributedString alloc] init]);
  NSUInteger i, start = 0;
  for (i = 0; i < [text length]; i++)
    {
      unichar c = [text characterAtIndex: i];
      if (_state == 0 && c != 27)
        continue;
      if (_state == 0)
        {
          if (i > start)
            [result
                appendAttributedString:
                    AUTORELEASE ([[NSAttributedString alloc]
                        initWithString: [text substringWithRange: NSMakeRange (
                                                                    start,
                                                                    i - start)]
                            attributes: _attributes])];
          _state = 1;
        }
      else if (_state == 1)
        {
          [_sequence setString: @""];
          _state
              = c == '['
                    ? 2
                    : (c == ']' || c == 'P' || c == '^' || c == '_' ? 3 : 0);
        }
      else if (_state == 2)
        {
          if (c >= 0x40 && c <= 0x7e)
            {
              if (c == 'm')
                [self applyStyle];
              _state = 0;
            }
          else if ([_sequence length] < 1024)
            [_sequence appendFormat: @"%C", c];
          else
            _state = 0;
        }
      else if (_state == 3)
        {
          if (c == 7)
            _state = 0;
          else if (c == 27)
            _state = 4;
        }
      else if (_state == 4)
        _state = c == '\\' || c == 7 ? 0 : 3;
      start = i + 1;
    }
  if (start < [text length])
    [result
        appendAttributedString: AUTORELEASE ([[NSAttributedString alloc]
                                   initWithString: [text
                                                      substringFromIndex: start]
                                       attributes: _attributes])];
  return result;
}

@end
