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

#ifndef _YCODEEDITORDOCUMENT_H_
#define _YCODEEDITORDOCUMENT_H_

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@class YCodeEditorController;
@class YCodeSyntaxHighlighter;

/** Bundle principal classes subclass YCodeEditorDocument and implement this protocol.
 * Higher priorities win; text is the fallback. API version 1 uses manual ownership.
 */
@protocol YCodeEditorPlugin
+ (NSUInteger) editorAPIVersion;
+ (NSString *) editorIdentifier;
+ (NSString *) editorKind;
+ (NSInteger) editorPriority;
+ (BOOL) canOpenFilePath: (NSString *)path;
@end

@interface YCodeEditorDocument : NSObject <YCodeEditorPlugin>
{
  NSString *_filePath;
  BOOL _modified;
  BOOL _externalChange;
  NSUndoManager *_undoManager;
  NSDate *_lastModified;

  // Editor controller reference
  YCodeEditorController *_editorController;
}

/**
 * Initialization
 */
- (id) initWithFilePath: (NSString *)filePath;
- (id) initWithFilePath: (NSString *)filePath content: (NSString *)content;

/**
 * File properties
 */
- (NSString *) filePath;
- (void) setFilePath: (NSString *)filePath;
- (NSString *) fileName;
- (NSString *) fileExtension;
/** Encoding used to save text, or nil for non-text editors. */
- (NSString *) fileEncodingName;

/**
 * Content management
 */
- (NSString *) content;
- (void) setContent: (NSString *)content;
- (BOOL) isModified;
- (void) setModified: (BOOL)modified;
- (NSDate *) lastModified;

/**
 * UI Components
 */
/** Non-text editors return nil from textView and syntaxHighlighter. */
- (BOOL) isEditable;
/** Subclasses write their own format; saveToFile handles prompts and notifications. */
- (BOOL) writeContentsToFile;
- (BOOL) isImageDocument;
+ (BOOL) isSoundFilePath: (NSString *)path;
- (BOOL) isSoundDocument;
- (NSImage *) image;
- (NSView *) editorView;
- (NSTextView *) textView;
- (NSScrollView *) scrollView;

/**
 * File operations
 */
/** Returns a print operation for a snapshot of the text, or nil for non-text editors. */
- (NSPrintOperation *) printOperationWithPrintInfo: (NSPrintInfo *)info;
- (BOOL) loadFromFile;
- (BOOL) saveToFile;
- (BOOL) reloadFromFile;
- (void) checkForExternalChanges;
- (BOOL) hasExternalChanges;

/**
 * Text operations
 */
- (void) insertText: (NSString *)text atLocation: (NSUInteger)location;
- (NSString *) selectedText;
- (NSRange) selectedRange;
- (void) setSelectedRange: (NSRange)range;

/**
 * Syntax highlighting
 */
- (YCodeSyntaxHighlighter *) syntaxHighlighter;
- (void) applySyntaxHighlighting;

/**
 * Editor controller
 */
- (YCodeEditorController *) editorController;
- (void) setEditorController: (YCodeEditorController *)controller;

@end

#endif // _YCODEEDITORDOCUMENT_H_
