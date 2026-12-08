/*******************************************************************
 *
 *  grmacos.h  native graphics driver for macOS (header)
 *
 *  Copyright (C) 2026 by
 *  The FreeType Development Team - https://freetype.org
 *
 *  This file is part of the FreeType project, and may only be used,
 *  modified, and distributed under the terms of the FreeType project
 *  license, LICENSE.TXT.
 *
 ******************************************************************/

#ifndef GRMACOS_H_
#define GRMACOS_H_

#include "grdevice.h"

  extern grDevice  gr_macos_device;

#ifdef GR_INIT_BUILD
  static grDeviceChain  gr_macos_device_chain =
  {
    "macos",
    &gr_macos_device,
    GR_INIT_DEVICE_CHAIN
  };

#undef GR_INIT_DEVICE_CHAIN
#define GR_INIT_DEVICE_CHAIN  &gr_macos_device_chain
#endif

#endif /* GRMACOS_H_ */
