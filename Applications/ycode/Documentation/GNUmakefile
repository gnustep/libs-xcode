# Ycode manuals and API references, using GNUstep's autogsdoc pipeline.
PACKAGE_NAME = Ycode
ifeq ($(GNUSTEP_MAKEFILES),)
GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make

DOCUMENT_NAME = Ycode YcodeGDB YcodeBuildtool YcodeAppKitTemplate YcodeUIKitTemplate YcodeGSWebTemplate YcodeWebObjectsTemplate

Ycode_HEADER_DIRECTORY = ..
YcodeGDB_HEADER_DIRECTORY = ../DebuggerBundles/GDB
YcodeBuildtool_HEADER_DIRECTORY = ../EditorBundles/Buildtool
YcodeAppKitTemplate_HEADER_DIRECTORY = ../Resources/Templates/Application
YcodeUIKitTemplate_HEADER_DIRECTORY = ../Resources/Templates/UIKitApplication
YcodeGSWebTemplate_HEADER_DIRECTORY = ../Resources/Templates/GSWebApplication
YcodeWebObjectsTemplate_HEADER_DIRECTORY = ../Resources/Templates/WebObjectsApplication

# Separate projects keep the template AppController classes distinct from the IDE.
$(foreach project,$(DOCUMENT_NAME),$(eval $(project)_AGSDOC_FILES = \
  $(project).gsdoc $(wildcard $($(project)_HEADER_DIRECTORY)/*.h)))
$(foreach project,$(DOCUMENT_NAME),$(eval $(project)_AGSDOC_FLAGS = \
  -MakeFrames NO -DocumentInstanceVariables NO \
  -HeaderDirectory $($(project)_HEADER_DIRECTORY) \
  -SourceDirectory $($(project)_HEADER_DIRECTORY) \
  -IndexFile $(project) -Up $(project)))

include $(GNUSTEP_MAKEFILES)/documentation.make
