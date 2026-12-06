ifeq ($(GNUSTEP_MAKEFILES),)
GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif

# Keep the quickstart counter visible to GDB, including ordinary Build/Run.
debug = yes
include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = FirstApp
FirstApp_OBJC_FILES = main.m AppController.m
FirstApp_HEADER_FILES = AppController.h
FirstApp_RESOURCE_FILES = MainMenu.gorm
FirstApp_MAIN_MODEL_FILE = MainMenu

include $(GNUSTEP_MAKEFILES)/application.make
