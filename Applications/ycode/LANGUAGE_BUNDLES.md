# Ycode language bundles

External developers can use the [installed plugin SDK](SDK/README.md) for public
headers, build support, examples, and API documentation. No source checkout is
needed to build against an installed SDK.


Ycode loads `.ycode-language` bundles at startup. Language definitions supply
highlighting, comment/string recognition, indentation rules, and line comment
markers. The editor owns text storage, rendering, preferences, undo, and document
saving. Build systems and debuggers remain independent.

Included bundles:

- **CFamily**: C, Objective-C, Objective-C++, and C++.
- **Python**: Python, including comments, triple-quoted strings, and indentation
  after single-line suite headers.
- **Ruby**: Ruby (`rb`, `rake`, `gemspec`, `ru`), Rakefile, Gemfile, Guardfile,
  and Vagrantfile. Supports block indentation, `do` blocks, and alignment of
  `end`, `else`, `elsif`, `when`, `rescue`, and `ensure`.
- **Java**: Java, including annotations, text blocks, and brace indentation.
- **Rust**: Rust (`rs`), including raw strings, byte strings, character literals,
  lifetimes, keyword completion, line comments, and brace indentation.
- **Standard**: the existing JavaScript/TypeScript, Swift, Make, CMake, shell,
  JSON, plist, and XML definitions.

## Installation and precedence

Ycode first loads `Languages` in its application resources, followed by
`Ycode/Languages` inside the system, local, and user Library directories returned
by Foundation. For example, a GNUstep installation may use
`~/GNUstep/Library/Ycode/Languages`; macOS normally uses
`~/Library/Ycode/Languages`. Restart Ycode after installing or editing a bundle.

Directories are scanned once, with bundle filenames sorted. Later definitions
replace earlier registrations for the same extension or exact filename. Exact
filenames take precedence over filename regex patterns, then extensions. Filename
patterns are checked in reverse load order. Extension matching tries the original
case first, then lowercase, preserving the C/C++ distinction between `.c` and `.C`.
Unknown file types remain plain text and preserve their indentation.

## Data-only bundles

Most languages need no executable code. Copy an included bundle from
`Resources/Languages`, rename it, and edit `Resources/Language.plist`. The manifest
is an XML property list containing integer `APIVersion` **1** and a nonempty
`Languages` array. Each entry has:

| Key | Type | Meaning |
| --- | --- | --- |
| `Identifier` | String | Language identifier, such as `ruby`. |
| `Extensions` | Array of strings | Extensions without dots; may be empty for filename-only languages. |
| `FileNames` | Array of strings | Optional exact filenames. |
| `Patterns` | Dictionary | Regex patterns described below; may be empty. |
| `Indentation` | String | `braces`, `colon`, `blocks`, or `preserve`; omitted means preserve. |
| `CompletionKeywords` | Array of strings | Optional vocabulary for Edit > Complete Word; combined with words in the current file. |
| `ControlKeywords` | Array of strings | Brace-language control words followed by parenthesized conditions. |
| `StandaloneControls` | Array of strings | Brace-language headers such as `else`, `try`, or `do`. |
| `LineComment` | String | Optional marker for Edit > Comment/Uncomment Lines. |
| `HighlightStringKeys` | Boolean | Color strings followed by `:` or `=` as keys. |
| `LanguageServer` | Dictionary | Optional stdio LSP server configuration; see below. |
| `Commands` | Array of dictionaries | Optional native-provider commands with unique `Identifier`, `Title`, and optional one-character `KeyEquivalent`. See editing callbacks below. |

`Patterns` uses `NSRegularExpression` syntax with anchors matching individual
lines. These keys are supported:

- `preprocessor`, `symbol`, `constant`, `type`, `number`, `keyword`: painted in
  this order, with later categories taking precedence.
- `annotation`: painted after keywords using the preprocessor color.
- `literal`: painted last; **capture group 1 must match comments**. The other
  alternative matches strings. Internal grouping should be noncapturing unless
  needed for a backreference (as in Rust raw-string delimiters).
  This same pattern masks comments and strings during indentation and delimiter
  matching, preserving UTF-16 offsets and line endings.
- `fileName`: matches the basename before extension lookup. Anchor the regex
  to match the complete filename; use `(?i)` for case-insensitive matching.
- `indentAfter`: for `colon` and `blocks`, matches a comment/string-masked line
  that should increase indentation after Return.
- `indentBefore`: for `blocks`, matches closing or middle keywords. The editor
  aligns these with the most recent unmatched opening block. Middle clauses
  should match both `indentBefore` and `indentAfter`.

Indent increases use the configured control-statement space count, default two.
Line commenting preserves line endings and indentation and uses the normal
undo and document-modification path. Languages without `LineComment` disable
that command.

Malformed definitions, invalid regex patterns, and unsupported API versions are
rejected before any registrations from that bundle are applied. Patterns are
compiled once and reused. The public types are in [YCodeLanguage.h](YCodeLanguage.h).

## Optional Objective-C provider

An executable bundle may set `NSPrincipalClass` in its platform-native bundle
information dictionary. Its principal class implements `YCodeLanguageProvider`:

```objc
- (NSUInteger)languageAPIVersion;
- (NSArray *)languageDefinitions;
```

Return API version 1 and an array using the same definition schema. The bundle
still needs `Language.plist` with `APIVersion` 1; the provider supplies `Languages`.
Use Foundation and manual reference counting. Ycode retains accepted provider
instances. Build the executable bundle for the host platform and Objective-C
runtime, and include the manifest as a bundle resource. Executable providers run
inside Ycode and should come from trusted sources.

## Native editing callbacks

API version 1 remains compatible. Providers may implement the optional informal
`YCodeLanguageEditing` callbacks declared in `YCodeLanguage.h`; existing providers
and data-only bundles continue to work. Ycode retains the provider with each
language definition. Callbacks receive that definition, so a single provider
can distinguish its languages using `identifier`.

- `language:indentationForText:selection:indentWidth:tabWidth:usesTabs:` receives
  the complete current text and selection before Return. Return only the spaces
  and tabs to insert after the newline. Returning nil, invalid whitespace, or
  throwing an exception falls back to the built-in indentation rules. This hook
  controls Return; Tab and closing-delimiter alignment retain their usual rules.
- `language:formatText:selection:` implements **Edit > Format Document**.
  The provider can format the whole document or use a nonempty selection.
- `language:performCommand:text:selection:` implements commands declared by that
  language. Commands appear under **Edit > Language Commands**, labeled with
  the language identifier, and are enabled only for the matching editable
  document. Optional key equivalents use the normal menu Command modifier
  (Shift for uppercase letters). Avoid existing application shortcuts.

Formatting and command callbacks return nil for no change, or a dictionary with
`Text` (replacement NSString) and `Range` (NSValue containing an NSRange).
Ranges use UTF-16 offsets in the supplied text. For example, a formatting
callback that replaces the entire document can return:

```objc
return [NSDictionary dictionaryWithObjectsAndKeys:
    formattedText, @"Text",
    [NSValue valueWithRange: NSMakeRange (0, [text length])], @"Range", nil];
```

Example command metadata in a provider's language definition:

```plist
Commands = (
    { Identifier = "normalize"; Title = "Normalize Selection"; }
);
```

The provider must implement the command callback when declaring commands.
Duplicate identifiers within a language, malformed metadata, and unimplemented
commands reject the entire bundle. Identifiers are local to the language.

Ycode validates the edit range, asks the shared text editor to accept the edit,
and applies it with normal undo, modification notifications, and saving behavior.
The inserted text becomes selected. Invalid edits and exceptions leave the text
unchanged; exceptions are logged. Read-only documents cannot run these actions.
Callbacks run synchronously on the main thread: keep them fast, return autoreleased
results under manual reference counting, and do not mutate editor state or run a
nested event loop while computing an edit. This API does not support asynchronous
formatters or arbitrary workspace edits.

## Language servers

A language definition can configure any installed stdio LSP executable:

```plist
LanguageServer = {
    Command = "example-language-server";
    Arguments = ("--stdio");
    LanguageID = "example";
    InitializationOptions = { dialect = "standard"; };
};
```

`Command` is an absolute executable path (a leading tilde is expanded) or a bare
executable name searched in absolute PATH entries. Relative executable paths are
not accepted. `Arguments` is an optional array of strings, passed directly to the
process without shell interpretation; an omitted array is empty for generic
servers. `LanguageID` is required. `InitializationOptions` is an optional
JSON-compatible dictionary sent during initialization. Ycode does not download
or install the executable.

**Preferences > Editor > Code intelligence** controls all servers: Disabled
prevents startup; Automatic discovers configured commands. The custom clangd
path overrides only definitions whose `Command` is `clangd`. Those definitions
retain the existing clangd arguments, compilation-database preparation, and
fallback compiler flags. An explicit `Arguments` array overrides the default
clangd arguments. Other servers receive their own options without clangd flags
or compilation-database requirements.

Each editor controller uses one active server configuration. Selecting a language
with a different command, arguments, or initialization options stops the old
server and starts the new one; documents belonging to other configurations are
not sent to it. Languages sharing a configuration, such as C and Objective-C,
share the connection while retaining their individual language IDs. The server's
working directory is the project directory, or the source directory when no
project is available. Restart Ycode after installing or changing bundles.

The client supports the existing navigation, hover, symbols, references,
completion, rename, and diagnostic features over stdio, with UTF-16 positions.
It honors full or incremental text synchronization, open/close notifications,
and save text requested by the server. Incremental updates replace the complete
previous document using an explicit range. Servers selecting another position
encoding are rejected. Unsupported server requests receive an LSP error; dynamic
registration and server-initiated workspace edits are not implemented. Generic
servers may publish diagnostics without a document version, as LSP permits;
these cannot receive the same stale-result protection as versioned diagnostics.

## Scope

These are lexical editing rules, not compiler parsers. Complex nested Ruby
percent literals, heredocs, regex literals, and interpolation are not fully
parsed. Rust block comments are recognized without tracking nested comment depth.
Ruby indentation is intended for conventional multiline blocks;
multiline Python headers need custom indentation callbacks for parser-based behavior.
A bundle does not install a compiler, debugger, or language-server executable.
Native callbacks can provide additional editing behavior, and installed stdio
language servers can supply the supported semantic features.

Run `make -C Applications/ycode/Tests all`, then run its `ycode_tests` executable
with `--check-languages` from the Tests directory in a GUI session (or virtual
X display), with the local XCode framework on the library search path. Existing
`--check-editing` and `--check-delimiters` checks cover the shared editor behavior.
