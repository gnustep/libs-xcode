/*
    YCodeIndentation.h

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
#ifndef _YCodeIndentation_h_
#define _YCodeIndentation_h_

#import "YCodeTextView.h"
BOOL YCodeIsClosingDelimiter (unichar character);
NSInteger YCodeControlStatementIndex (NSString *string, NSInteger index);

@interface YCodeIndentation : NSObject
{
  YCodeTextView *_owner; /* Non-retained back reference. */
}

- (id) initWithOwner: (YCodeTextView *)owner;
- (NSString *) indentStringForColumnCount: (NSUInteger)columns;
- (NSInteger) leadingWhitespaceLengthOfLineAtIndex: (NSInteger)index
                                        forString: (NSString *)string;
- (NSUInteger) indentColumnsForLineAtIndex: (NSUInteger)index
                                forString: (NSString *)string;
- (NSInteger) indentForLineAtIndex: (NSInteger)index
                        forString: (NSString *)string;
- (NSInteger) indentAfterNewlineAtIndex: (NSInteger)index
                             forString: (NSString *)string;
- (NSInteger) indentForClosingDelimiterAtIndex: (NSInteger)index
                                    forString: (NSString *)string;
- (BOOL) lineBeforeIndexIsControlStatement: (NSInteger)index
                                forString: (NSString *)string;
- (NSInteger) lineStartIndexForIndex: (NSInteger)index
                          forString: (NSString *)string;
- (NSInteger) lineEndIndexForIndex: (NSInteger)index
                        forString: (NSString *)string;
@end
#endif
