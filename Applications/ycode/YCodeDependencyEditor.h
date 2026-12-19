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

#ifndef _YCODEDEPENDENCYEDITOR_H_
#define _YCODEDEPENDENCYEDITOR_H_

#import <AppKit/AppKit.h>

@class YCodeProject, YCodeDependencyCanvas, YCodeANSITranscript;

/** A project-owned editor for local target and aggregate prerequisites. */
@interface YCodeDependencyEditor : NSObject
{
  YCodeProject *_project;
  NSString *_snapshot;
  NSString *_path;
  NSData *_original;
  NSMutableArray *_nodes;
  NSMutableDictionary *_links;
  NSMutableDictionary *_names;
  NSMutableDictionary *_states;
  NSArray *_waves;
  NSString *_selected;
  NSString *_active;
  YCodeANSITranscript *_decoder;
  NSMutableString *_line;
  BOOL _aggregate;
  BOOL _editable;
  BOOL _dirty;
  NSPanel *_panel;
  YCodeDependencyCanvas *_canvas;
  NSTextField *_message;
  NSTextField *_summary;
  NSPopUpButton *_consumer;
  NSPopUpButton *_input;
  NSButton *_toggle;
  NSButton *_earlier;
  NSButton *_later;
  NSButton *_apply;
}

/** Initialize without retaining the owning project. */
- (id) initWithProject: (YCodeProject *)project;
- (void) show;
- (BOOL) canClose;
- (void) close;
/** Replace the draft with the project's saved graph. */
- (BOOL) reload;
/** Commit the graph after checking the source snapshot and build state. */
- (BOOL) save;
/** Identifiers are Xcode object IDs or resolved subproject paths. */
- (NSArray *) nodes;
- (NSArray *) prerequisites: (NSString *)node;
/** Each wave contains nodes that can build independently of one another. */
- (NSArray *) waves;
- (BOOL) setPrerequisite: (NSString *)input
                forNode: (NSString *)node
                enabled: (BOOL)enabled;
- (BOOL) moveNode: (NSString *)node by: (NSInteger)offset;
- (BOOL) isDirty;
/** Consume the owning build's output without replacing its console delegate. */
- (void) buildStarted;
- (void) buildOutput: (NSString *)text;
- (void) buildFinished: (NSString *)state;

@end
#endif
