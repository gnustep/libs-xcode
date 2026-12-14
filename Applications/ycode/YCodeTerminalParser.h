/*
 * This file is part of Terminal.app.
 * Copyright (C) 2026 Terminal contributors.
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License, version 3 or later.
 * This program is distributed WITHOUT ANY WARRANTY; without even the implied
 * warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
 * See <https://www.gnu.org/licenses/> for a copy of the license.
 */

#ifndef YCodeTerminalParser_h
#define YCodeTerminalParser_h

#import "YCodeTerminalTypes.h"
#import <AppKit/NSEvent.h>
#import <Foundation/Foundation.h>

/** UTF-8 VT100/ANSI terminal with the xterm extensions used by text programs.
   All state belongs to this instance; the screen is a non-owning delegate. */
@interface YCodeTerminalParser : NSObject
{
  id<YCodeTerminalScreen> ts;
  int width, height, x, y, top, bottom, left, right;
  YCodeTerminalCell *primaryCells, *alternateCells, *cells;
  unsigned char *tabs, *dirtyRows;
  int cursorShape, mouseMode, mouseButton, mouseRow, mouseColumn;
  BOOL cursorBlink, focusReporting, mouseSGR, mouseUTF8;
  BOOL alternate, wrapPending, autoWrap, originMode, insertMode, newlineMode;
  BOOL cursorVisible, applicationCursor, applicationKeypad, bracketedPaste;
  BOOL leftRightMode, screenReverse;
  int savedX[2], savedY[2];
  BOOL savedWrap[2], savedOrigin[2];
  unsigned char savedCharset[2][4], savedShift[2];
  YCodeTerminalGlyph pen, savedPen[2];
  YCodeTerminalColor palette[256];
  unsigned char charset[4], shift, singleShift;
  uint32_t lastCharacter, utfValue, utfMinimum;
  int utfRemaining;
  int parseState, stringState, charsetSlot;
  char leader, intermediate;
  int parameters[32], parameterCount;
  BOOL colonParameter[32], invalidSequence, stringOverflow;
  NSMutableData *controlString;
}

/**
 * Initializes an independent terminal of the specified cell dimensions. The
 * screen callback object is not retained.
 */
- (id) initWithTerminalScreen: (id<YCodeTerminalScreen>)screen
                       width: (int)width
                      height: (int)height;

/**
 * Consumes the specified byte count, preserving UTF-8 and escape-sequence
 * state across calls.
 */
- (void) processBytes: (const char *)bytes length: (NSUInteger)length;

/**
 * Resizes the terminal cell grid and updates screen and scrollback state.
 */
- (void) setTerminalScreenWidth: (int)width height: (int)height;

/**
 * Encodes a key event according to the terminal's active input modes and
 * sends it through the screen callback.
 */
- (void) handleKeyEvent: (NSEvent *)event;

/**
 * Sends UTF-8 text through the screen callback, converting line feeds to
 * carriage returns and honoring bracketed-paste mode.
 */
- (void) sendString: (NSString *)text;

/**
 * Resets terminal modes and parser state. A hard reset also clears screen
 * contents and restores the palette.
 */
- (void) reset: (BOOL)hard;

/**
 * Copies the glyph at a zero-based row and column into <var>glyph</var>.
 * Returns NO for coordinates outside the grid.
 */
- (BOOL) getGlyph: (YCodeTerminalGlyph *)glyph row: (int)row column: (int)column;

/**
 * Resolves an indexed terminal color through the current palette; other color
 * kinds retain their meaning.
 */
- (YCodeTerminalColor) resolvedColor: (YCodeTerminalColor)color;

/**
 * Sends a focus event when terminal focus reporting is enabled.
 */
- (void) focusChanged: (BOOL)focused;

/**
 * Encodes a mouse event at zero-based cell coordinates according to the
 * active mouse-reporting mode.
 */
- (void) mouseAtRow: (int)row
            column: (int)column
            button: (int)button
           pressed: (BOOL)pressed
         modifiers: (NSUInteger)flags;
@end

#endif
