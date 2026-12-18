ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make
# Override YCODE_SDK when using a staged SDK or a custom installation.
YCODE_SDK ?= $(firstword $(wildcard $(GNUSTEP_USER_LIBRARY)/Ycode/SDK $(GNUSTEP_LOCAL_LIBRARY)/Ycode/SDK $(GNUSTEP_SYSTEM_LIBRARY)/Ycode/SDK))
ifeq ($(strip $(YCODE_SDK)),)
 $(error Install the Ycode SDK or set YCODE_SDK to its directory)
endif
BUNDLE_NAME = SDKLanguage
SDKLanguage_PRINCIPAL_CLASS = YCSDKLanguageProvider
SDKLanguage_OBJC_FILES = YCSDKLanguageProvider.m
BUNDLE_EXTENSION = .ycode-language
SDKLanguage_RESOURCE_FILES = Language.plist
include $(YCODE_SDK)/ycode-plugin.make
include $(GNUSTEP_MAKEFILES)/bundle.make
