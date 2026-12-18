ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make
# Override YCODE_SDK when using a staged SDK or a custom installation.
YCODE_SDK ?= $(firstword $(wildcard $(GNUSTEP_USER_LIBRARY)/Ycode/SDK $(GNUSTEP_LOCAL_LIBRARY)/Ycode/SDK $(GNUSTEP_SYSTEM_LIBRARY)/Ycode/SDK))
ifeq ($(strip $(YCODE_SDK)),)
 $(error Install the Ycode SDK or set YCODE_SDK to its directory)
endif
BUNDLE_NAME = SDKEditor
SDKEditor_PRINCIPAL_CLASS = YCSDKNoteDocument
SDKEditor_OBJC_FILES = YCSDKNoteDocument.m
YCODE_USES_HOST_CLASSES = yes
SDKEditor_RESOURCE_FILES = Example.plist
include $(YCODE_SDK)/ycode-plugin.make
include $(GNUSTEP_MAKEFILES)/bundle.make
