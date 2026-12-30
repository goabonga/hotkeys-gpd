# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Chris <goabonga@pm.me>

CC      ?= cc
PKG_CONFIG ?= pkg-config
CFLAGS  ?= -O2
# Pass WERROR= to build with warnings only (what a package build does).
WERROR  ?= -Werror
CFLAGS  += -std=c11 -Wall -Wextra -Wpedantic $(WERROR) -Iinclude
PREFIX  ?= /usr/local
SYSCONFDIR ?= /etc
SANITIZE ?= address,undefined
SOURCES := $(wildcard src/*.c include/*.h tests/*.c)
HEADERS := $(wildcard include/*.h)
BUILD   := build

CPPFLAGS += -D_GNU_SOURCE $(shell $(PKG_CONFIG) --cflags libevdev alsa)
LDLIBS  += $(shell $(PKG_CONFIG) --libs libevdev alsa) -lm
OBJS    := $(BUILD)/gpd-hotkeysd.o $(BUILD)/logic.o
SAN     := $(if $(SANITIZE),-fsanitize=$(SANITIZE) -fno-sanitize-recover=all)

.PHONY: all help test format format-check lint clean install uninstall

all: $(BUILD)/gpd-hotkeysd ## Build gpd-hotkeysd (default target).

$(BUILD)/gpd-hotkeysd: $(OBJS)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $^ $(LDLIBS)

$(BUILD)/%.o: src/%.c $(HEADERS) | $(BUILD)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c -o $@ $<

$(BUILD):
	mkdir -p $@

# Unit tests, built with the address and undefined behaviour sanitizers,
# then the daemon tests on a fake backlight.
# -fno-pie -no-pie: on linux-hardened a PIE lands inside the ASan shadow
# range. Disable the sanitizers with `make test SANITIZE=` where the
# platform rejects them.
test: $(BUILD)/test_logic $(BUILD)/gpd-hotkeysd ## Build and run the unit and daemon tests.
	$(BUILD)/test_logic
	tests/tests.sh $(BUILD)/gpd-hotkeysd

$(BUILD)/test_logic: tests/test_logic.c src/logic.c $(HEADERS) | $(BUILD)
	$(CC) $(CPPFLAGS) $(CFLAGS) -g -fno-pie -no-pie $(SAN) $(LDFLAGS) -o $@ \
		tests/test_logic.c src/logic.c -lm

format: ## Format the sources with clang-format.
	clang-format -i $(SOURCES)

format-check: ## Check the formatting without modifying files.
	clang-format --dry-run -Werror $(SOURCES)

lint: ## Analyse the sources with clang-tidy.
	clang-tidy --quiet $(filter %.c,$(SOURCES)) -- $(CPPFLAGS) -std=c11 -Iinclude

install: all ## Install under PREFIX, honouring DESTDIR.
	install -Dm755 $(BUILD)/gpd-hotkeysd $(DESTDIR)$(PREFIX)/bin/gpd-hotkeysd
	install -Dm644 data/gpd-hotkeysd.service \
		$(DESTDIR)$(PREFIX)/lib/systemd/system/gpd-hotkeysd.service
	install -Dm644 data/gpd-hotkeysd.conf $(DESTDIR)$(SYSCONFDIR)/gpd-hotkeysd.conf
	install -Dm644 data/90-gpd-hotkeys.rules \
		$(DESTDIR)$(PREFIX)/lib/udev/rules.d/90-gpd-hotkeys.rules

uninstall: ## Remove the files installed under PREFIX.
	rm -f $(DESTDIR)$(PREFIX)/bin/gpd-hotkeysd
	rm -f $(DESTDIR)$(PREFIX)/lib/systemd/system/gpd-hotkeysd.service
	rm -f $(DESTDIR)$(SYSCONFDIR)/gpd-hotkeysd.conf
	rm -f $(DESTDIR)$(PREFIX)/lib/udev/rules.d/90-gpd-hotkeys.rules

clean: ## Remove build artifacts.
	rm -rf $(BUILD)

help: ## Show the targets and the build options.
	@printf 'Usage: make [target] [VARIABLE=value ...]\n\nTargets:\n'
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_-]+:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@printf '\nOptions:\n'
	@printf '  %-16s %s\n' \
		'CC' 'C compiler (default: cc).' \
		'CFLAGS' 'C compiler flags (default: -O2 plus the required C11 flags).' \
		'CPPFLAGS' 'Preprocessor flags; the libevdev and ALSA flags are added.' \
		'LDFLAGS' 'Linker flags.' \
		'LDLIBS' 'Libraries; the libevdev and ALSA libraries are added.' \
		'WERROR' 'Flag turning warnings into errors (default: -Werror; empty keeps them warnings).' \
		'PKG_CONFIG' 'pkg-config executable (default: pkg-config).' \
		'PREFIX' 'Installation prefix (default: /usr/local).' \
		'SYSCONFDIR' 'Directory of the example configuration (default: /etc).' \
		'DESTDIR' 'Installation staging directory.' \
		'SANITIZE' 'Test sanitizers (default: address,undefined; empty disables them).'
