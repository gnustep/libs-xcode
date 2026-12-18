/*
   Project: Ycode

   Copyright (C) 2018 Free Software Foundation

   Author: Gregory John Casamento,,,

   Created: 2018-12-17 20:02:20 -0500 by heron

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

#ifndef _YCEDITORVIEW_H_
#define _YCEDITORVIEW_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class YCodeEditorDocument;
@class YCodeSyntaxHighlighter;
@class YCEditorLineNumberView;
@class YCodeDebugger;

/**
 * Legacy source-editor container providing text operations, settings, and a
 * line-number ruler. Folding entry points are placeholders.
 */
@interface YCEditorView : NSView <NSTextViewDelegate>
{
  NSScrollView *_scrollView;
  NSTextView *_textView;
  NSRulerView *_lineNumberView;

  YCodeEditorDocument *_document;
  YCodeSyntaxHighlighter *_syntaxHighlighter;

  // Editor settings
  NSFont *_font;
  NSColor *_textColor;
  NSColor *_backgroundColor;
  NSColor *_selectionColor;
  NSColor *_currentLineColor;

  BOOL _showLineNumbers;
  BOOL _highlightCurrentLine;
  BOOL _autoIndent;
  BOOL _syntaxHighlighting;

  NSInteger _tabWidth;
  BOOL _useSpacesForTabs;

  // Find and replace
  NSString *_findString;
  NSString *_replaceString;
  BOOL _caseSensitive;
  BOOL _useRegex;
}

/* Document association */
/**
 * Returns the editor document associated with this view.
 */
- (YCodeEditorDocument *) document;

/**
 * Sets the editor document associated with this view.
 */
- (void) setDocument: (YCodeEditorDocument *)document;

/* Text view access */
/**
 * Returns the underlying text view, or nil for an editor without text.
 */
- (NSTextView *) textView;

/**
 * Returns the scroll view containing the editor content.
 */
- (NSScrollView *) scrollView;

/* Content management */
/**
 * Returns the current editor text.
 */
- (NSString *) text;

/**
 * Sets the current editor text.
 */
- (void) setText: (NSString *)text;

/**
 * Returns whether the editor has a nonempty selection.
 */
- (BOOL) hasSelection;

/**
 * Returns the text in the selected character range.
 */
- (NSString *) selectedText;

/**
 * Returns the selected UTF-16 character range.
 */
- (NSRange) selectedRange;

/**
 * Sets the selected UTF-16 character range.
 */
- (void) setSelectedRange: (NSRange)range;

/* Editor settings */
/**
 * Returns the font used to display editor text.
 */
- (NSFont *) font;

/**
 * Sets the font used to display editor text.
 */
- (void) setFont: (NSFont *)font;

/**
 * Returns the foreground color used for plain editor text.
 */
- (NSColor *) textColor;

/**
 * Sets the foreground color used for plain editor text.
 */
- (void) setTextColor: (NSColor *)color;

/**
 * Returns the background color of the editor.
 */
- (NSColor *) backgroundColor;

/**
 * Sets the background color of the editor.
 */
- (void) setBackgroundColor: (NSColor *)color;

/**
 * Returns whether line-number rulers are enabled.
 */
- (BOOL) showLineNumbers;

/**
 * Sets whether line-number rulers are enabled.
 */
- (void) setShowLineNumbers: (BOOL)show;

/**
 * Returns whether the current source line is highlighted.
 */
- (BOOL) highlightCurrentLine;

/**
 * Sets whether the current source line is highlighted.
 */
- (void) setHighlightCurrentLine: (BOOL)highlight;

/**
 * Returns the tab width in character columns.
 */
- (NSInteger) tabWidth;

/**
 * Sets the tab width in character columns.
 */
- (void) setTabWidth: (NSInteger)width;

/**
 * Returns whether tab insertion uses spaces.
 */
- (BOOL) useSpacesForTabs;

/**
 * Sets whether tab insertion uses spaces.
 */
- (void) setUseSpacesForTabs: (BOOL)useSpaces;

/* Syntax highlighting */
/**
 * Returns whether syntax coloring is enabled.
 */
- (BOOL) syntaxHighlighting;

/**
 * Sets whether syntax coloring is enabled.
 */
- (void) setSyntaxHighlighting: (BOOL)highlighting;

/**
 * Returns the syntax highlighter associated with the editor, or nil for non-text
 * editors.
 */
- (YCodeSyntaxHighlighter *) syntaxHighlighter;

/**
 * Applies the configured syntax colors to the current text.
 */
- (void) applySyntaxHighlighting;

/* Text operations */
/**
 * Inserts text at the current selection.
 */
- (void) insertText: (NSString *)text;

/**
 * Inserts <var>text</var> at the specified UTF-16 character offset.
 */
- (void) insertText: (NSString *)text atLocation: (NSUInteger)location;

/**
 * Deletes the selected character range.
 */
- (void) deleteSelectedText;

/**
 * Selects all editor text.
 */
- (void) selectAll;

/**
 * Copies the selected editor text to the pasteboard.
 */
- (void) copy;

/**
 * Copies the selected editor text to the pasteboard and removes it.
 */
- (void) cut;

/**
 * Inserts text from the pasteboard at the current selection.
 */
- (void) paste;

/* Line operations */
/**
 * Returns the one-based line containing the insertion point.
 */
- (NSUInteger) currentLineNumber;

/**
 * Returns the number of source lines in the editor.
 */
- (NSUInteger) totalLineCount;

/**
 * Returns the UTF-16 range of the specified one-based source line.
 */
- (NSRange) rangeOfLine: (NSUInteger)lineNumber;

/**
 * Moves the insertion point to the specified one-based source line and
 * reveals it.
 */
- (void) goToLine: (NSUInteger)lineNumber;

/**
 * Selects and reveals the specified one-based source line.
 */
- (void) selectLine: (NSUInteger)lineNumber;

/* Find and replace */
/**
 * Finds and selects text using the supplied string-comparison options.
 */
- (void) findText: (NSString *)searchText
         options: (NSStringCompareOptions)options;

/**
 * Replaces occurrences of the search text using the supplied comparison
 * options.
 */
- (void) replaceText: (NSString *)searchText
           withText: (NSString *)replaceText
            options: (NSStringCompareOptions)options;

/**
 * Selects the next match for the stored search text.
 */
- (void) findNext;

/**
 * Selects the previous match for the stored search text.
 */
- (void) findPrevious;

/* Indentation */
/**
 * Increases indentation of the selected lines.
 */
- (void) indentSelectedLines;

/**
 * Decreases indentation of the selected lines.
 */
- (void) unindentSelectedLines;

/**
 * Reserved for language-aware line commenting; this legacy view currently
 * performs no action. The active source editor implements commenting in
 * YCodeTextView.
 */
- (void) commentSelectedLines;

/**
 * Reserved for language-aware removal of comments; this legacy view currently
 * performs no action.
 */
- (void) uncommentSelectedLines;

/* Folding (basic support) */
/**
 * Returns NO; folding detection is not implemented by this legacy editor
 * view.
 */
- (BOOL) canFoldAtLine: (NSUInteger)lineNumber;

/**
 * Reserved for folding support; the current implementation does not change
 * the text view.
 */
- (void) foldAtLine: (NSUInteger)lineNumber;

/**
 * Reserved for unfolding support; the current implementation does not change
 * the text view.
 */
- (void) unfoldAtLine: (NSUInteger)lineNumber;

@end

/* Line number view */
/**
 * Source ruler that combines line numbers with breakpoint and
 * execution-location indicators.
 */
@interface YCEditorRulerView : NSRulerView
{
  YCodeDebugger *_debugger;
  NSString *_debugFile;
  BOOL _debugGutterVisible;
}

/** Associate this source ruler with its project's debugger. */
- (void) setDebugger: (YCodeDebugger *)debugger
               file: (NSString *)file
             active: (BOOL)active;

/**
 * Returns whether the ruler's debugger gutter is active.
 */
- (BOOL) debugGutterVisible;

/** Apply ruler preferences without hiding the debugger gutter. */
- (void) updateRulerVisibility;

/** One-based source line at a point in ruler coordinates, or zero outside text. */
- (NSUInteger) sourceLineAtPoint: (NSPoint)point;
@end

/**
 * Line-number ruler associated with a YCEditorView.
 */
@interface YCEditorLineNumberView : NSRulerView
{
  YCEditorView *_editorView;
  NSColor *_backgroundColor;
  NSColor *_textColor;
  NSFont *_font;
}

/**
 * Initializes a line-number ruler for <var>editorView</var>.
 */
- (id) initWithEditorView: (YCEditorView *)editorView;

/**
 * Returns the view displaying the document's contents.
 */
- (YCEditorView *) editorView;

/**
 * Sets the view displaying the document's contents.
 */
- (void) setEditorView: (YCEditorView *)editorView;

@end

#endif // _YCEDITORVIEW_H_
