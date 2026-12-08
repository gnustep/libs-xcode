ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
include $(GNUSTEP_MAKEFILES)/common.make
BUNDLE_NAME = Buildtool
Buildtool_PRINCIPAL_CLASS = YCodeBuildtoolEditorDocument
Buildtool_OBJC_FILES = YCodeBuildtoolConfiguration.m YCodeBuildtoolEditorDocument.m
Buildtool_HEADER_FILES = YCodeBuildtoolConfiguration.h
Buildtool_RESOURCE_FILES = Settings.plist
Buildtool_INCLUDE_DIRS = -I../.. -I../../../..
include $(GNUSTEP_MAKEFILES)/bundle.make
