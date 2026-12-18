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

#import <Ycode/YcodePlugin.h>

/** Minimal editable UTF-8 document using the host's save and close handling. */
@interface YCSDKNoteDocument : YCodeEditorDocument
{
  NSScrollView *_view;
  NSTextView *_text;
}

@end
@implementation YCSDKNoteDocument
+ (NSString *) editorIdentifier
{
  return @"org.gnustep.ycode.sdk.editor";
}

+ (NSString *) editorKind
{
  return @"sdk-note";
}

+ (NSInteger) editorPriority
{
  return 100;
}

+ (BOOL) canOpenFilePath: (NSString *)path
{
  return [[path pathExtension] isEqual: @"sdk-note"];
}

- (id) initWithFilePath: (NSString *)path
{
  self = [super initWithFilePath: path];
  if (self)
    {
      _view = [[NSScrollView alloc] initWithFrame: NSMakeRect (0, 0, 400, 300)];
      [_view setHasVerticalScroller: YES];
      [_view setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      _text = [[NSTextView alloc] initWithFrame: NSMakeRect (0, 0, 380, 300)];
      [_text setRichText: NO];
      [_text setAllowsUndo: YES];
      [_text setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [_text setDelegate: self];
      [_view setDocumentView: _text];
    }
  return self;
}

- (void) dealloc
{
  [_text setDelegate: nil];
  [_text release];
  [_view release];
  [super dealloc];
}

- (NSView *) editorView
{
  return _view;
}

- (NSTextView *) textView
{
  return _text;
}

- (NSScrollView *) scrollView
{
  return _view;
}

- (BOOL) isEditable
{
  return YES;
}

- (NSString *) content
{
  return [_text string];
}

- (void) setContent: (NSString *)text
{
  [_text setString: text];
  [self setModified: YES];
}

- (void) textDidChange: (NSNotification *)notification
{
  [self setModified: YES];
}

- (NSUndoManager *) undoManagerForTextView: (NSTextView *)view
{
  return _undoManager;
}

- (BOOL) loadFromFile
{
  NSString *text = [NSString stringWithContentsOfFile: _filePath
                                             encoding: NSUTF8StringEncoding
                                                error: NULL];
  if (!text)
    return NO;
  [_text setString: text];
  ASSIGN (_lastModified,
          [[[NSFileManager defaultManager] attributesOfItemAtPath: _filePath
                                                            error: NULL]
              fileModificationDate]);
  [self setModified: NO];
  return YES;
}

- (BOOL) writeContentsToFile
{
  return [[_text string] writeToFile: _filePath
                          atomically: YES
                            encoding: NSUTF8StringEncoding
                               error: NULL];
}

@end
