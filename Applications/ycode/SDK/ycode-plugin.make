# Include after common.make and before bundle.make.
# Set YCODE_SDK_HEADERS for a staged/nonstandard header installation.
ifneq ($(strip $(YCODE_SDK_HEADERS)),)
ADDITIONAL_INCLUDE_DIRS += -I"$(YCODE_SDK_HEADERS)"
endif

# Resolve host classes when the bundle is loaded, never compile copies of them.
ifeq ($(GNUSTEP_TARGET_OS),darwin)
ADDITIONAL_LDFLAGS += -Wl,-undefined,dynamic_lookup
endif

# Windows editor bundles need an import library matching the host executable.
# Foundation-only language/debugger providers have no host class references.
ifneq ($(filter mingw% cygwin%,$(GNUSTEP_TARGET_OS)),)
ifeq ($(YCODE_USES_HOST_CLASSES),yes)
ifeq ($(strip $(YCODE_HOST_LIBS)),)
$(error Set YCODE_HOST_LIBS to the matching Ycode executable import library)
endif
endif
endif
ADDITIONAL_GUI_LIBS += $(YCODE_HOST_LIBS)
