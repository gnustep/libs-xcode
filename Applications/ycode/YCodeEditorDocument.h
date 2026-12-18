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

/** Current editor document or its displayed state changed. Post with the
 * document's editorController as object when a plugin changes inspector data.
 */
extern NSString *const YCodeCurrentDocumentDidChangeNotification;

/** Version of the editor-document plugin protocol. */
#define YCodeEditorAPIVersion 1

@class YCodeEditorController;
@class YCodeSyntaxHighlighter;

/** Bundle principal classes subclass YCodeEditorDocument and implement this protocol.
 * Higher priorities win; text is the fallback. API version 1 uses manual ownership.
 */
@protocol YCodeEditorPlugin
/**
 * Returns the editor bundle API version supported by the class.
 */
+ (NSUInteger) editorAPIVersion;

/**
 * Returns the unique editor identifier used for bundle registration.
 */
+ (NSString *) editorIdentifier;

/**
 * Returns the editor kind used for interface and capability selection.
 */
+ (NSString *) editorKind;

/**
 * Returns the selection priority; larger values take precedence over other
 * matching editors.
 */
+ (NSInteger) editorPriority;

/**
 * Returns whether this editor class can open <var>path</var>.
 */
+ (BOOL) canOpenFilePath: (NSString *)path;
@end

/**
 * Base class and factory for editor documents. Direct initialization selects
 * a registered editor subclass; subclasses provide their own content views
 * and file I/O.
 */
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

/* Initialization */
/**
 * Initializes an editor for <var>filePath</var>. Allocating the base class
 * selects a registered editor subclass.
 */
- (id) initWithFilePath: (NSString *)filePath;

/**
 * Initializes an editor for <var>filePath</var> and supplies its initial text
 * content.
 */
- (id) initWithFilePath: (NSString *)filePath content: (NSString *)content;

/* File properties */
/**
 * Returns the filesystem path associated with the document or navigator item.
 */
- (NSString *) filePath;

/**
 * Associates the receiver with the supplied filesystem path.
 */
- (void) setFilePath: (NSString *)filePath;

/**
 * Returns the last path component of the document's filename.
 */
- (NSString *) fileName;

/**
 * Returns the filename extension used for language selection.
 */
- (NSString *) fileExtension;

/** Encoding used to save text, or nil for non-text editors. */
- (NSString *) fileEncodingName;

/* Content management */
/**
 * Returns the subclass-provided text content. The base implementation returns
 * an empty string.
 */
- (NSString *) content;

/**
 * Replaces text content in subclasses that support text editing. The base
 * implementation does nothing.
 */
- (void) setContent: (NSString *)content;

/**
 * Returns whether the document has unsaved changes.
 */
- (BOOL) isModified;

/**
 * Marks an editable document as modified and notifies observers. Clearing the
 * flag also clears the external-change conflict state.
 */
- (void) setModified: (BOOL)modified;

/**
 * Returns the last recorded modification date.
 */
- (NSDate *) lastModified;

/* UI Components */
/**
 * Returns whether the document permits editing. The base implementation
 * returns NO; editable subclasses override this method.
 */
- (BOOL) isEditable;

/**
 * Writes the subclass's file format and returns whether writing succeeded.
 * The base implementation returns NO. Use -saveToFile for conflict prompts
 * and notifications.
 */
- (BOOL) writeContentsToFile;

/**
 * Returns whether the document provides an image editor.
 */
- (BOOL) isImageDocument;

/**
 * Returns whether the registered editor selected for <var>path</var> has the
 * sound editor kind.
 */
+ (BOOL) isSoundFilePath: (NSString *)path;

/**
 * Returns whether the document provides a sound editor.
 */
- (BOOL) isSoundDocument;

/**
 * Returns the image displayed by an image editor, or nil for other document
 * kinds.
 */
- (NSImage *) image;

/**
 * Returns the subclass-provided content view. The base implementation returns
 * nil.
 */
- (NSView *) editorView;

/**
 * Returns the document's text view, or nil for a non-text editor.
 */
- (NSTextView *) textView;

/**
 * Returns the subclass-provided scroll view, or nil when no scroll view is
 * exposed.
 */
- (NSScrollView *) scrollView;

/* File operations */
/** Returns a print operation for a snapshot of the text, or nil for non-text editors. */
- (NSPrintOperation *) printOperationWithPrintInfo: (NSPrintInfo *)info;

/**
 * Loads the document's contents from disk in a concrete editor subclass.
 * Returns whether loading succeeded; the base implementation returns NO.
 */
- (BOOL) loadFromFile;

/**
 * Saves the document, prompting about external changes when necessary.
 * Returns NO on failure or cancellation.
 */
- (BOOL) saveToFile;

/**
 * Reloads disk contents after resolving unsaved changes, returning whether
 * reloading succeeded.
 */
- (BOOL) reloadFromFile;

/**
 * Subclass hook to compare disk contents with the editor and refresh or flag
 * a conflict. The base implementation does nothing.
 */
- (void) checkForExternalChanges;

/**
 * Returns whether disk contents changed while the editor had unsaved changes.
 */
- (BOOL) hasExternalChanges;

/* Text operations */
/**
 * Inserts text at a UTF-16 character offset in supporting subclasses. The
 * base implementation does nothing.
 */
- (void) insertText: (NSString *)text atLocation: (NSUInteger)location;

/**
 * Returns the selected text in a text editor. The base implementation returns
 * an empty string.
 */
- (NSString *) selectedText;

/**
 * Returns the selected UTF-16 range in a text editor. The base implementation
 * returns a zero-length range at NSNotFound.
 */
- (NSRange) selectedRange;

/**
 * Changes the selected UTF-16 range in supporting text editors. The base
 * implementation does nothing.
 */
- (void) setSelectedRange: (NSRange)range;

/* Syntax highlighting */
/**
 * Returns the syntax highlighter associated with the editor, or nil for non-text
 * editors.
 */
- (YCodeSyntaxHighlighter *) syntaxHighlighter;

/**
 * Subclass hook to recolor editor text. The base implementation does nothing.
 */
- (void) applySyntaxHighlighting;

/* Editor controller */
/**
 * Returns the controller managing this document's editor tabs.
 */
- (YCodeEditorController *) editorController;

/**
 * Sets the controller managing this document's editor tabs.
 */
- (void) setEditorController: (YCodeEditorController *)controller;

@end

#endif // _YCODEEDITORDOCUMENT_H_
