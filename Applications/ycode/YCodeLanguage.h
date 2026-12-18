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

#ifndef YCODE_LANGUAGE_H
#define YCODE_LANGUAGE_H
#import <Foundation/Foundation.h>

/**
 * Current executable language-provider protocol version.
 */
#define YCodeLanguageAPIVersion 1

/** Optional principal class of an executable language bundle. Definitions use
 * the same schema as Languages in Language.plist. No AppKit dependency. */
@protocol YCodeLanguageProvider <NSObject>
/**
 * Returns the executable language provider's API version.
 */
- (NSUInteger) languageAPIVersion;

/**
 * Returns language-definition dictionaries using the Language.plist schema.
 */
- (NSArray *) languageDefinitions;
@end

@class YCodeLanguage;

/** Optional provider callbacks, invoked synchronously on the main thread.
 * Return nil to decline. Edits contain Text (NSString) and Range (NSValue
 * containing an NSRange in UTF-16 units). The host validates and applies edits.
 */
@interface NSObject (YCodeLanguageEditing)
/** Returns spaces/tabs to insert after Return, or nil for built-in indentation. */
- (NSString *) language: (YCodeLanguage *)language
    indentationForText: (NSString *)text
             selection: (NSRange)selection
           indentWidth: (NSUInteger)indentWidth
              tabWidth: (NSUInteger)tabWidth
              usesTabs: (BOOL)usesTabs;
/** Returns a single formatting edit for the document or selected region. */
- (NSDictionary *) language: (YCodeLanguage *)language
                formatText: (NSString *)text
                 selection: (NSRange)selection;
/** Returns an edit for a command declared in the language's Commands array. */
- (NSDictionary *) language: (YCodeLanguage *)language
            performCommand: (NSString *)identifier
                      text: (NSString *)text
                 selection: (NSRange)selection;
@end

/**
 * Immutable language definition with compiled syntax patterns and
 * indentation, completion, and server metadata.
 */
@interface YCodeLanguage : NSObject
{
  NSDictionary *_definition;
  NSDictionary *_patterns;
  id _editingProvider;
}

/**
 * Initializes a language from its definition dictionary and compiles its
 * token patterns.
 */
- (id) initWithDefinition: (NSDictionary *)definition;
/** Initializes a definition with optional editing callbacks from its provider. */
- (id) initWithDefinition: (NSDictionary *)definition provider: (id)provider;
/** Returns the retained native editing provider, or nil for data-only bundles. */
- (id) editingProvider;
/** Returns validated command metadata (Identifier, Title, optional KeyEquivalent). */
- (NSArray *) commands;

/**
 * Returns the stable language identifier.
 */
- (NSString *) identifier;

/**
 * Returns whether string keys receive special syntax highlighting.
 */
- (BOOL) highlightStringKeys;

/**
 * Returns the filename extensions associated with this language.
 */
- (NSArray *) extensions;

/**
 * Returns exact filenames associated with this language.
 */
- (NSArray *) fileNames;

/**
 * Returns the compiled pattern for the named token category, or nil when
 * absent.
 */
- (NSRegularExpression *) patternForToken: (NSString *)token;

/**
 * Returns source with strings and comments masked while preserving offsets
 * for indentation analysis.
 */
- (NSString *) codeByMaskingLiterals: (NSString *)text;

/**
 * Returns the language's indentation-rule identifier.
 */
- (NSString *) indentationStyle;

/**
 * Returns keywords offered by lexical completion.
 */
- (NSArray *) completionKeywords;

/**
 * Returns keywords used to recognize control statements during indentation.
 */
- (NSArray *) controlKeywords;

/**
 * Returns control keywords that can occupy their own indentation line.
 */
- (NSArray *) standaloneControls;

/**
 * Returns the language's line-comment delimiter, or nil if unavailable.
 */
- (NSString *) lineComment;

/**
 * Returns the language definition's language-server settings.
 */
- (NSDictionary *) languageServerConfiguration;
@end

/**
 * Loads language definitions from bundles and resolves file names and
 * extensions to language objects.
 */
@interface YCodeLanguageRegistry : NSObject
{
  NSMutableDictionary *_extensions;
  NSMutableDictionary *_fileNames;
  NSMutableArray *_providers;
  NSMutableArray *_namedLanguages;
}

/**
 * Returns the process-wide registry, loading bundles from the standard search
 * paths.
 */
+ (YCodeLanguageRegistry *) sharedRegistry;
/* An explicit path list also permits isolated registries for tools/tests.
 * Later directories override earlier directories. */
/**
 * Initializes an independent registry using the supplied bundle search
 * directories.
 */
- (id) initWithSearchPaths: (NSArray *)paths;

/**
 * Loads and validates a bundle at <var>path</var>, returning YES if its
 * provider is registered.
 */
- (BOOL) loadBundleAtPath: (NSString *)path;
/** Returns installed languages for constructing extension command menus. */
- (NSArray *) languages;

/**
 * Returns the language matched by exact filename or extension, or nil if no
 * definition matches.
 */
- (YCodeLanguage *) languageForFile: (NSString *)path;
@end
#endif
