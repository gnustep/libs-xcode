ifeq ($(GNUSTEP_MAKEFILES),)
GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
debug = yes
include $(GNUSTEP_MAKEFILES)/common.make
TOOL_NAME = RailPanelTests
RailPanelTests_OBJC_FILES = main.m ../RPSimulation.m
include $(GNUSTEP_MAKEFILES)/tool.make
.PHONY: check
check:: all
	./obj/RailPanelTests
