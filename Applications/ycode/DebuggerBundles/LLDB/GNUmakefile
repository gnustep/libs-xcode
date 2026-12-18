ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
include $(GNUSTEP_MAKEFILES)/common.make
BUNDLE_NAME = LLDB
LLDB_PRINCIPAL_CLASS = YCodeLLDBDebugger
LLDB_OBJC_FILES = YCodeLLDBDebugger.m
LLDB_INCLUDE_DIRS = -I../..
LLDB_RESOURCE_FILES = Debugger.plist
# Embedded in the application's Debuggers resources.
include $(GNUSTEP_MAKEFILES)/bundle.make
