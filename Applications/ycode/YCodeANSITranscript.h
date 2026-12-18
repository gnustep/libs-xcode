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

#ifndef YCODE_ANSI_TRANSCRIPT_H
#define YCODE_ANSI_TRANSCRIPT_H
#import <AppKit/AppKit.h>

/** Stateful ANSI transcript decoder. Cursor controls are consumed: these panes
   are append-only transcripts, rather than terminal emulators. */
@interface YCodeANSITranscript : NSObject
{
  NSMutableDictionary *_attributes;
  NSMutableString *_sequence;
  NSUInteger _state;
  NSFont *_font;
  NSColor *_foregroundColor;
  BOOL _bold;
}

/**
 * Initializes an ANSI transcript decoder with the base font and default
 * foreground color used after a style reset.
 */
- (id) initWithFont: (NSFont *)font foregroundColor: (NSColor *)color;

/**
 * Returns attributed text for the next output chunk. ANSI style and
 * partial-sequence state persist between calls; cursor controls and control
 * strings are consumed without screen emulation.
 */
- (NSAttributedString *) decode: (NSString *)text;

/**
 * Sets the font used to display editor text.
 */
- (void) setFont: (NSFont *)font;
@end

#endif
