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

static BOOL
modelViewContains (NSView *view, NSString *text)
{
  if ([view isKindOfClass: [NSTextField class]] &&
      [[(NSTextField *)view stringValue] rangeOfString: text].location
          != NSNotFound)
    return YES;
#ifdef GNUSTEP
  if ([view isKindOfClass: [NSMenuView class]])
    {
      NSEnumerator *items =
          [[[(NSMenuView *)view menu] itemArray] objectEnumerator];
      NSMenuItem *item;
      while ((item = [items nextObject]))
        if ([[item title] rangeOfString: text].location != NSNotFound)
          return YES;
    }
#endif
  NSEnumerator *e = [[view subviews] objectEnumerator];
  NSView *child;
  while ((child = [e nextObject]))
    if (modelViewContains (child, text))
      return YES;
  return NO;
}

static NSView *
modelWidget (NSView *view, Class widgetClass)
{
  if ([view isKindOfClass: widgetClass])
    return view;
  NSEnumerator *enumerator = [[view subviews] objectEnumerator];
  NSView *child;
  while ((child = [enumerator nextObject]))
    {
      NSView *found = modelWidget (child, widgetClass);
      if (found)
        return found;
    }
  return nil;
}

static void
renderModelPreview (YCodeEditorDocument *document, NSString *path)
{
  if (![[[NSProcessInfo processInfo] arguments]
          containsObject: @"--model-preview-screenshot"])
    return;
  NSWindow *preview =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 800, 900)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [preview setReleasedWhenClosed: NO];
  [preview setContentView: [document editorView]];
  [preview orderFront: nil];
  [preview display];
  NSView *view = [preview contentView];
  NSBitmapImageRep *bitmap =
      [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: bitmap];
  [[bitmap representationUsingType: NSPNGFileType
                        properties: [NSDictionary dictionary]] writeToFile: path
                                                               atomically: YES];
  [preview close];
  [preview release];
}

static BOOL
modelHasConnection (YCodeEditorDocument *document, NSString *type,
                    NSString *source, NSString *label, NSString *destination)
{
  NSTableView *table = (NSTableView *)modelWidget ([document editorView],
                                                   [NSTableView class]);
  NSInteger row;
  for (row = 0; row < [table numberOfRows]; row++)
    {
      id dataSource = [table dataSource];
      NSString *actualType = [dataSource
                          tableView: table
          objectValueForTableColumn: [table tableColumnWithIdentifier: @"type"]
                                row: row];
      NSString *actualSource = [dataSource
                          tableView: table
          objectValueForTableColumn: [table tableColumnWithIdentifier: @"source"]
                                row: row];
      NSString *actualLabel = [dataSource
                          tableView: table
          objectValueForTableColumn: [table tableColumnWithIdentifier: @"label"]
                                row: row];
      NSString *actualDestination =
          [dataSource tableView: table
              objectValueForTableColumn:
                  [table tableColumnWithIdentifier: @"destination"]
                                    row: row];
      if ([actualType isEqual: type] && [actualLabel isEqual: label] &&
          [actualSource rangeOfString: source].location != NSNotFound &&
          [actualDestination rangeOfString: destination].location != NSNotFound)
        return YES;
    }
  return NO;
}

static void
captureModelScreen (NSString *path)
{
  if ([[[NSProcessInfo processInfo] arguments]
          containsObject: @"--model-preview-screenshot"]
      && [[NSFileManager defaultManager]
          isExecutableFileAtPath: @"/usr/bin/import"])
    {
      [[NSRunLoop currentRunLoop]
          runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
      NSTask *capture = [NSTask
          launchedTaskWithLaunchPath: @"/usr/bin/import"
                           arguments: [NSArray arrayWithObjects: @"-window",
                                                               @"root", path,
                                                               nil]];
      [capture waitUntilExit];
    }
}

static BOOL
modelConnectionTagsVisible (YCodeEditorDocument *document, BOOL visible)
{
  NSArray *tags = [document valueForKey: @"_connectionTagWindows"];
  return [tags count] == 2 && [[tags objectAtIndex: 0] isVisible] == visible &&
         [[tags objectAtIndex: 1] isVisible] == visible;
}

static void
testModelConnectionEndpoints (YCodeEditorDocument *document, NSUInteger row)
{
  NSWindow *host =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (20, 20, 1000, 900)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [host setReleasedWhenClosed: NO];
  [host setContentView: [document editorView]];
  [host orderFront: nil];
  [host display];
  NSTableView *table = (NSTableView *)modelWidget ([document editorView],
                                                   [NSTableView class]);
  [table selectRowIndexes: [NSIndexSet indexSetWithIndex: row]
      byExtendingSelection: NO];
  NSArray *segments = [document valueForKey: @"_connectionLineWindows"];
  testAssert (
      [segments count] == 2 && [[segments objectAtIndex: 0] isVisible] &&
          [[segments objectAtIndex: 1] isVisible],
      @"Decoded connection endpoints map to visible NIB and XIB preview objects");
  testAssert (
      modelConnectionTagsVisible (document, YES),
      @"NIB and XIB connection endpoints show source and target markers");

  [document reloadFromFile];
  testAssert ([table selectedRow] == -1
                  && ([segments count] == 0
                      || ![[segments objectAtIndex: 0] isVisible]),
              @"Reloading a selected model clears its connection overlay");
  testAssert (modelConnectionTagsVisible (document, NO),
              @"Reloading a model hides both connection markers");

  [host close];
  [host release];
}

NSEvent *
modelMouseEvent (NSView *canvas, NSEventType type, NSPoint point)
{
  return [NSEvent mouseEventWithType: type
                            location: [canvas convertPoint: point toView: nil]
                       modifierFlags: 0
                           timestamp: 0
                        windowNumber: [[canvas window] windowNumber]
                             context: nil
                         eventNumber: 0
                          clickCount: 1
                            pressure: 1];
}

void
testModelViewer (NSString *directory)
{
#ifdef GNUSTEP
  NSString *path = [directory stringByAppendingPathComponent: @"Preview.gorm"];
  NSString *archive = [path stringByAppendingPathComponent: @"objects.gorm"];
  [[NSFileManager defaultManager] createDirectoryAtPath: path
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  GSNibContainer *container = [GSNibContainer new];
  NSWindow *window = [[NSWindow alloc]
      initWithContentRect: NSMakeRect (0, 0, 360, 220)
                styleMask: NSTitledWindowMask | NSClosableWindowMask
                          | NSMiniaturizableWindowMask
                  backing: NSBackingStoreBuffered
                    defer: YES];
  [window setReleasedWhenClosed: NO];
  [window setTitle: @"Hidden preview window"];
  NSTextField *label =
      [[NSTextField alloc] initWithFrame: NSMakeRect (12, 20, 210, 24)];
  [label setStringValue: @"Archived label"];
  [[window contentView] addSubview: label];
  [label release];
  NSButton *button =
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 160, 120, 32)];
  [button setTitle: @"Preview button"];
  [button setBezelStyle: NSRoundedBezelStyle];
  [[window contentView] addSubview: button];
  [button release];
  NSButton *check =
      [[NSButton alloc] initWithFrame: NSMakeRect (20, 110, 200, 24)];
  [check setButtonType: NSSwitchButton];
  [check setTitle: @"Enabled option"];
  [check setState: NSOnState];
  [[window contentView] addSubview: check];
  [check release];
  NSSlider *slider =
      [[NSSlider alloc] initWithFrame: NSMakeRect (20, 65, 200, 24)];
  [slider setMinValue: 0];
  [slider setMaxValue: 1];
  [slider setNumberOfTickMarks: 5];
  [slider setDoubleValue: 0.65];
  [[window contentView] addSubview: slider];
  [slider release];
  NSMenu *fixtureMenu = [[NSMenu alloc] initWithTitle: @"Preview menu"];
  [fixtureMenu setAutoenablesItems: NO];
  [fixtureMenu addItemWithTitle: @"Open" action: NULL keyEquivalent: @"o"];
  [fixtureMenu addItem: [NSMenuItem separatorItem]];
  [[fixtureMenu addItemWithTitle: @"Checked item" action: NULL
                   keyEquivalent: @""] setState: NSOnState];
  [[container topLevelObjects] addObject: fixtureMenu];
  [fixtureMenu release];
  [[container nameTable] setObject: window forKey: @"Window"];
  [[container topLevelObjects] addObject: window];
  [[container visibleWindows] addObject: window];
  NSWindow *customWindow =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 160, 80)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: YES];
  [customWindow setReleasedWhenClosed: NO];
  [customWindow setTitle: @"Custom class window"];
  GSWindowTemplate *custom = [[GSWindowTemplate alloc]
      initWithObject: customWindow
           className: @"YCodeMissingPreviewWindowClass"
      superClassName: @"NSWindow"];
  [[container nameTable] setObject: custom forKey: @"Custom window"];
  [[container topLevelObjects] addObject: custom];
  [[container nameTable] setObject: [fixtureMenu itemAtIndex: 0]
                            forKey: @"Menu entry"];
  [[container nameTable] setObject: [button cell] forKey: @"Button cell"];
  [[container nameTable] setObject: AUTORELEASE ([[NSTextFieldCell alloc]
                                       initTextCell: @"Cell contents"])
                            forKey: @"Text cell"];
  NSTableColumn *previewColumn =
      [[NSTableColumn alloc] initWithIdentifier: @"Preview column"];
  [[container nameTable] setObject: previewColumn forKey: @"Table column"];
  [[container nameTable] setObject: [previewColumn headerCell]
                            forKey: @"Table header cell"];
  [[container nameTable] setObject: [previewColumn dataCell]
                            forKey: @"Table data cell"];
  [previewColumn release];
  NSNibOutletConnector *outlet = [NSNibOutletConnector new];
  [outlet setSource: @"NSOwner"];
  [outlet setDestination: @"Window"];
  [outlet setLabel: @"mainWindow"];
  [[container connections] addObject: outlet];
  [outlet release];
  NSNibControlConnector *action = [NSNibControlConnector new];
  [action setSource: @"Button"];
  [action setDestination: @"NSFirst"];
  [action setLabel: @"performPreviewAction:"];
  [[container connections] addObject: action];
  [[container nameTable] setObject: button forKey: @"Button"];
  [action release];
  NSData *data = [NSArchiver archivedDataWithRootObject: container];
  [data writeToFile: archive atomically: YES];
  NSMenu *menu = [NSApp mainMenu];
  id delegate = [NSApp delegate];
  NSArray *windows = [[NSApp windows] copy];
  YCodeEditorDocument *document =
      [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert ([[[document class] editorKind] isEqual: @"model"] &&
                  [document loadFromFile],
              @"Gorm packages select and load the model viewer");
  testAssert (
      modelViewContains ([document editorView], @"Hidden preview window")
          && modelViewContains ([document editorView], @"Archived label")
          && modelViewContains ([document editorView], @"Custom class window"),
      @"The embedded preview includes archived windows and their contents");
  testAssert (
      modelHasConnection (document, @"Outlet", @"File's Owner", @"mainWindow",
                          @"Window")
          && modelHasConnection (document, @"Action", @"Button",
                                 @"performPreviewAction:", @"First Responder"),
      @"Gorm inspector lists named outlets and responder actions");
  testAssert (![document isEditable] && ![document textView],
              @"Models have no text editing surface");
  NSTableView *connectionsTable = [document valueForKey: @"_connectionTable"];
  testAssert ([connectionsTable tableColumnWithIdentifier: @"diagnostic"]
                  != nil,
              @"Interface preview exposes connection diagnostics");
  NSEnumerator *toolbarViews =
      [[[document editorView] subviews] objectEnumerator];
  NSView *toolbarView;
  NSUInteger modelActions = 0;
  while ((toolbarView = [toolbarViews nextObject]))
    if ([toolbarView isKindOfClass: [NSButton class]]
        && ([NSStringFromSelector ([(NSButton *)toolbarView action])
                isEqual: @"openInInterfaceEditor:"]
            || [NSStringFromSelector ([(NSButton *)toolbarView action])
                isEqual: @"refreshPreview:"]
            || [NSStringFromSelector ([(NSButton *)toolbarView action])
                isEqual: @"openConnectionSource:"]))
      modelActions++;
  testAssert (
      modelActions == 3,
      @"Interface preview provides external editing, refresh, and source navigation actions");

  NSButton *previewButton
      = (NSButton *)modelWidget ([document editorView], [NSButton class]);
  NSSlider *previewSlider
      = (NSSlider *)modelWidget ([document editorView], [NSSlider class]);
  NSMenuView *previewMenu
      = (NSMenuView *)modelWidget ([document editorView], [NSMenuView class]);
  testAssert ([[previewButton title] isEqual: @"Preview button"],
              @"Preview embeds a native button");
  testAssert (
      NSEqualRects ([previewButton frame], NSMakeRect (20, 160, 120, 32)),
      @"Preview preserves archived widget geometry");
  /* GNUstep's unkeyed slider archive stores bounds and ticks, but not value. */
  testAssert (previewSlider != nil && [previewSlider maxValue] == 1 &&
                  [previewSlider numberOfTickMarks] == 5,
              @"Preview renders archived slider bounds and tick marks");
  testAssert (
      previewMenu != nil &&
          [[previewMenu menuItemCellForItemAtIndex: 0]
              isKindOfClass: [NSMenuItemCell class]]
          && [[[previewMenu menu] itemAtIndex: 2] state] == NSOnState,
      @"Menus render native menu cells, separators and checked states instead of text outlines");
  testAssert (![previewButton acceptsFirstResponder]
                  && ![previewSlider acceptsFirstResponder],
              @"Rendered widgets stay out of keyboard traversal");
  NSScrollView *objectsPane =
      [[[document editorView] subviews] objectAtIndex: 0];
  NSView *objectsCanvas = [objectsPane documentView];
  testAssert (
      !modelViewContains (objectsCanvas, @"NSMenuItem")
          && !modelViewContains (objectsCanvas, @"NSButtonCell")
          && !modelViewContains (objectsCanvas, @"NSTextFieldCell")
          && !modelViewContains (objectsCanvas, @"NSTableColumn")
          && !modelViewContains (objectsCanvas, @"NSTableHeaderCell"),
      @"Menu items, table columns, and cell subclasses are excluded from nonvisual objects");
  testAssert (
      modelViewContains (objectsCanvas, @"File's Owner")
          && modelWidget (objectsCanvas, [NSMenuView class]) == nil,
      @"The left pane contains nonvisual objects separately from graphical previews");
  renderModelPreview (document, @"/tmp/ycode-model-widgets.png");
  NSView *canvas = [[document scrollView] documentView];
  testAssert ([canvas hitTest: NSMakePoint (30, 100)] == canvas,
              @"Preview controls cannot receive mouse input");
  NSWindow *dragHost =
      [[NSWindow alloc] initWithContentRect: NSMakeRect (0, 0, 1000, 900)
                                  styleMask: NSTitledWindowMask
                                    backing: NSBackingStoreBuffered
                                      defer: NO];
  [dragHost setReleasedWhenClosed: NO];
  [dragHost setContentView: [document editorView]];
  [dragHost display];
  [dragHost orderFront: nil];
  NSTableView *lineTable = (NSTableView *)modelWidget ([document editorView],
                                                       [NSTableView class]);
  [lineTable selectRowIndexes: [NSIndexSet indexSetWithIndex: 1]
         byExtendingSelection: NO];
  NSArray *segments = [document valueForKey: @"_connectionLineWindows"];
  testAssert (
      [segments count] == 2 && [[segments objectAtIndex: 0] isVisible] &&
          [[segments objectAtIndex: 1] isVisible],
      @"Selecting a Gorm action draws two rectilinear window segments");
  NSWindow *horizontal = [segments count] ? [segments objectAtIndex: 0] : nil;
  NSWindow *vertical = [segments count] > 1 ? [segments objectAtIndex: 1] : nil;
  testAssert (
      [horizontal parentWindow] == dragHost && [horizontal ignoresMouseEvents]
          && ![horizontal canBecomeKeyWindow]
          && ![vertical canBecomeMainWindow],
      @"Connection windows follow their host without intercepting input or focus");
  NSRect oldLineFrame = [horizontal frame];
  NSArray *tags = [document valueForKey: @"_connectionTagWindows"];
  testAssert (modelConnectionTagsVisible (document, YES),
              @"Selecting a Gorm connection shows S and T markers");
  NSUInteger tagIndex;
  for (tagIndex = 0; tagIndex < [tags count]; tagIndex++)
    {
      NSWindow *tag = [tags objectAtIndex: tagIndex];
      NSString *name = tagIndex == 0 ? @"GormSourceTag" : @"GormTargetTag";
      NSString *path =
          [[NSBundle bundleForClass: [document class]] pathForResource: name
                                                               ofType: @"tiff"];
      NSImage *expected = [[NSImage alloc] initWithContentsOfFile: path];
      NSImage *actual = [(NSImageView *)[tag contentView] image];
      testAssert (
          expected != nil &&
              [[actual TIFFRepresentation]
                  isEqual: [expected TIFFRepresentation]],
          @"Connection markers use the original images bundled with the Model editor");
      testAssert (
          [tag parentWindow] == dragHost && [tag ignoresMouseEvents]
              && ![tag canBecomeKeyWindow] && ![tag canBecomeMainWindow],
          @"Connection markers do not intercept mouse input or window focus");
      [expected release];
    }
  NSWindow *sourceTag = [tags count] ? [tags objectAtIndex: 0] : nil;
  NSRect oldTagFrame = [sourceTag frame];

  NSView *previewFrame = [[previewButton superview] superview];
  NSPoint titlePoint =
      [canvas convertPoint: NSMakePoint (NSMidX ([previewFrame bounds]),
                                        NSMaxY ([previewFrame bounds]) - 10)
                  fromView: previewFrame];
  NSRect initialFrame = [previewFrame frame];
  NSPoint destination = NSMakePoint (titlePoint.x + 15, titlePoint.y + 40);
  [canvas mouseDown: modelMouseEvent (canvas, NSLeftMouseDown, titlePoint)];
  [canvas
      mouseDragged: modelMouseEvent (canvas, NSLeftMouseDragged, destination)];
  [canvas mouseUp: modelMouseEvent (canvas, NSLeftMouseUp, destination)];
  testAssert (
      NSMinX ([previewFrame frame]) == NSMinX (initialFrame) + 15
          && NSMinY ([previewFrame frame]) == NSMinY (initialFrame) + 40,
      @"Dragging a simulated title bar moves its window on the canvas");
  testAssert (!NSEqualRects (oldLineFrame, [horizontal frame]),
              @"Connection overlay follows simulated window dragging");
  testAssert (
      NSMinX ([sourceTag frame]) == NSMinX (oldTagFrame) + 15
          && NSMinY ([sourceTag frame]) == NSMinY (oldTagFrame) - 40,
      @"The source marker tracks the dragged control in screen coordinates");

  NSUserDefaults *lineDefaults = [NSUserDefaults standardUserDefaults];
  id savedLineColor =
      [[lineDefaults objectForKey: @"YCodeConnectionLineColor"] retain];
  id savedLineWidth =
      [[lineDefaults objectForKey: @"YCodeConnectionLineWidth"] retain];
  AppController *preferences = [AppController new];
  [preferences showPrefPanel: nil];
  NSPopUpButton *groups = [preferences
      valueForKeyPath: @"_preferencesController._preferencesGroup"];
  [groups selectItemWithTitle: @"Connection Line"];
  [groups sendAction: [groups action] to: [groups target]];
  testAssert (
      ![[preferences
          valueForKeyPath: @"_preferencesController._connectionPreferencesView"]
          isHidden]
          &&
          [[preferences valueForKeyPath:
                            @"_preferencesController._terminalPreferencesView"]
              isHidden],
      @"Preferences includes a separate Connection Line section");
  NSColorWell *lineWell = [preferences
      valueForKeyPath: @"_preferencesController._connectionColorWell"];
  NSPopUpButton *lineWidth = [preferences
      valueForKeyPath: @"_preferencesController._connectionWidthChoice"];
  [lineWell setColor: [NSColor greenColor]];
  [lineWell sendAction: [lineWell action] to: [lineWell target]];
  [lineWidth selectItemAtIndex: 4];
  [lineWidth sendAction: [lineWidth action] to: [lineWidth target]];
  testAssert (
      [horizontal frame].size.height == 5 && [vertical frame].size.width == 5
          && colorMatches ([horizontal backgroundColor], 0, 1, 0) &&
          [YCodePreferences connectionLineWidth] == 5
          && colorMatches ([YCodePreferences connectionLineColor], 0, 1, 0),
      @"Connection color and width preferences persist and update visible segments immediately");
  [[preferences valueForKeyPath: @"_preferencesController._preferencesPanel"]
      display];
  [dragHost display];
  captureModelScreen (@"/tmp/ycode-connection-preferences.png");
  if (savedLineColor)
    [lineDefaults setObject: savedLineColor forKey: @"YCodeConnectionLineColor"];
  else
    [lineDefaults removeObjectForKey: @"YCodeConnectionLineColor"];
  if (savedLineWidth)
    [lineDefaults setObject: savedLineWidth forKey: @"YCodeConnectionLineWidth"];
  else
    [lineDefaults removeObjectForKey: @"YCodeConnectionLineWidth"];
  [savedLineColor release];
  [savedLineWidth release];
  [lineDefaults synchronize];
  [[NSNotificationCenter defaultCenter]
      postNotificationName: YCodeConnectionPreferencesDidChangeNotification
                    object: nil];
  [[preferences valueForKeyPath: @"_preferencesController._preferencesPanel"]
      close];
  [preferences release];
  [[document editorView] setHidden: YES];
  testAssert (![horizontal isVisible] && ![vertical isVisible],
              @"Hiding the model viewer removes its connection windows");
  testAssert (modelConnectionTagsVisible (document, NO),
              @"Connection markers share the line visibility lifecycle");
  [[document editorView] setHidden: NO];
  testAssert ([horizontal isVisible] && [vertical isVisible],
              @"Showing the model viewer restores the selected connection");
  testAssert (modelConnectionTagsVisible (document, YES),
              @"Connection markers share the line visibility lifecycle");
  NSClipView *objectClip = [objectsPane contentView];
  NSSize objectCanvasSize = [objectsCanvas frame].size;
  [objectsCanvas setFrameSize: NSMakeSize (objectCanvasSize.width, 1400)];
  [objectClip scrollToPoint: NSMakePoint (0, 350)];
  testAssert (
      ![horizontal isVisible] && ![vertical isVisible],
      @"Connection lines hide when a scrolled endpoint leaves the visible canvas");
  testAssert (modelConnectionTagsVisible (document, NO),
              @"Connection markers share the line visibility lifecycle");
  [objectClip scrollToPoint: NSZeroPoint];
  [objectsCanvas setFrameSize: objectCanvasSize];
  testAssert (
      [horizontal isVisible] && [vertical isVisible],
      @"Connection lines reappear when their endpoints scroll back into view");
  testAssert (modelConnectionTagsVisible (document, YES),
              @"Connection markers share the line visibility lifecycle");
  [lineTable deselectAll: nil];
  testAssert (![horizontal isVisible] && ![vertical isVisible],
              @"Clearing connection selection hides the overlay");
  testAssert (modelConnectionTagsVisible (document, NO),
              @"Connection markers share the line visibility lifecycle");
  [lineTable selectRowIndexes: [NSIndexSet indexSetWithIndex: 0]
         byExtendingSelection: NO];
  testAssert (
      [horizontal isVisible] && [vertical isVisible],
      @"Selecting an outlet connects the owner icon to the window preview");
  captureModelScreen (@"/tmp/ycode-model-connection.png");
  NSRect movedFrame = [previewFrame frame];
  [canvas performSelector: @selector (layoutPreviews)];
  testAssert (NSEqualRects (movedFrame, [previewFrame frame]),
              @"Preview layout preserves manually positioned windows");
  NSPoint contentPoint = [canvas convertPoint: NSMakePoint (40, 40)
                                     fromView: previewFrame];
  [canvas mouseDown: modelMouseEvent (canvas, NSLeftMouseDown, contentPoint)];
  [canvas
      mouseDragged: modelMouseEvent (canvas, NSLeftMouseDragged, destination)];
  [canvas mouseUp: modelMouseEvent (canvas, NSLeftMouseUp, destination)];
  testAssert (
      NSEqualRects (movedFrame, [previewFrame frame])
          && NSEqualRects ([previewButton frame],
                           NSMakeRect (20, 160, 120, 32)),
      @"Dragging preview contents leaves windows and archived widgets unchanged");
  [dragHost close];
  testAssert (![horizontal isVisible] && ![vertical isVisible],
              @"Closing the viewer window hides all connection segments");
  testAssert (modelConnectionTagsVisible (document, NO),
              @"Connection markers share the line visibility lifecycle");

  [dragHost release];
  [document setModified: YES];
  testAssert (![document isModified] && [document saveToFile] &&
                  [data isEqual: [NSData dataWithContentsOfFile: archive]],
              @"Saving a preview leaves the archive untouched");
  testAssert (
      [document reloadFromFile]
          && modelViewContains ([document editorView], @"Archived label"),
      @"Repeated model loads retain the preview contents");
  NSNibOutletConnector *broken = [NSNibOutletConnector new];
  [broken setSource: @"Unknown controller"];
  [broken setDestination: @"Window"];
  [broken setLabel: @"window"];
  [[container connections] addObject: broken];
  [broken release];
  [[NSArchiver archivedDataWithRootObject: container] writeToFile: archive
                                                      atomically: YES];
  [[NSFileManager defaultManager]
      setAttributes: [NSDictionary dictionaryWithObject:
                                      [NSDate dateWithTimeIntervalSinceNow: 2]
                                                forKey: NSFileModificationDate]
       ofItemAtPath: archive
              error: NULL];
  [document performSelector: @selector (refreshChangedPreview)];
  NSArray *connectionRows = [document valueForKey: @"_connections"];
  testAssert (
      [[[connectionRows lastObject] objectForKey: @"diagnostic"]
          isEqual: @"Source object not found"],
      @"Returning from the interface editor reloads changed archives and identifies broken endpoints");
  [[container connections] removeAllObjects];
  [[NSArchiver archivedDataWithRootObject: container] writeToFile: archive
                                                      atomically: YES];
  testAssert ([document reloadFromFile] &&
                  [(NSTableView *)modelWidget (
                      [document editorView], [NSTableView class]) numberOfRows]
                      == 0
                  && modelViewContains ([document editorView],
                                        @"Connections — none in this model"),
              @"Reloading an unconnected model clears old inspector rows");

  NSEnumerator *e = [[NSApp windows] objectEnumerator];
  NSWindow *other;
  BOOL visible = NO;
  while ((other = [e nextObject]))
    if (![windows containsObject: other] && [other isVisible])
      visible = YES;
  testAssert (
      !visible && [NSApp mainMenu] == menu && [NSApp delegate] == delegate,
      @"Previewing does not show model windows or replace application state");
  [document release];
  [windows release];
  [container release];
  [window release];
  [custom release];
  [customWindow release];

  NSIBObjectData *nib = [NSIBObjectData new];
  NSWindowTemplate *nibWindow = [NSWindowTemplate new];
  NSView *nibContent =
      [[NSView alloc] initWithFrame: NSMakeRect (0, 0, 160, 100)];
  NSSlider *keyedSlider =
      [[NSSlider alloc] initWithFrame: NSMakeRect (10, 10, 120, 24)];
  [keyedSlider setMinValue: 0];
  [keyedSlider setMaxValue: 1];
  [keyedSlider setDoubleValue: 0.65];
  [nibContent addSubview: keyedSlider];
  [keyedSlider release];
  [nibWindow setView: nibContent];
  [nibWindow setTitle: @"Keyed NIB window"];
  outlet = [NSNibOutletConnector new];
  [outlet setSource: nibWindow];
  [outlet setDestination: keyedSlider];
  [outlet setLabel: @"valueSlider"];
  [[nib connections] addObject: outlet];
  [outlet release];
  NSMapInsert ([nib objects], nibWindow, nibWindow);
  NSMutableData *nibData = [NSMutableData data];
  NSKeyedArchiver *archiver =
      [[NSKeyedArchiver alloc] initForWritingWithMutableData: nibData];
  [archiver encodeObject: nib forKey: @"IB.objectdata"];
  [archiver finishEncoding];
  [archiver release];
  path = [directory stringByAppendingPathComponent: @"Preview.nib"];
  [[NSFileManager defaultManager] createDirectoryAtPath: path
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  [nibData
      writeToFile: [path stringByAppendingPathComponent: @"keyedobjects.nib"]
       atomically: YES];
  document = [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert (
      [document loadFromFile]
          && modelViewContains ([document editorView], @"Keyed NIB window"),
      @"Keyed NIB packages preview window templates without awakening the model");
  testAssert (modelHasConnection (document, @"Outlet", @"Keyed NIB window",
                                  @"valueSlider", @"NSSlider"),
              @"Keyed NIB inspector lists decoded object connections");
  previewSlider
      = (NSSlider *)modelWidget ([document editorView], [NSSlider class]);
  testAssert (previewSlider != nil
                  && fabs ([previewSlider doubleValue] - 0.65) < 0.001,
              @"Keyed NIB widget previews preserve archived values");
  testModelConnectionEndpoints (document, 0);
  [document release];
  [nib release];
  [nibWindow release];
  [nibContent release];

  path = [[NSBundle mainBundle] pathForResource: @"Ycode" ofType: @"gorm"];
  document = [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert (
      [document loadFromFile]
          && !modelViewContains ([document editorView], @"Unable to preview")
          && modelViewContains ([document editorView], @"AppController"),
      @"A real Gorm archive previews its application controller without constructing it");
  testAssert ([NSApp mainMenu] == menu && [NSApp delegate] == delegate,
              @"Real Gorm model previews leave application state intact");
  [document release];
  NSString *resources = [[NSBundle mainBundle] pathForResource: @"Templates"
                                                        ofType: nil];
  path =
      [resources stringByAppendingPathComponent: @"Application/MainMenu.xib"];
  document = [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert ([document loadFromFile]
                  && modelViewContains ([document editorView], @"Main Window")
                  && modelViewContains ([document editorView], @"Quit"),
              @"XIB previews include windows and nested menus");
  testAssert (
      [NSApp mainMenu] == menu && [NSApp delegate] == delegate
          && ![NSClassSwapper isInInterfaceBuilder],
      @"XIB loading restores decoder state without connecting outlets");
  testAssert (
      modelHasConnection (document, @"Outlet", @"File's Owner", @"delegate",
                          @"controller")
          && modelHasConnection (document, @"Action", @"Quit",
                                 @"terminate:", @"File's Owner"),
      @"XIB inspector displays outlets and actions in sender-to-receiver order");
  NSTableView *connectionTable = (NSTableView *)modelWidget (
      [document editorView], [NSTableView class]);
  testAssert ([connectionTable numberOfRows] == 5,
              @"XIB inspector shows every connection once");
  testModelConnectionEndpoints (document, 4);
  [document reloadFromFile];
  testAssert ([connectionTable numberOfRows] == 5,
              @"Reload replaces connection rows without duplicates");
  NSView *modelCanvas = [[document scrollView] documentView];
  objectsPane = [[[document editorView] subviews] objectAtIndex: 0];
  objectsCanvas = [objectsPane documentView];
  testAssert (objectsPane != [document scrollView]
                  && NSMaxX ([objectsPane frame])
                         <= NSMinX ([[document scrollView] frame]),
              @"Nonvisual objects have their own scrollable pane on the left");
  NSSize oldSize = [[document editorView] frame].size;
  CGFloat oldWidth = [[document scrollView] frame].size.width;
  [[document editorView]
      setFrameSize: NSMakeSize (oldSize.width + 120, oldSize.height + 80)];
  testAssert (
      [objectsPane frame].size.width == 140
          && fabs ([[document scrollView] frame].size.width - oldWidth - 120)
                 < 1
          && [objectsPane frame].size.height == oldSize.height + 80,
      @"Resizing keeps the object pane at the left and expands the preview");
  [[document editorView] setFrameSize: oldSize];
  NSEnumerator *tiles = [[objectsCanvas subviews] objectEnumerator];
  NSView *tile;
  NSUInteger iconCount = 0;
  CGFloat previousY = -1, iconX = -1;
  while ((tile = [tiles nextObject]))
    {
      NSImageView *iconView
          = (NSImageView *)modelWidget (tile, [NSImageView class]);
      if (!iconView)
        continue;
      NSString *name = [iconView toolTip];
      NSString *resource = @"GormUnknown";
      if ([name isEqual: @"File's Owner"])
        resource = @"GormFilesOwner";
      if ([name isEqual: @"First Responder"])
        resource = @"GormFirstResponder";
      NSString *resourcePath =
          [[NSBundle bundleForClass: [document class]] pathForResource: resource
                                                               ofType: @"tiff"];
      NSImage *expected =
          [[NSImage alloc] initWithContentsOfFile: resourcePath];
      testAssert (expected != nil &&
                      [[[iconView image] TIFFRepresentation]
                          isEqual: [expected TIFFRepresentation]],
                  @"Nonvisual objects use the matching bundled Gorm icons");
      [expected release];
      testAssert (NSMinY ([tile frame]) > previousY
                      && (iconX < 0 || NSMinX ([tile frame]) == iconX),
                  @"Object icons are stacked in the independent left pane");
      previousY = NSMinY ([tile frame]);
      iconX = NSMinX ([tile frame]);
      iconCount++;
    }
  testAssert (iconCount == 4
                  && modelViewContains (objectsCanvas, @"File's Owner")
                  && modelViewContains (objectsCanvas, @"First Responder"),
              @"XIB proxies and controllers all have labeled icons");
  NSMenuView *firstMenu
      = (NSMenuView *)modelWidget (modelCanvas, [NSMenuView class]);
  NSView *windowFrame
      = modelWidget (modelCanvas, NSClassFromString (@"YCModelWindowFrame"));
  NSSize naturalWindowSize = [windowFrame bounds].size;
  [[document editorView] setFrameSize: NSMakeSize (1800, 900)];
  testAssert (
      NSMinY ([firstMenu frame]) == NSMinY ([windowFrame frame])
          && NSMaxX ([firstMenu frame]) < NSMinX ([windowFrame frame]),
      @"Menus and windows share a row when the viewport is wide enough");
  [[document editorView] setFrameSize: NSMakeSize (800, 900)];
  testAssert (NSMinY ([windowFrame frame]) >= NSMaxY ([firstMenu frame]) + 24,
              @"Narrowing the viewport wraps windows below the menu row");
  testAssert (
      fabs ([modelCanvas frame].size.width -
            [[document scrollView] contentSize].width)
              < 1
          && ![[document scrollView] hasHorizontalScroller],
      @"Preview canvas fits the viewport without horizontal scrolling");
  [[document editorView] setFrameSize: NSMakeSize (400, 300)];
  testAssert (
      NSMaxX ([windowFrame frame]) <= [modelCanvas bounds].size.width &&
          [windowFrame frame].size.width < naturalWindowSize.width
          && NSEqualSizes ([windowFrame bounds].size, naturalWindowSize),
      @"Oversized windows fit narrow viewports while preserving archived coordinates");
  testAssert (NSMaxY ([windowFrame frame]) <= [modelCanvas bounds].size.height,
              @"Wrapped previews remain reachable by vertical scrolling");
  [[document editorView] setFrameSize: NSMakeSize (1800, 900)];
  testAssert (NSEqualSizes ([windowFrame frame].size, naturalWindowSize)
                  && NSMinY ([firstMenu frame])
                         == NSMinY ([windowFrame frame]),
              @"Widening restores natural preview sizes and the shared row");
  [[document editorView] setFrameSize: NSMakeSize (800, 900)];
  renderModelPreview (document, @"/tmp/ycode-model-preview.png");
  [document release];
  path = [directory stringByAppendingPathComponent: @"Broken.nib"];
  [@"invalid archive" writeToFile: path
                       atomically: YES
                         encoding: NSUTF8StringEncoding
                            error: NULL];
  document = [[YCodeEditorDocument alloc] initWithFilePath: path];
  testAssert (
      [document loadFromFile]
          && modelViewContains ([document editorView], @"Unable to preview"),
      @"Unsupported models show an explanation inside the editor pane");
  testAssert (
      modelViewContains ([document editorView], @"Connections unavailable") &&
          [(NSTableView *)modelWidget ([document editorView],
                                       [NSTableView class]) numberOfRows]
              == 0,
      @"Unsupported models do not imply an empty but readable connection list");

  testAssert (![NSClassSwapper isInInterfaceBuilder],
              @"Failed model loading restores decoder state");
  [document release];
#endif
}
