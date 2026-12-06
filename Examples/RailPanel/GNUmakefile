ifeq ($(GNUSTEP_MAKEFILES),)
GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
debug = yes
include $(GNUSTEP_MAKEFILES)/common.make
APP_NAME = RailPanel
RailPanel_OBJC_FILES = main.m AppController.m RPBoardView.m RPSimulation.m
RailPanel_HEADER_FILES = AppController.h RPBoardView.h RPSimulation.h
include $(GNUSTEP_MAKEFILES)/application.make
.PHONY: check
check::
	$(MAKE) -C Tests check
