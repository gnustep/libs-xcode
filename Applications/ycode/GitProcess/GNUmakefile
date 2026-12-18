ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
include $(GNUSTEP_MAKEFILES)/common.make
TOOL_NAME = ycode-git-process
ycode-git-process_C_FILES = main.c
include $(GNUSTEP_MAKEFILES)/tool.make
