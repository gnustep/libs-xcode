# Public SDK installation follows the selected GNUstep domain and DESTDIR.
ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make

.DEFAULT_GOAL := all
PUBLIC_HEADERS = $(shell cat public-headers.list)
SDK_DIRECTORY = $(GNUSTEP_LIBRARY)/Ycode/SDK
SDK_DOCUMENTATION = $(GNUSTEP_DOC)/Ycode/SDK
EXAMPLES = Language Editor Debugger

.PHONY: all docs install uninstall clean
all:
	@echo "Ycode plugin SDK: make install, or make -C .. check-sdk to verify."

docs:
	$(MAKE) -C Documentation all

install: docs
	$(INSTALL) -d "$(GNUSTEP_HEADERS)/Ycode" "$(SDK_DIRECTORY)" "$(SDK_DOCUMENTATION)"
	$(INSTALL_DATA) $(addprefix ../,$(PUBLIC_HEADERS)) "$(GNUSTEP_HEADERS)/Ycode/"
	$(INSTALL_DATA) ycode-plugin.make "$(SDK_DIRECTORY)/"
	$(INSTALL_DATA) README.md public-headers.list ../COPYING "$(SDK_DIRECTORY)/"
	$(INSTALL_DATA) README.md "$(SDK_DOCUMENTATION)/"
	sed -e 's@(SDK/README.md)@(README.md)@g' -e 's@(YCodeLanguage.h)@(API/YCodeLanguage.html)@g' ../LANGUAGE_BUNDLES.md > "$(SDK_DOCUMENTATION)/LANGUAGE_BUNDLES.md"
	sed -e 's@(../SDK/README.md)@(README.md)@g' ../EditorBundles/README.md > "$(SDK_DOCUMENTATION)/EDITOR_BUNDLES.md"
	sed -e 's@(SDK/README.md)@(README.md)@g' -e 's@(YCodeDebuggerBackend.h)@(API/YCodeDebuggerBackend.html)@g' -e 's@\[\([^]]*\)\](DebuggerBundles/GDB)@\1 (in the source checkout)@g' -e 's@\[\([^]]*\)\](YCodeDebugger.h)@\1 (in the source checkout; not an SDK header)@g' ../DEBUGGER_BUNDLES.md > "$(SDK_DOCUMENTATION)/DEBUGGER_BUNDLES.md"
	chmod 644 "$(SDK_DOCUMENTATION)/LANGUAGE_BUNDLES.md" "$(SDK_DOCUMENTATION)/EDITOR_BUNDLES.md" "$(SDK_DOCUMENTATION)/DEBUGGER_BUNDLES.md"
	$(INSTALL) -d "$(SDK_DOCUMENTATION)/API"
	$(INSTALL_DATA) Documentation/YcodePluginSDK/*.html Documentation/YcodePluginSDK/*.css "$(SDK_DOCUMENTATION)/API/"
	@for example in $(EXAMPLES); do \
	  $(INSTALL) -d "$(SDK_DIRECTORY)/Examples/$$example"; \
	  $(INSTALL_DATA) "Examples/$$example/GNUmakefile" Examples/$$example/*.m Examples/$$example/*.plist "$(SDK_DIRECTORY)/Examples/$$example/" || exit 1; \
	done

uninstall:
	@for header in $(PUBLIC_HEADERS); do $(RM) "$(GNUSTEP_HEADERS)/Ycode/$$header"; done
	-rmdir "$(GNUSTEP_HEADERS)/Ycode"
	$(RM) -r "$(SDK_DIRECTORY)" "$(SDK_DOCUMENTATION)"

clean:
	$(MAKE) -C Documentation clean
