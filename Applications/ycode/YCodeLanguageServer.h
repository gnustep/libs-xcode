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

#ifndef YCODE_LANGUAGE_SERVER_H
#define YCODE_LANGUAGE_SERVER_H
#import <Foundation/Foundation.h>

@class YCodeLanguageServer;
@class YCodeLanguageServerWriter;

/**
 * Receives asynchronous language-server request results and their original
 * request contexts.
 */
@protocol YCodeLanguageServerDelegate <NSObject>
/**
 * Receives an asynchronous request result and its original context. A non-nil
 * error describes a failed request; the result shape depends on the requested
 * LSP method.
 */
- (void) languageServer: (YCodeLanguageServer *)server
    receivedDefinition: (id)result
               context: (id)context
                 error: (NSString *)error;
@end

/** Informal callbacks preserve Objective-C 1 compatibility for optional features. */
@interface NSObject (YCodeLanguageServerFeatures)
/**
 * Receives diagnostic dictionaries for a source path together with the
 * synchronized text used to interpret their ranges.
 */
- (void) languageServer: (YCodeLanguageServer *)server
           diagnostics: (NSArray *)diagnostics
               forPath: (NSString *)path
                  text: (NSString *)text;
@end

/** Optional, asynchronous stdio LSP connection. All public methods run on the main thread. */
@interface YCodeLanguageServer : NSObject
{
  NSTask *_task;
  NSFileHandle *_input;
  NSFileHandle *_output;
  NSFileHandle *_errors;
  YCodeLanguageServerWriter *_writer;
  NSMutableData *_buffer;
  NSMutableDictionary *_documents;
  NSMutableDictionary *_requests;
  NSMutableArray *_pending;
  id<YCodeLanguageServerDelegate> _delegate;
  NSInteger _nextID;
  NSInteger _documentVersion;
  NSString *_compilationDatabaseDirectory;
  NSArray *_fallbackFlags;
  NSMutableDictionary *_fileStatus;
  NSMutableDictionary *_progress;
  NSDictionary *_serverConfiguration;
  NSInteger _syncKind;
  BOOL _saveIncludesText;
  BOOL _sendSave;
  BOOL _openClose;
  BOOL _ready;
  BOOL _failed;
}

/**
 * Returns the configured or discovered language-server executable, or nil
 * when unavailable.
 */
+ (NSString *) executablePath;
/** Resolves the configured stdio server for a source path. Disabled mode applies
 * to all servers; the custom executable preference overrides clangd only. */
+ (NSString *) executablePathForPath: (NSString *)path;
/** Selects a server configuration, stopping an incompatible running session. */
- (void) setServerConfiguration: (NSDictionary *)configuration;
/** Returns whether a document belongs to this server configuration. */
- (BOOL) acceptsPath: (NSString *)path;

/** Expand numeric snippet placeholders; unsupported transformations return nil. */
+ (NSString *) textForSnippet: (NSString *)snippet
                   selection: (NSRange *)selection;

/**
 * Returns the language-server language identifier associated with
 * <var>path</var>.
 */
+ (NSString *) languageIDForPath: (NSString *)path;

/**
 * Converts a UTF-16 text offset to a zero-based LSP line and character
 * dictionary.
 */
+ (NSDictionary *) positionForOffset: (NSUInteger)offset inText: (NSString *)text;

/**
 * Converts a zero-based LSP line and UTF-16 character position to an offset
 * in <var>text</var>.
 */
+ (NSUInteger) offsetForPosition: (NSDictionary *)position
                         inText: (NSString *)text;

/**
 * Initializes a language-server client with a non-retained response delegate.
 */
- (id) initWithDelegate: (id<YCodeLanguageServerDelegate>)delegate;

/**
 * Sets compiler arguments used when no compilation-database entry is
 * available.
 */
- (void) setFallbackFlags: (NSArray *)flags;

/**
 * Sets the compilation-database directory passed to the language server.
 */
- (void) setCompilationDatabaseDirectory: (NSString *)directory;

/**
 * Queues an LSP request for the document position. The delegate receives the
 * result with the supplied context.
 */
- (void) requestMethod: (NSString *)method
                 path: (NSString *)path
               offset: (NSUInteger)offset
              context: (id)context;

/**
 * Starts and initializes the language server in <var>directory</var>,
 * returning whether startup was initiated.
 */
- (BOOL) startInDirectory: (NSString *)directory;

/**
 * Stops the server process and clears pending requests and synchronized
 * document state.
 */
- (void) stop;

/**
 * Opens or updates the server's copy of the document with its current editor
 * text.
 */
- (void) synchronizePath: (NSString *)path text: (NSString *)text;

/**
 * Notifies the server that the document is closed and removes its tracked
 * version.
 */
- (void) closePath: (NSString *)path;

/**
 * Notifies the server that the document was saved.
 */
- (void) savedPath: (NSString *)path;

/**
 * Requests a definition at the UTF-16 offset; the delegate receives the
 * result and original context asynchronously.
 */
- (void) definitionForPath: (NSString *)path
                   offset: (NSUInteger)offset
                  context: (id)context;

/**
 * Returns whether the server task is running and the connection has not
 * failed.
 */
- (BOOL) isRunning;

/**
 * Returns the tracked document-version dictionary for validating semantic
 * edits.
 */
- (NSDictionary *) documentVersions;

/**
 * Returns a human-readable language-server status for the specified document.
 */
- (NSString *) statusDescriptionForPath: (NSString *)path;
@end
#endif
