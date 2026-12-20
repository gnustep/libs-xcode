ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
include $(GNUSTEP_MAKEFILES)/common.make
BUNDLE_NAME = Model
Model_PRINCIPAL_CLASS = YCodeModelEditorDocument
Model_RESOURCE_FILES = Resources/GormUnknown.tiff Resources/GormFontManager.tiff Resources/GormFilesOwner.tiff Resources/GormFirstResponder.tiff Resources/GormSourceTag.tiff Resources/GormTargetTag.tiff Resources/COPYING.Gorm Resources/NOTICE.Gorm
Model_HEADER_FILES = YCModelViews.h
Model_OBJC_FILES = YCodeModelEditorDocument.m YCModelViews.m
Model_INCLUDE_DIRS = -I../.. -I../../../..
include $(GNUSTEP_MAKEFILES)/bundle.make
