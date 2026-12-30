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

.PHONY: all test format format-check lint clean install uninstall

all: $(BUILD)/gpd-hotkeysd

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
test: $(BUILD)/test_logic $(BUILD)/gpd-hotkeysd
	$(BUILD)/test_logic
	tests/tests.sh $(BUILD)/gpd-hotkeysd

$(BUILD)/test_logic: tests/test_logic.c src/logic.c $(HEADERS) | $(BUILD)
	$(CC) $(CPPFLAGS) $(CFLAGS) -g -fno-pie -no-pie $(SAN) $(LDFLAGS) -o $@ \
		tests/test_logic.c src/logic.c -lm

format:
	clang-format -i $(SOURCES)

format-check:
	clang-format --dry-run -Werror $(SOURCES)

lint:
	clang-tidy --quiet $(filter %.c,$(SOURCES)) -- $(CPPFLAGS) -std=c11 -Iinclude

install: all
	install -Dm755 $(BUILD)/gpd-hotkeysd $(DESTDIR)$(PREFIX)/bin/gpd-hotkeysd
	install -Dm644 data/gpd-hotkeysd.service \
		$(DESTDIR)$(PREFIX)/lib/systemd/system/gpd-hotkeysd.service
	install -Dm644 data/gpd-hotkeysd.conf $(DESTDIR)$(SYSCONFDIR)/gpd-hotkeysd.conf
	install -Dm644 data/90-gpd-hotkeys.rules \
		$(DESTDIR)$(PREFIX)/lib/udev/rules.d/90-gpd-hotkeys.rules

uninstall:
	rm -f $(DESTDIR)$(PREFIX)/bin/gpd-hotkeysd
	rm -f $(DESTDIR)$(PREFIX)/lib/systemd/system/gpd-hotkeysd.service
	rm -f $(DESTDIR)$(SYSCONFDIR)/gpd-hotkeysd.conf
	rm -f $(DESTDIR)$(PREFIX)/lib/udev/rules.d/90-gpd-hotkeys.rules

clean:
	rm -rf $(BUILD)
