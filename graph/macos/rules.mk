#**************************************************************************
#*
#*  macOS-specific rules for the native Cocoa graphics driver.
#*
#**************************************************************************

ifeq ($(shell uname -s),Darwin)
  GR_MACOS := $(GRAPH)/macos

  GRAPH_OBJS += $(OBJ_DIR_2)/grmacos.$(O)
  GRAPH_LINK += -framework AppKit
  DEVICES    += MACOS

  $(OBJ_DIR_2)/grmacos.$(O): $(GR_MACOS)/grmacos.m \
                             $(GR_MACOS)/grmacos.h $(GRAPH_H)
  ifneq ($(LIBTOOL),)
	  $(LIBTOOL) --mode=compile $(CC) -static $(CFLAGS) \
                     $(GRAPH_INCLUDES:%=$I%) -x objective-c \
                     $T$(subst /,$(COMPILER_SEP),$@ $<)
  else
	  $(CC) $(CFLAGS) $(GRAPH_INCLUDES:%=$I%) -x objective-c \
                $T$(subst /,$(COMPILER_SEP),$@ $<)
  endif
endif

# EOF
