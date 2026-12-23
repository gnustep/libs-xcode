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

@interface YCodeNonprintingTestDocument : YCodeEditorDocument
@end
@implementation YCodeNonprintingTestDocument
@end

void
testPrinting (void)
{
  YCodeEditorDocument *document = [[YCodeEditorDocument alloc]
      initWithFilePath: @"/tmp/Ycode Printing Test.m"
               content: @"unsaved text"];
  NSTextView *editor = [document textView];
  NSPrintInfo *info = [[NSPrintInfo sharedPrintInfo] copy];
  NSMutableString *text = [NSMutableString string];
  NSUInteger i;
  NSPrintOperation *operation;
  NSTextView *view;
  NSAttributedString *original;
  NSRect frame;
  NSString *output = [NSTemporaryDirectory ()
      stringByAppendingPathComponent: [[NSProcessInfo processInfo]
                                         globallyUniqueString]];

  [info setPaperSize: NSMakeSize (300, 400)];
  [info setLeftMargin: 30];
  [info setRightMargin: 30];
  [info setTopMargin: 30];
  [info setBottomMargin: 30];
  for (i = 0; i < 100; i++)
    [text
        appendString:
            @"Unsaved source with a long line that must wrap onto the next line of the printed page.\n"];
  [document setContent: text];
  [document setModified: YES];
  [editor setSelectedRange: NSMakeRange (2, 5)];
  [editor setTextColor: [NSColor whiteColor]];
  [editor setBackgroundColor: [NSColor blackColor]];
  original = [[NSAttributedString alloc]
      initWithAttributedString: [editor textStorage]];
  frame = [editor frame];
  operation = [document printOperationWithPrintInfo: info];
  view = (NSTextView *)[operation view];
  testAssert (operation != nil && view != editor &&
                  [[view string] isEqual: text],
              @"Printing snapshots all unsaved text, not just the selection");
  testAssert (NSWidth ([view frame]) <= 240 && NSHeight ([view frame]) > 340,
              @"Long lines wrap and long documents span multiple pages");
  testAssert ([[view textColor] isEqual: [NSColor blackColor]] &&
                  [[view backgroundColor] isEqual: [NSColor whiteColor]],
              @"Dark editor themes print as black text on white paper");
  [[operation printInfo] setJobDisposition: NSPrintSaveJob];
  [[[operation printInfo] dictionary] setObject: output forKey: NSPrintSavePath];
  [operation setShowsPrintPanel: NO];
  [operation setShowsProgressPanel: NO];
  testAssert (
      [operation runOperation] &&
          [[[NSFileManager defaultManager] attributesOfItemAtPath: output
                                                            error: NULL]
              fileSize]
              > 0,
      @"Printing renders a document to a file without a printer dialog");
  [[NSFileManager defaultManager] removeItemAtPath: output error: NULL];
  testAssert (
      NSEqualRects (frame, [editor frame])
          && NSEqualRanges ([editor selectedRange], NSMakeRange (2, 5)) &&
          [original isEqualToAttributedString: [editor textStorage]] &&
          [document isModified],
      @"Printing preserves editor layout, selection, styling, and unsaved state");
  [document setContent: @""];
  operation = [document printOperationWithPrintInfo: info];
  testAssert (
      operation != nil &&
          [[(NSTextView *)[operation view] string] length] == 0,
      @"Repeated printing takes a fresh snapshot, including empty files");
  {
    YCodeEditorDocument *unsupported =
        [[YCodeNonprintingTestDocument alloc] initWithFilePath: @"preview"];
    AppController *app = [[AppController alloc] init];
    NSMenu *savedMenu = [[NSApp mainMenu] retain];
    NSMenu *fileMenu;
    NSMenuItem *printItem;
    NSMenuItem *setupItem;
    [NSApp setMainMenu: nil];
    [app buildMainMenu];
    fileMenu = [[[NSApp mainMenu] itemWithTitle: @"File"] submenu];
    printItem = (NSMenuItem *)[fileMenu itemWithTitle: @"Print..."];
    setupItem = (NSMenuItem *)[fileMenu itemWithTitle: @"Page Setup..."];
    testAssert (
        [printItem target] == app
            && sel_isEqual ([printItem action], @selector (printDocument:)) &&
            [[printItem keyEquivalent] isEqual: @"p"] &&
            [setupItem target] == app
            && sel_isEqual ([setupItem action], @selector (runPageLayout:)),
        @"File menu routes Print and Page Setup to the application controller");
    testAssert (
        ![app validateMenuItem: printItem] && [app validateMenuItem: setupItem],
        @"Print is disabled without a text editor while Page Setup remains available");
    testAssert ([unsupported printOperationWithPrintInfo: info] == nil,
                @"Non-text editor previews do not create print operations");
    [NSApp setMainMenu: savedMenu];
    [savedMenu release];
    [app release];
    [unsupported release];
  }
  [original release];
  [info release];
  [document release];
}
