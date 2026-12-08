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

#import "YCodeBuildtoolConfiguration.h"

@implementation YCodeBuildtoolConfiguration
+ (NSArray *) settings
{
  return [NSArray arrayWithContentsOfFile: [[NSBundle bundleForClass: self]
                                              pathForResource: @"Settings"
                                                       ofType: @"plist"]];
}

+ (NSDictionary *) settingForKey: (NSString *)key
{
  NSEnumerator *en = [[self settings] objectEnumerator];
  NSDictionary *setting;
  while ((setting = [en nextObject]))
    if ([[setting objectForKey: @"key"] isEqual: key])
      return setting;
  return nil;
}

+ (NSString *) validationErrorForValue: (id)value setting: (NSDictionary *)setting
{
  if (!value || !setting)
    return nil;
  NSString *kind = [setting objectForKey: @"kind"];
  if ([kind isEqual: @"unsupported"])
    return nil;
  if ([kind isEqual: @"integer"])
    {
      if (![value isKindOfClass: [NSString class]]
          && ![value isKindOfClass: [NSNumber class]])
        return @"Enter a positive whole number.";
      NSString *text = [value description];
      NSScanner *scanner = [NSScanner scannerWithString: text];
      long long count;
      if (![scanner scanLongLong: &count] || ![scanner isAtEnd] || count <= 0
          || count > 2147483647)
        return @"Enter a positive whole number (1–2147483647).";
      return nil;
    }
  if ([kind isEqual: @"list"])
    {
      if (![value isKindOfClass: [NSArray class]])
        return @"Expected a list of strings.";
      NSEnumerator *en = [value objectEnumerator];
      id item;
      while ((item = [en nextObject]))
        if (![item isKindOfClass: [NSString class]])
          return @"Every list entry must be a string.";
      return nil;
    }
  if ([kind isEqual: @"map"])
    {
      if (![value isKindOfClass: [NSDictionary class]])
        return @"Expected a dictionary of strings.";
      NSEnumerator *en = [value keyEnumerator];
      id key;
      while ((key = [en nextObject]))
        {
          if (![key isKindOfClass: [NSString class]]
              || ![[value objectForKey: key] isKindOfClass: [NSString class]])
            return @"Mapping keys and values must be strings.";
          if ([[setting objectForKey: @"regex"] boolValue]
              && ![NSRegularExpression regularExpressionWithPattern: key
                                                            options: 0
                                                              error: NULL])
            return [NSString
                stringWithFormat: @"Invalid regular expression: %@", key];
        }
      return nil;
    }
  if (![value isKindOfClass: [NSString class]])
    return @"Expected a string.";
  NSArray *choices = [setting objectForKey: @"choices"];
  if (choices && ![choices containsObject: value])
    return
        [NSString stringWithFormat: @"Choose %@.",
                                   [choices componentsJoinedByString: @" or "]];
  return nil;
}

+ (NSString *) validationErrorForDictionary: (NSDictionary *)dictionary
{
  NSEnumerator *en = [dictionary keyEnumerator];
  NSString *key;
  while ((key = [en nextObject]))
    {
      NSDictionary *setting = [self settingForKey: key];
      id value = [dictionary objectForKey: key];
      NSString *error = [self validationErrorForValue: value setting: setting];
      if (error)
        return [NSString stringWithFormat: @"%@: %@", key, error];
      // Unrecognized dictionaries may be target overrides. Preserve their
      // other keys, but validate any known settings before the builder reads them.
      if (!setting && [value isKindOfClass: [NSDictionary class]])
        {
          NSEnumerator *keys = [value keyEnumerator];
          NSString *child;
          while ((child = [keys nextObject]))
            {
              error =
                  [self validationErrorForValue: [value objectForKey: child]
                                        setting: [self settingForKey: child]];
              if (error)
                return [NSString
                    stringWithFormat: @"%@ / %@: %@", key, child, error];
            }
        }
    }
  return nil;
}

+ (NSMutableDictionary *) dictionaryFromData: (NSData *)data
                                     format: (NSPropertyListFormat *)format
                                      error: (NSString **)error
{
  NSError *message = nil;
  id value
      = data
            ? [NSPropertyListSerialization
                  propertyListWithData: data
                               options: NSPropertyListMutableContainersAndLeaves
                                format: format
                                 error: &message]
            : nil;
  if (![value isKindOfClass: [NSDictionary class]])
    {
      if (error)
        *error
            = message
                  ? [message localizedDescription]
                  : @"The property list must contain a dictionary at its root.";
      return nil;
    }
  return value;
}

@end
