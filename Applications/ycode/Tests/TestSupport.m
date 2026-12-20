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

#import "TestSupport.h"

@interface YCodeTabCloseTest : NSObject
+ (void) answerAlert: (NSTimer *)timer;
@end
@implementation YCodeTabCloseTest
+ (void) wakeModal: (NSTimer *)timer
{
}

+ (void) answerAlert: (NSTimer *)timer
{
  if (![NSApp modalWindow])
    return;
  NSMutableArray *views =
      [NSMutableArray arrayWithObject: [[NSApp modalWindow] contentView]];
  while ([views count] > 0)
    {
      NSView *view = AUTORELEASE (RETAIN ([views lastObject]));
      [views removeLastObject];
      if ([view isKindOfClass: [NSButton class]] &&
          [(NSButton *)view tag] == [[timer userInfo] integerValue])
        {
          [timer invalidate];
          // Keep the modal run loop's poll bounded after this timer is invalidated.
          [[NSRunLoop currentRunLoop]
              addTimer: [NSTimer timerWithTimeInterval: 0.01
                                               target: self
                                             selector: @selector (wakeModal:)
                                             userInfo: nil
                                              repeats: NO]
               forMode: NSModalPanelRunLoopMode];
          [(NSButton *)view sendAction: [(NSButton *)view action]
                                    to: [(NSButton *)view target]];
          // Wake the modal event wait after the timer delivers the button action.
          [NSApp postEvent: [NSEvent otherEventWithType: NSApplicationDefined
                                              location: NSZeroPoint
                                         modifierFlags: 0
                                             timestamp: 0
                                          windowNumber: [[NSApp modalWindow]
                                                           windowNumber]
                                               context: nil
                                               subtype: 0
                                                 data1: 0
                                                 data2: 0]
                   atStart: NO];
          return;
        }
      [views addObjectsFromArray: [view subviews]];
    }
}

@end

void
answerCloseAlert (NSInteger response)
{
  NSTimer *timer =
      [NSTimer timerWithTimeInterval: 0.1
                              target: [YCodeTabCloseTest class]
                            selector: @selector (answerAlert:)
                            userInfo: [NSNumber numberWithInteger: response]
                             repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
}

NSUInteger failures = 0;

void
testAssert (BOOL condition, NSString *message)
{
  if (!condition)
    {
      NSLog (@"FAIL: %@", message);
      failures++;
    }
}

BOOL
colorMatches (NSColor *color, CGFloat red, CGFloat green, CGFloat blue)
{
  NSColor *rgb = [color colorUsingColorSpaceName: NSDeviceRGBColorSpace];
  return rgb && fabs ([rgb redComponent] - red) < 0.001
         && fabs ([rgb greenComponent] - green) < 0.001
         && fabs ([rgb blueComponent] - blue) < 0.001;
}
