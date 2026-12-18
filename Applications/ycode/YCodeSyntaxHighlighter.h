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

#ifndef _YCODESYNTAXHIGHLIGHTER_H_
#define _YCODESYNTAXHIGHLIGHTER_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

/**
 * Applies language-definition token colors to text views using shared editor
 * color preferences.
 */
@interface YCodeSyntaxHighlighter : NSObject
{
  NSString *_fileExtension;
  NSTextView *_textView;

  // Color schemes
  NSColor *_keywordColor;
  NSColor *_stringColor;
  NSColor *_commentColor;
  NSColor *_numberColor;
  NSColor *_preprocessorColor;
  NSColor *_typeColor;
  NSColor *_symbolColor;
  NSColor *_constantColor;

  BOOL _highlightStringKeys;
  NSRegularExpression *_annotationPattern;
  // Language patterns
  NSRegularExpression *_numberPattern;
  NSRegularExpression *_preprocessorPattern;
  NSRegularExpression *_keywordPattern;
  NSRegularExpression *_typePattern;
  NSRegularExpression *_symbolPattern;
  NSRegularExpression *_constantPattern;
  NSRegularExpression *_literalPattern;
}

/* Initialization */
/**
 * Initializes syntax highlighting for the supplied filename extension.
 */
- (id) initWithFileExtension: (NSString *)extension;

/* File extension and language */
/**
 * Returns the filename extension used for language selection.
 */
- (NSString *) fileExtension;

/**
 * Sets the filename extension used for language selection.
 */
- (void) setFileExtension: (NSString *)extension;

/**
 * Returns the language associated with the configured file extension.
 */
- (NSString *) language;

/* Text view association */
/**
 * Returns the underlying text view, or nil for an editor without text.
 */
- (NSTextView *) textView;

/**
 * Sets the underlying text view.
 */
- (void) setTextView: (NSTextView *)textView;

/* Color scheme */
/**
 * Returns the keys of shared editor and syntax-color preferences.
 */
+ (NSArray *) colorPreferenceKeys;

/**
 * Returns the saved editor color for the preference key, or its default.
 */
+ (NSColor *) preferredColorForKey: (NSString *)key;

/**
 * Saves the editor color for the preference key and notifies open editors.
 */
+ (void) setPreferredColor: (NSColor *)color forKey: (NSString *)key;

/**
 * Restores the default syntax and editor colors.
 */
+ (void) resetColorPreferences;

/**
 * Reloads this highlighter's colors from user preferences.
 */
- (void) loadPreferredColors;

/**
 * Returns a contrasting plain-text color for the supplied background.
 */
+ (NSColor *) plainTextColorForBackground: (NSColor *)background;

/**
 * Returns the color used for language keywords.
 */
- (NSColor *) keywordColor;

/**
 * Sets the color used for language keywords.
 */
- (void) setKeywordColor: (NSColor *)color;

/**
 * Returns the color used for string literals.
 */
- (NSColor *) stringColor;

/**
 * Sets the color used for string literals.
 */
- (void) setStringColor: (NSColor *)color;

/**
 * Returns the color used for source comments.
 */
- (NSColor *) commentColor;

/**
 * Sets the color used for source comments.
 */
- (void) setCommentColor: (NSColor *)color;

/**
 * Returns the color used for numeric literals.
 */
- (NSColor *) numberColor;

/**
 * Sets the color used for numeric literals.
 */
- (void) setNumberColor: (NSColor *)color;

/**
 * Returns the color used for preprocessor directives.
 */
- (NSColor *) preprocessorColor;

/**
 * Sets the color used for preprocessor directives.
 */
- (void) setPreprocessorColor: (NSColor *)color;

/**
 * Returns the color used for type names.
 */
- (NSColor *) typeColor;

/**
 * Sets the color used for type names.
 */
- (void) setTypeColor: (NSColor *)color;

/**
 * Returns the color used for language symbols.
 */
- (NSColor *) symbolColor;

/**
 * Returns the color used for named constants.
 */
- (NSColor *) constantColor;

/* Highlighting operations */
/**
 * Applies syntax colors to the associated text view's entire contents.
 */
- (void) highlightText;

/**
 * Applies syntax colors in the supplied UTF-16 character range.
 */
- (void) highlightRange: (NSRange)range;

/**
 * Restores plain-text coloring in the associated text view.
 */
- (void) removeHighlighting;

/* Language-specific setup */
/**
 * Loads the token patterns and language-specific options for the configured
 * extension.
 */
- (void) setupLanguagePatterns;

@end

#endif // _YCODESYNTAXHIGHLIGHTER_H_
