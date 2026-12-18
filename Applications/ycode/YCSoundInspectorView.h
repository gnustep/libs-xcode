/*
   Project: Ycode

   Copyright (C) 2018 Free Software Foundation

   Author: Gregory John Casamento,,,

   Created: 2018-12-17 20:16:45 -0500 by heron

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

#import "YCInspectorView.h"

/**
 * Sound inspector providing waveform decoding, playback controls, and file
 * information.
 */
@interface YCSoundInspectorView : YCInspectorView
{
  NSString *_path;
  NSSound *_sound;
  NSThread *_decoder;
  NSTimer *_timer;
  NSData *_peaks;
  NSTextField *_title;
  NSTextField *_status;
  NSView *_waveform;
  NSButton *_play;
  NSButton *_stop;
  BOOL _paused;
  NSUInteger _generation;
  NSTimeInterval _duration;
}

/**
 * Starts, pauses, or resumes playback of the inspected sound.
 */
- (void) togglePlayback: (id)sender;

/**
 * Stops playback of the inspected sound and resets its playback position.
 */
- (void) stopPlayback: (id)sender;
@end
