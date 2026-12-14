/*
 * This file is part of Terminal.app.
 * Copyright (C) 2026 Terminal contributors.
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License, version 3 or later.
 * This program is distributed WITHOUT ANY WARRANTY; without even the implied
 * warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
 * See <https://www.gnu.org/licenses/> for a copy of the license.
 */

/*
copyright 2002 Alexander Malmberg <alexander@malmberg.org>

This file is a part of Terminal.app. Terminal.app is free software; you
can redistribute it and/or modify it under the terms of the GNU General
Public License as published by the Free Software Foundation; version 2
of the License. See COPYING or main.m for more information.
*/

#ifndef YCodeTerminalTypes_h
#define YCodeTerminalTypes_h

#import <Foundation/Foundation.h>
#include <stdint.h>

@class NSEvent;

/* Application-owned terminal data. No external emulator ABI is exposed. */
/**
 * Discriminant selecting direct RGB, indexed palette, or default
 * foreground/background colors.
 */
typedef enum
{
  /** Use explicit RGB components. */
  YCodeTerminalColorRGB,
  /** Look up the palette index. */
  YCodeTerminalColorIndexed,
  /** Use the view's default foreground. */
  YCodeTerminalColorDefaultForeground,
  /** Use the view's default background. */
  YCodeTerminalColorDefaultBackground
} YCodeTerminalColorKind;

/**
 * Tagged terminal color. The kind selects the palette index, RGB components
 * in the range 0 through 255, or a view-supplied default.
 */
typedef struct
{
  /** Selects which color representation is active. */
  YCodeTerminalColorKind kind;
  /** Palette slot for an indexed color. */
  unsigned char index;
  struct
  {
    unsigned char red, green, blue;
  } rgb;
} YCodeTerminalColor;

/**
 * Terminal glyph with up to six Unicode scalars, cell width, attribute flags,
 * and foreground/background colors. Width zero marks a continuation cell.
 */
typedef struct
{
  /** Base Unicode scalar and following combining scalars; unused entries are zero. */
  uint32_t chars[6];
  /** Cell width: zero for a continuation, one for ordinary text, two for wide glyphs. */
  unsigned char width;
  /** Bitwise combination of terminal presentation flags. */
  unsigned short attributes;
  /** Unresolved foreground and background colors. */
  YCodeTerminalColor fg, bg;
} YCodeTerminalGlyph;

/**
 * Bit flags combined in YCodeTerminalGlyph attributes to control terminal
 * text presentation and protection.
 */
enum
{
  /** Bold text. */
  YCodeTerminalBold = 1,
  /** Single underline. */
  YCodeTerminalUnderline = 2,
  /** Exchange foreground and background. */
  YCodeTerminalReverse = 4,
  /** Blinking text. */
  YCodeTerminalBlink = 8,
  /** Hide the glyph while retaining its cells. */
  YCodeTerminalConceal = 16,
  /** Italic text. */
  YCodeTerminalItalic = 32,
  /** Strike through the glyph. */
  YCodeTerminalStrike = 64,
  /** Protect the cell from selective erase. */
  YCodeTerminalProtected = 128,
  /** Dim foreground intensity. */
  YCodeTerminalDim = 256,
  /** Double underline. */
  YCodeTerminalDoubleUnderline = 512
};

/**
 * Scrollback cell retaining the original glyph and resolved display colors.
 * Legacy character and attribute fields accompany the full glyph for
 * compatibility.
 */
typedef struct
{
  /** Preserve full cells when history is restored after a resize. */
  YCodeTerminalGlyph originalCell;
  /** Resolved display colors; original palette indices stay in history. */
  YCodeTerminalColor foreground, background;
  /** Legacy UTF-16 character representation. */
  unichar ch;
  /** Legacy packed color representation. */
  unsigned char color;
  /** Legacy packed attributes; see the bit layout below. */
  unsigned char attr;
  /*
bits
0,1   intensity, 0-2
2     underline
3     reverse
4     blink
5     unused
6     used as a selected flag internally
7     used as a dirty flag internally
*/
} YCodeTerminalCell;

/* Used as a marker. */
/**
 * Legacy cell marker for a character spanning multiple terminal cells.
 */
#define MULTI_CELL_GLYPH 0xfffe

/**
 * Screen and transport callbacks used by YCodeTerminalParser. Coordinates are
 * zero-based; buffers are borrowed for the duration of the callback.
 */
@protocol YCodeTerminalScreen
/**
 * Writes the specified byte count to the terminal's process transport.
 */
- (void) ts_sendCString: (const char *)bytes length: (int)length;

/**
 * Moves the displayed cursor to the zero-based column and row.
 */
- (void) ts_goto: (int)column row: (int)row;

/**
 * Marks the specified zero-based screen row for redrawing.
 */
- (void) ts_damageRow: (int)row;

/**
 * Receives a terminal title request; the screen may ignore it to preserve
 * application window titles.
 */
- (void) ts_setTitle: (NSString *)title type: (int)type;

/**
 * Updates whether the terminal cursor should be displayed.
 */
- (void) ts_setCursorVisible: (BOOL)visible;

/**
 * Updates the terminal-selected cursor shape and blinking mode.
 */
- (void) ts_setCursorShape: (int)shape blink: (BOOL)blink;

/**
 * Notifies the view that the alternate screen was entered or left.
 */
- (void) ts_setAlternateScreen: (BOOL)alternate;

/**
 * Updates whether mouse events should be sent to the terminal process.
 */
- (void) ts_setMouseReporting: (BOOL)enabled;

/**
 * Requests the terminal's bell indication.
 */
- (void) ts_bell;

/**
 * Discards saved scrollback lines.
 */
- (void) ts_clearScrollback;

/**
 * Copies a row of <var>count</var> cells into scrollback before it leaves the
 * screen.
 */
- (void) ts_appendScrollback: (const YCodeTerminalCell *)cells count: (int)count;

/**
 * Restores the newest history row into the supplied cell buffer and removes
 * it from history. Returns NO if history is empty.
 */
- (BOOL) ts_popScrollback: (YCodeTerminalCell *)cells count: (int)count;
@end
#endif
