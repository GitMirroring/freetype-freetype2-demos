/*******************************************************************
 *
 *  grmacos-test.m  macOS driver regression tests
 *
 *  Copyright (C) 2026 by
 *  The FreeType Development Team - https://freetype.org
 *
 *  This file is part of the FreeType project, and may only be used,
 *  modified, and distributed under the terms of the FreeType project
 *  license, LICENSE.TXT.
 *
 ******************************************************************/

/* Include the implementation to test its private pixel conversion. */
#include "grmacos.m"

#undef NDEBUG
#include <assert.h>
#include <stdio.h>


  int
  main( void )
  {
    grMacOSSurface  surface = { 0 };
    uint32_t        target[18];
    unsigned char   rgb24[] = { 255, 0, 0, 0, 255, 0, 0, 0,
                                0, 0, 255, 18, 52, 86, 0, 0 };
    uint32_t        rgb32[] = { 0x00123456, 0xABFEDCBA };
    unsigned char   gray[] = { 0, 1, 2, 3 };
    unsigned char   mono[] = { 0x81, 0x80, 0x40, 0 };
    unsigned int    i;

    surface.root.bitmap.width  = 2;
    surface.root.bitmap.rows   = 2;
    surface.root.bitmap.pitch  = 8;
    surface.root.bitmap.mode   = gr_pixel_mode_rgb24;
    surface.root.bitmap.buffer = rgb24;
    surface.pixels = target;
    gr_macos_convert_rectangle( &surface, 0, 0, 2, 2 );
    assert( target[0] == 0xFFFF0000 && target[1] == 0xFF00FF00 );
    assert( target[2] == 0xFF0000FF && target[3] == 0xFF123456 );

    surface.root.bitmap.pitch  = -8;
    gr_macos_convert_rectangle( &surface, 0, 0, 2, 2 );
    assert( target[0] == 0xFF0000FF && target[1] == 0xFF123456 );
    assert( target[2] == 0xFFFF0000 && target[3] == 0xFF00FF00 );

    surface.root.bitmap.pitch  = 8;
    surface.root.bitmap.rows   = 1;
    surface.root.bitmap.mode   = gr_pixel_mode_rgb32;
    surface.root.bitmap.buffer = (unsigned char*)rgb32;
    gr_macos_convert_rectangle( &surface, 0, 0, 2, 1 );
    assert( target[0] == 0xFF123456 && target[1] == 0xFFFEDCBA );

    surface.root.bitmap.rows   = 2;
    surface.root.bitmap.pitch  = 2;
    surface.root.bitmap.mode   = gr_pixel_mode_gray;
    surface.root.bitmap.grays  = 4;
    surface.root.bitmap.buffer = gray;
    gr_macos_convert_rectangle( &surface, 0, 0, 2, 2 );
    for ( i = 0; i < 4; i++ )
      assert( target[i] == ( 0xFF000000U | i * 0x555555U ) );

    surface.root.bitmap.width  = 9;
    surface.root.bitmap.pitch  = 2;
    surface.root.bitmap.mode   = gr_pixel_mode_mono;
    surface.root.bitmap.buffer = mono;
    gr_macos_convert_rectangle( &surface, 0, 0, 9, 2 );
    for ( i = 0; i < 18; i++ )
      assert( target[i] == ( i == 0 || i == 7 || i == 8 || i == 10
                              ? 0xFFFFFFFFU : 0xFF000000U ) );

    puts( "macOS graphics conversion tests passed." );
    return 0;
  }

/* End */
