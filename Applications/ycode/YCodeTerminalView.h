/*
   Copyright (C) 2026 Free Software Foundation

   This file is part of Ycode and is distributed under the GNU General
   Public License, version 3 or (at your option) any later version.
   See COPYING for details. There is no warranty.
*/

#ifndef _YCODETERMINALVIEW_H_
#define _YCODETERMINALVIEW_H_

#import <AppKit/AppKit.h>
#import "YCodeTerminalParser.h"

/**
 * Zero-based terminal cursor coordinates expressed as a row and column.
 */
typedef struct
{
  int row, col;
} YCodeTerminalPosition;

/**
 * Terminal cell rectangle expressed as start and end row/column coordinates.
 */
typedef struct
{
  int start_row, end_row, start_col, end_col;
} YCodeTerminalRect;

/** A project-local interactive terminal. All screen and PTY I/O is on the main thread. */
@interface YCodeTerminalView : NSView <YCodeTerminalScreen>
{
  YCodeTerminalParser *_terminal;
  YCodeTerminalPosition _cursor;
  NSMutableArray *_history;
  NSMutableData *_pendingInput;
  NSString *_directory;
  NSFont *_font;
  NSFont *_boldFont;
  NSColor *_foregroundColor, *_backgroundColor, *_cursorColor;
  NSInteger _preferredCursorShape;
  NSUInteger _scrollbackLimit;
  BOOL _audibleBell, _allowCursorBlink;
  NSTimer *_timer;
  int _master;
  int _child;
  int _rows, _columns;
  CGFloat _cellWidth, _cellHeight;
  NSScroller *_historyScroller;
  CGFloat _wheelRemainder;
  NSInteger _scrollOffset;
  NSInteger _selectionStart, _selectionEnd;
  BOOL _cursorVisible, _alternateScreen, _mouseReporting;
  BOOL _ended;
  BOOL _outputOnly;
  BOOL _blinkOn, _cursorBlink;
  int _cursorShape;
  NSTimeInterval _lastBlink;
}

/** Starts an interactive shell in directory. Repeated calls preserve a running shell. */
- (BOOL) startInDirectory: (NSString *)directory error: (NSError **)error;

/** Hangs up the terminal and reaps its shell, without blocking the UI. */
- (void) stop;

/**
 * Returns whether the interactive shell process is still active.
 */
- (BOOL) isRunning;

/**
 * Restarts the shell in its previous working directory; does nothing if no
 * directory has been set.
 */
- (void) restart: (id)sender;

/**
 * Copies the selected terminal cells to the general pasteboard.
 */
- (void) copy: (id)sender;

/**
 * Sends general-pasteboard text to the terminal process, honoring
 * bracketed-paste mode.
 */
- (void) paste: (id)sender;

/**
 * Selects the terminal's scrollback and current screen contents.
 */
- (void) selectAll: (id)sender;

/** Clear the screen for read-only process output, stopping any shell.
 * Newlines advance to column zero; carriage returns and ANSI controls retain
 * their terminal semantics. Feed subsequent chunks with consumeData:.
 */
- (void) resetOutput;

/** Feed terminal bytes, preserving parser state across partial sequences. */
- (void) consumeData: (NSData *)data;

/** Queue input for the PTY without blocking on a slow reader. */
- (void) sendData: (NSData *)data;

/**
 * Returns plain text for the current screen grid, excluding scrollback and
 * retaining cell padding and row newlines.
 */
- (NSString *) screenText;
@end
#endif
