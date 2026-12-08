/*******************************************************************
 *
 *  grmacos.m  native Cocoa graphics driver for macOS
 *
 *  Copyright (C) 2026 by
 *  The FreeType Development Team - https://freetype.org
 *
 *  This file is part of the FreeType project, and may only be used,
 *  modified, and distributed under the terms of the FreeType project
 *  license, LICENSE.TXT.
 *
 ******************************************************************/

#import <AppKit/AppKit.h>

#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "grobjs.h"
#include "grmacos.h"

#define KEY_QUEUE_SIZE  64

  typedef struct grMacOSSurfaceRec_  grMacOSSurface;

  struct grMacOSSurfaceRec_
  {
    grSurface       root;
    grMacOSSurface* next;
    NSWindow*       window;
    NSView*         view;
    id              delegate;
    uint32_t*       pixels;
    size_t          pixels_size;
    int             pending_width;
    int             pending_height;
    int             closed;
    int             resizing;
    grKey           keys[KEY_QUEUE_SIZE];
    unsigned int    key_head;
    unsigned int    key_count;
  };

  static grMacOSSurface*  surfaces;


  static void
  gr_macos_queue_key( grMacOSSurface*  surface,
                      grKey            key )
  {
    unsigned int  index;

    if ( key == grKeyNone )
      return;
    if ( surface->key_count == KEY_QUEUE_SIZE )
    {
      surface->key_head = ( surface->key_head + 1 ) % KEY_QUEUE_SIZE;
      surface->key_count--;
    }
    index = ( surface->key_head + surface->key_count ) % KEY_QUEUE_SIZE;
    surface->keys[index] = key;
    surface->key_count++;
  }


  static void
  gr_macos_note_size( grMacOSSurface*  surface )
  {
    NSSize  size;

    if ( !surface || surface->resizing || !surface->view )
      return;
    size = [surface->view convertSizeToBacking:[surface->view bounds].size];
    if ( size.width >= 1 && size.height >= 1 &&
         size.width <= INT_MAX && size.height <= INT_MAX )
    {
      surface->pending_width  = (int)( size.width  + 0.5 );
      surface->pending_height = (int)( size.height + 0.5 );
    }
  }


@interface GRMacOSView : NSView
{
  grMacOSSurface*  _surface;
}
- (id)initWithFrame:(NSRect)frame surface:(grMacOSSurface*)surface;
@end

@implementation GRMacOSView
- (id)initWithFrame:(NSRect)frame surface:(grMacOSSurface*)surface
{
  self = [super initWithFrame:frame];
  if ( self )
    _surface = surface;
  return self;
}

- (BOOL)isFlipped
{
  return YES;
}

- (void)drawRect:(NSRect)dirtyRect
{
  CGColorSpaceRef  color_space;
  CGDataProviderRef provider;
  CGImageRef       image_ref;
  NSImage*         image;
  grBitmap*        bitmap;

  (void)dirtyRect;
  if ( !_surface || !_surface->pixels )
    return;
  bitmap = &_surface->root.bitmap;
  color_space = CGColorSpaceCreateDeviceRGB();
  provider = CGDataProviderCreateWithData( NULL, _surface->pixels,
                                           _surface->pixels_size, NULL );
  image_ref = CGImageCreate( (size_t)bitmap->width, (size_t)bitmap->rows,
                             8, 32, (size_t)bitmap->width * 4,
                             color_space,
                             kCGBitmapByteOrder32Little |
                               kCGImageAlphaNoneSkipFirst,
                             provider, NULL, false,
                             kCGRenderingIntentDefault );
  if ( image_ref )
  {
    image = [[NSImage alloc] initWithCGImage:image_ref size:NSZeroSize];
    [[NSGraphicsContext currentContext]
      setImageInterpolation:NSImageInterpolationNone];
    [image drawInRect:[self bounds]
             fromRect:NSZeroRect
            operation:NSCompositingOperationCopy
             fraction:1.0
       respectFlipped:YES
                hints:nil];
    [image release];
    CGImageRelease( image_ref );
  }
  CGDataProviderRelease( provider );
  CGColorSpaceRelease( color_space );
}
@end


@interface GRMacOSWindowDelegate : NSObject <NSWindowDelegate>
{
  grMacOSSurface*  _surface;
}
- (id)initWithSurface:(grMacOSSurface*)surface;
@end

@implementation GRMacOSWindowDelegate
- (id)initWithSurface:(grMacOSSurface*)surface
{
  self = [super init];
  if ( self )
    _surface = surface;
  return self;
}

- (void)windowWillClose:(NSNotification*)notification
{
  (void)notification;
  if ( _surface )
    _surface->closed = 1;
}

- (void)windowDidResize:(NSNotification*)notification
{
  (void)notification;
  gr_macos_note_size( _surface );
}

- (void)windowDidChangeBackingProperties:(NSNotification*)notification
{
  (void)notification;
  gr_macos_note_size( _surface );
}
@end


  static grMacOSSurface*
  gr_macos_event_surface( NSEvent*  event )
  {
    grMacOSSurface*  surface;

    for ( surface = surfaces; surface; surface = surface->next )
      if ( surface->window == [event window] )
        return surface;
    return NULL;
  }


  static grKey
  gr_macos_translate_key( NSEvent*  event )
  {
    NSString*  characters = [event characters];
    NSString*  unmodified = [event charactersIgnoringModifiers];
    unichar    value;

    if ( [unmodified length] == 0 )
      return grKeyNone;
    value = [unmodified characterAtIndex:0];
    switch ( value )
    {
    case NSHomeFunctionKey:      return grKeyHome;
    case NSEndFunctionKey:       return grKeyEnd;
    case NSPageUpFunctionKey:    return grKeyPageUp;
    case NSPageDownFunctionKey:  return grKeyPageDown;
    case NSLeftArrowFunctionKey: return grKeyLeft;
    case NSRightArrowFunctionKey:return grKeyRight;
    case NSUpArrowFunctionKey:   return grKeyUp;
    case NSDownArrowFunctionKey: return grKeyDown;
    case NSInsertFunctionKey:    return grKeyIns;
    case NSDeleteFunctionKey:    return grKeyDel;
    case NSF1FunctionKey:        return grKeyF1;
    case NSF2FunctionKey:        return grKeyF2;
    case NSF3FunctionKey:        return grKeyF3;
    case NSF4FunctionKey:        return grKeyF4;
    case NSF5FunctionKey:        return grKeyF5;
    case NSF6FunctionKey:        return grKeyF6;
    case NSF7FunctionKey:        return grKeyF7;
    case NSF8FunctionKey:        return grKeyF8;
    case NSF9FunctionKey:        return grKeyF9;
    case NSF10FunctionKey:       return grKeyF10;
    case NSF11FunctionKey:       return grKeyF11;
    case NSF12FunctionKey:       return grKeyF12;
    default:
      break;
    }

    if ( [characters length] == 0 )
      return grKeyNone;
    value = [characters characterAtIndex:0];
    switch ( value )
    {
    case 0x08:
    case 0x7F: return grKeyBackSpace;
    case '\t': return grKeyTab;
    case '\r':
    case '\n': return grKeyReturn;
    case 0x1B: return grKeyEsc;
    default:
      return value <= 0xFF ? grKEY( value ) : grKeyNone;
    }
  }


  static int
  gr_macos_resize( grMacOSSurface*  surface,
                   int              width,
                   int              height )
  {
    uint32_t*  pixels;
    size_t     size;

    if ( width <= 0 || height <= 0 || width > INT_MAX / 4 ||
         (size_t)width > SIZE_MAX / 4 / (size_t)height )
      return 0;
    size = (size_t)width * (size_t)height * 4;
    pixels = (uint32_t*)realloc( surface->pixels, size );
    if ( !pixels )
    {
      grError = gr_err_memory;
      return 0;
    }
    surface->pixels      = pixels;
    surface->pixels_size = size;
    if ( grNewBitmap( surface->root.bitmap.mode,
                      surface->root.bitmap.grays,
                      width, height, &surface->root.bitmap ) )
      return 0;
    memset( pixels, 0, size );
    return 1;
  }


  static void
  gr_macos_convert_rectangle( grMacOSSurface*  surface,
                              int              x,
                              int              y,
                              int              width,
                              int              height )
  {
    grBitmap*      bitmap = &surface->root.bitmap;
    unsigned char* source;
    int            source_pitch = bitmap->pitch;
    int            row;
    int64_t        right = (int64_t)x + width;
    int64_t        bottom = (int64_t)y + height;

    if ( width <= 0 || height <= 0 || right <= 0 || bottom <= 0 ||
         x >= bitmap->width || y >= bitmap->rows )
      return;
    if ( x < 0 ) x = 0;
    if ( y < 0 ) y = 0;
    if ( right > bitmap->width ) right = bitmap->width;
    if ( bottom > bitmap->rows ) bottom = bitmap->rows;
    width  = (int)right - x;
    height = (int)bottom - y;

    source = bitmap->buffer;
    if ( source_pitch < 0 )
      source -= ( bitmap->rows - 1 ) * source_pitch;
    for ( row = y; row < y + height; row++ )
    {
      unsigned char* src = source + row * source_pitch;
      uint32_t*      dst = surface->pixels + (size_t)row * bitmap->width;
      int            column;

      for ( column = x; column < x + width; column++ )
      {
        unsigned int  red, green, blue;

        switch ( bitmap->mode )
        {
        case gr_pixel_mode_mono:
          red = ( src[column >> 3] & ( 0x80U >> ( column & 7 ) ) )
                  ? 255 : 0;
          green = blue = red;
          break;
        case gr_pixel_mode_gray:
          red = bitmap->grays > 1
                  ? src[column] * 255U / ( (unsigned int)bitmap->grays - 1 )
                  : 0;
          green = blue = red;
          break;
        case gr_pixel_mode_rgb24:
          red   = src[column * 3];
          green = src[column * 3 + 1];
          blue  = src[column * 3 + 2];
          break;
        default: /* gr_pixel_mode_rgb32 is native 0xAARRGGBB. */
          dst[column] = ( (uint32_t*)src )[column] | 0xFF000000U;
          continue;
        }
        dst[column] = 0xFF000000U | red << 16 | green << 8 | blue;
      }
    }
  }


  static void
  gr_macos_surface_refresh( grSurface*  base,
                            int         x,
                            int         y,
                            int         width,
                            int         height )
  {
    grMacOSSurface*  surface = (grMacOSSurface*)base;

    @autoreleasepool
    {
      gr_macos_convert_rectangle( surface, x, y, width, height );
      [surface->view setNeedsDisplay:YES];
      [surface->view displayIfNeeded];
    }
  }


  static void
  gr_macos_surface_set_title( grSurface*   base,
                              const char*  title )
  {
    grMacOSSurface*  surface = (grMacOSSurface*)base;

    @autoreleasepool
    {
      NSString*  string = [NSString stringWithUTF8String:title];

      [surface->window setTitle:string ? string : @""];
    }
  }


  static int
  gr_macos_next_event( NSDate*  expiration )
  {
    NSEvent*          event;
    grMacOSSurface*   surface;

    event = [NSApp nextEventMatchingMask:NSEventMaskAny
                                untilDate:expiration
                                   inMode:NSDefaultRunLoopMode
                                  dequeue:YES];
    if ( !event )
      return 0;
    surface = gr_macos_event_surface( event );
    if ( [event type] == NSEventTypeKeyDown && surface )
      gr_macos_queue_key( surface, gr_macos_translate_key( event ) );
    else
      [NSApp sendEvent:event];
    [NSApp updateWindows];
    return 1;
  }


  static int
  gr_macos_surface_listen( grSurface*  base,
                           int         event_mode,
                           grEvent*    event )
  {
    grMacOSSurface*  surface = (grMacOSSurface*)base;

    memset( event, 0, sizeof ( *event ) );
    @autoreleasepool
    {
      for (;;)
      {
        if ( surface->closed )
        {
          event->type = gr_event_key;
          event->key  = grKeyEsc;
          return 1;
        }
        if ( surface->pending_width != base->bitmap.width ||
             surface->pending_height != base->bitmap.rows )
        {
          int  width  = surface->pending_width;
          int  height = surface->pending_height;

          if ( gr_macos_resize( surface, width, height ) )
          {
            event->type = gr_event_resize;
            event->x    = width;
            event->y    = height;
            return 1;
          }
          surface->closed = 1;
          continue;
        }
        if ( event_mode == gr_event_flush )
        {
          surface->key_count = 0;
          while ( gr_macos_next_event( [NSDate distantPast] ) )
            ;
          surface->key_count = 0;
          return 0;
        }
        if ( surface->key_count )
        {
          event->type = gr_event_key;
          event->key  = surface->keys[surface->key_head];
          surface->key_head = ( surface->key_head + 1 ) % KEY_QUEUE_SIZE;
          surface->key_count--;
          return 1;
        }
        if ( !gr_macos_next_event( event_mode == gr_event_poll
                                     ? [NSDate distantPast]
                                     : [NSDate distantFuture] ) )
          return 0;
      }
    }
  }


  static void
  gr_macos_surface_done( grSurface*  base )
  {
    grMacOSSurface*   surface = (grMacOSSurface*)base;
    grMacOSSurface**  link = &surfaces;

    while ( *link && *link != surface )
      link = &( *link )->next;
    if ( *link )
      *link = surface->next;
    @autoreleasepool
    {
      [surface->window setDelegate:nil];
      [surface->window orderOut:nil];
      [surface->window close];
      [surface->delegate release];
      [surface->window release];
    }
    free( surface->pixels );
    grDoneBitmap( &base->bitmap );
  }


  static int
  gr_macos_surface_init( grSurface*  base,
                         grBitmap*   bitmap )
  {
    grMacOSSurface*  surface = (grMacOSSurface*)base;

    if ( bitmap->mode == gr_pixel_mode_none )
      bitmap->mode = gr_pixel_mode_rgb32;
    if ( bitmap->mode != gr_pixel_mode_mono  &&
         bitmap->mode != gr_pixel_mode_gray  &&
         bitmap->mode != gr_pixel_mode_rgb24 &&
         bitmap->mode != gr_pixel_mode_rgb32 )
    {
      grError = gr_err_bad_target_depth;
      return 0;
    }
    if ( bitmap->width <= 0 || bitmap->rows <= 0 )
    {
      grError = gr_err_bad_argument;
      return 0;
    }
    base->bitmap.mode  = bitmap->mode;
    base->bitmap.grays = bitmap->grays;
    if ( !gr_macos_resize( surface, bitmap->width, bitmap->rows ) )
      return 0;

    @autoreleasepool
    {
      NSScreen*  screen = [NSScreen mainScreen];
      CGFloat    scale = screen ? [screen backingScaleFactor] : 1.0;
      NSRect     frame = NSMakeRect( 0, 0,
                                     bitmap->width / scale,
                                     bitmap->rows / scale );
      NSUInteger style = NSWindowStyleMaskTitled |
                         NSWindowStyleMaskClosable |
                         NSWindowStyleMaskMiniaturizable |
                         NSWindowStyleMaskResizable;

      surface->resizing = 1;
      surface->window = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:style
                    backing:NSBackingStoreBuffered
                      defer:NO];
      if ( !surface->window )
        goto Fail;
      surface->view = [[GRMacOSView alloc]
        initWithFrame:[[surface->window contentView] bounds] surface:surface];
      [surface->view setAutoresizingMask:NSViewWidthSizable |
                                         NSViewHeightSizable];
      [surface->window setContentView:surface->view];
      [surface->view release];
      surface->delegate = [[GRMacOSWindowDelegate alloc]
                            initWithSurface:surface];
      [surface->window setDelegate:surface->delegate];
      [surface->window setReleasedWhenClosed:NO];
      [surface->window setTitle:@"FreeType"];
      [surface->window center];
      [surface->window makeKeyAndOrderFront:nil];
      [NSApp activateIgnoringOtherApps:YES];
      surface->resizing = 0;
      gr_macos_note_size( surface );
    }

    surface->next = surfaces;
    surfaces = surface;
    base->device       = &gr_macos_device;
    base->refresh      = 0;
    base->owner        = 0;
    base->done         = gr_macos_surface_done;
    base->refresh_rect = gr_macos_surface_refresh;
    base->set_title    = gr_macos_surface_set_title;
    base->set_icon     = NULL;
    base->listen_event = gr_macos_surface_listen;
    *bitmap = base->bitmap;
    return 1;

  Fail:
    surface->resizing = 0;
    gr_macos_surface_done( base );
    return 0;
  }


  static int
  gr_macos_device_init( void )
  {
    if ( ![NSThread isMainThread] )
      return -1;
    @autoreleasepool
    {
      [NSApplication sharedApplication];
      [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
      [NSApp finishLaunching];
    }
    return 0;
  }


  static void
  gr_macos_device_done( void )
  {
    /* NSApplication is a process-wide singleton and must not be released. */
  }


  static grPixelMode  pixel_modes[] =
  {
    gr_pixel_mode_mono,
    gr_pixel_mode_gray,
    gr_pixel_mode_rgb24,
    gr_pixel_mode_rgb32
  };

  grDevice  gr_macos_device =
  {
    sizeof ( grMacOSSurface ),
    "macos",
    gr_macos_device_init,
    gr_macos_device_done,
    gr_macos_surface_init,
    sizeof ( pixel_modes ) / sizeof ( pixel_modes[0] ),
    pixel_modes
  };

/* End */
