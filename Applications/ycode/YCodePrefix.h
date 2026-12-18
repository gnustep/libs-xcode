/* Native compatibility definitions; GNUstep supplies these in Foundation. */
#ifdef __OBJC__
#import <XCode/GSXCCommon.h>
#ifndef CREATE_AUTORELEASE_POOL
/**
 * Declares and creates a caller-owned autorelease pool named by the macro
 * argument. The caller must drain or release it.
 */
#define CREATE_AUTORELEASE_POOL(pool)                                         \
  NSAutoreleasePool *pool = [NSAutoreleasePool new]
#endif
#ifndef RETAIN
/**
 * Retains and returns the supplied object under manual reference counting.
 */
#define RETAIN(object) [(object) retain]
#endif
#endif
