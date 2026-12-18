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

#import <Ycode/YCodeLanguage.h>

/** Example native language with custom indentation, formatting and a command. */
@interface YCSDKLanguageProvider : NSObject <YCodeLanguageProvider>
@end
@implementation YCSDKLanguageProvider
- (NSUInteger) languageAPIVersion
{
  return YCodeLanguageAPIVersion;
}

- (NSArray *) languageDefinitions
{
  NSDictionary *command = [NSDictionary
      dictionaryWithObjectsAndKeys: @"uppercase", @"Identifier",
                                   @"Uppercase Selection", @"Title", nil];
  return [NSArray
      arrayWithObject: [NSDictionary
                          dictionaryWithObjectsAndKeys:
                              @"sdk-example", @"Identifier",
                              [NSArray arrayWithObject: @"sdk-source"],
                              @"Extensions",
                              [NSDictionary
                                  dictionaryWithObject: @"\\b(note|end)\\b"
                                                forKey: @"keyword"],
                              @"Patterns", [NSArray arrayWithObject: command],
                              @"Commands", @"#", @"LineComment", nil]];
}

- (NSString *) language: (YCodeLanguage *)language
    indentationForText: (NSString *)text
             selection: (NSRange)selection
           indentWidth: (NSUInteger)width
              tabWidth: (NSUInteger)tabWidth
              usesTabs: (BOOL)tabs
{
  return tabs ? @"\t"
              : [@"" stringByPaddingToLength: width
                                  withString: @" "
                             startingAtIndex: 0];
}

- (NSDictionary *) language: (YCodeLanguage *)language
                formatText: (NSString *)text
                 selection: (NSRange)selection
{
  NSString *trimmed = [text
      stringByTrimmingCharactersInSet: [NSCharacterSet
                                          whitespaceAndNewlineCharacterSet]];
  return [NSDictionary
      dictionaryWithObjectsAndKeys: [trimmed stringByAppendingString: @"\n"],
                                   @"Text",
                                   [NSValue
                                       valueWithRange: NSMakeRange (
                                                          0, [text length])],
                                   @"Range", nil];
}

- (NSDictionary *) language: (YCodeLanguage *)language
            performCommand: (NSString *)identifier
                      text: (NSString *)text
                 selection: (NSRange)selection
{
  if (![identifier isEqual: @"uppercase"])
    return nil;
  return [NSDictionary
      dictionaryWithObjectsAndKeys: [[text substringWithRange: selection]
                                       uppercaseString],
                                   @"Text", [NSValue valueWithRange: selection],
                                   @"Range", nil];
}

@end
