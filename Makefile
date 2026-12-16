# Plattypus: Tactical Espionage Action (NES - NROM-256)
GAME ?= plattypus
CA65 ?= ca65
LD65 ?= ld65
RETROARCH ?= retroarch
NES_CORE ?= /usr/lib/libretro/mesen_libretro.so

SRC := $(wildcard src/*.s src/*.inc)
GEN := gen/chr.bin gen/data.inc gen/sound.inc

$(GAME).nes: game.o nrom.cfg
	$(LD65) -C nrom.cfg -o $@ game.o -m game.map -Ln $(GAME).lbl --dbgfile game.dbg
	@python3 usage.py game.map || (rm -f $@; exit 1)

game.o: $(SRC) $(GEN)
	$(CA65) -g -I src -I . src/main.s -o $@

$(GEN) &: make_assets.py tools/nesgfx.py $(wildcard levels/*.txt)
	python3 make_assets.py

tests/node_modules: tests/package.json
	cd tests && npm install
	@touch $@

test: $(GAME).nes tests/node_modules
	cd tests && node game_test.mjs ../$(GAME).nes

shots: $(GAME).nes tests/node_modules
	cd tests && mkdir -p shots && node game_test.mjs ../$(GAME).nes shots

run: $(GAME).nes
	$(RETROARCH) -L $(NES_CORE) $<

clean:
	rm -rf game.o game.map game.dbg $(GAME).nes $(GAME).lbl gen tests/shots

.PHONY: test shots run clean
