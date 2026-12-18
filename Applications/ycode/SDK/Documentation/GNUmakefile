PACKAGE_NAME = YcodePluginSDK
ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make
DOCUMENT_NAME = YcodePluginSDK
YcodePluginSDK_AGSDOC_FILES = YcodePluginSDK.gsdoc $(addprefix ../../,$(shell cat ../public-headers.list))
YcodePluginSDK_AGSDOC_FLAGS = -MakeFrames NO -DocumentInstanceVariables NO -HeaderDirectory ../.. -SourceDirectory ../.. -IndexFile YcodePluginSDK -Up YcodePluginSDK
include $(GNUSTEP_MAKEFILES)/documentation.make
