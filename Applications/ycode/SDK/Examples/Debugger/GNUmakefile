ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make
# Override YCODE_SDK when using a staged SDK or a custom installation.
YCODE_SDK ?= $(firstword $(wildcard $(GNUSTEP_USER_LIBRARY)/Ycode/SDK $(GNUSTEP_LOCAL_LIBRARY)/Ycode/SDK $(GNUSTEP_SYSTEM_LIBRARY)/Ycode/SDK))
ifeq ($(strip $(YCODE_SDK)),)
 $(error Install the Ycode SDK or set YCODE_SDK to its directory)
endif
BUNDLE_NAME = SDKDebugger
SDKDebugger_PRINCIPAL_CLASS = YCSDKDebugger
SDKDebugger_OBJC_FILES = YCSDKDebugger.m
SDKDebugger_RESOURCE_FILES = Debugger.plist
include $(YCODE_SDK)/ycode-plugin.make
include $(GNUSTEP_MAKEFILES)/bundle.make
