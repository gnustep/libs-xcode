/*
   Project: Ycode

   Copyright (C) 2026 Free Software Foundation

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

#ifndef YCODE_UML_DIAGRAM_H
#define YCODE_UML_DIAGRAM_H

#import <AppKit/AppKit.h>
@class YCodeProject, YCodeUMLCanvas;

/** A project-owned class browser. The diagram never modifies source files. */
@interface YCodeUMLDiagram : NSObject
{
  YCodeProject *_project;
  NSPanel *_panel;
  NSScrollView *_scroll;
  YCodeUMLCanvas *_canvas;
  NSPopUpButton *_focus;
  NSButton *_members;
  NSButton *_associations;
  NSButton *_dependencies;
  NSButton *_export;
  NSTextField *_summary;
  NSMutableDictionary *_types;
  CGFloat _zoom;
  NSUInteger _unreadable;
}

- (id) initWithProject: (YCodeProject *)project;
- (void) show;
- (void) close;
@end
#endif
