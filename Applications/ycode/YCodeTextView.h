/*
    YCodeTextView.h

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

#ifndef _YCODETEXTVIEW_H_
#define _YCODETEXTVIEW_H_

#import <AppKit/AppKit.h>

@class YCodeIndentation;

/** Source editor with ProjectCenter indentation and selection rules. */
@interface YCodeTextView : NSTextView
{
  YCodeIndentation *_indentation;
  NSString *_filePath;
  NSUInteger editorIndentWidth;
  NSUInteger editorTabWidth;
  BOOL editorUsesTabs;
  BOOL editorIndentSettingsLoaded;
  BOOL _fittingViewport;
  BOOL _completionActive;
#ifdef GNUSTEP
  BOOL _selectingForNavigation;
#endif
  NSDictionary *_delimiterMatches;
  NSRange _matchingDelimiterRange;
}

/** Selects a navigation target without publishing it to the pasteboard. */
- (void) selectRangeForNavigation: (NSRange)range;

/**
 * Associates the receiver with the supplied filesystem path.
 */
- (void) setFilePath: (NSString *)path;

/**
 * Returns the effective tab width in character columns.
 */
- (NSUInteger) editorTabWidth;

/**
 * Returns the effective control-statement indentation width in columns.
 */
- (NSUInteger) editorIndentWidth;

/**
 * Returns whether indentation uses tab characters instead of spaces.
 */
- (BOOL) editorUsesTabs;

/**
 * Sets the editor tab width and refreshes paragraph tab stops.
 */
- (void) setEditorTabWidth: (NSUInteger)width;

/**
 * Sets whether indentation inserts tab characters.
 */
- (void) setEditorUsesTabs: (BOOL)usesTabs;

/**
 * Updates paragraph tab stops to match the current font and tab width.
 */
- (void) updateEditorParagraphStyle;

/**
 * Adds or removes the language's line-comment prefix on selected lines.
 */
- (IBAction) toggleLineComment: (id)sender;
/** Applies the active provider's formatting edit through normal undo handling. */
- (IBAction) formatLanguageDocument: (id)sender;
/** Runs the command metadata stored in the sender's representedObject. */
- (IBAction) performLanguageCommand: (id)sender;

/**
 * Replaces tabs with spaces using the effective tab width.
 */
- (IBAction) convertTabsToSpaces: (id)sender;
@end

#endif
