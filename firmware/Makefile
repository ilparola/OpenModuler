# OpenModuler firmware (Daisy Seed3)
#   make                    compila per la PCB
#   make OM_BENCH=1         modalita' BANCO: solo Daisy sulla breadboard, senza PCB
#   make program-boot       UNA VOLTA: installa il bootloader Daisy (Daisy in DFU: tieni BOOT, premi RESET)
#   make flash              carica il firmware via USB senza toccare i tasti
#   make test               test della logica sul Mac (footswitch, bypass, encoder, UI)
#   make test-fx            prova i moduli effetto sul Mac (stabilita', comportamento, costo)
#   make screens            disegna tutte le schermate sul Mac in build/screens/*.png
TARGET = openmoduler

CPP_SOURCES = src/main.cpp src/display/gc9a01.cpp src/gfx/gfx.cpp src/gfx/fonts.cpp src/ui/ui.cpp src/ui/ui_draw.cpp \
              src/fx/registry.cpp src/fx/dsp.cpp src/fx/chain.cpp $(wildcard src/fx/modules/*.cpp) \
              src/link/link.cpp src/store/setlist_store.cpp

# Il programma gira dalla RAM (480 KB) caricato dal bootloader Daisy, che lo tiene nella flash QSPI.
# La flash interna (128 KB) ospita solo il bootloader: `make program-boot`, una volta sola.
APP_TYPE = BOOT_SRAM
LDSCRIPT = ld/openmoduler_sram.lds

LIBDAISY_DIR = lib/libDaisy
DAISYSP_DIR  = lib/DaisySP
GCC_PATH    ?= $(abspath ../tools/arm-gcc/bin)

OM_BENCH ?= 0
C_DEFS   += -DOM_BENCH=$(OM_BENCH)
C_INCLUDES += -Isrc -I$(LIBDAISY_DIR)/Middlewares/Patched/ST/STM32_USB_Device_Library/Class/CDC/Inc
CPP_STANDARD = -std=gnu++17

SYSTEM_FILES_DIR = $(LIBDAISY_DIR)/core
include $(SYSTEM_FILES_DIR)/Makefile

.PHONY: test test-fx libs
libs:
	$(MAKE) -C $(LIBDAISY_DIR) GCC_PATH=$(GCC_PATH)
	$(MAKE) -C $(DAISYSP_DIR) GCC_PATH=$(GCC_PATH)

HOST_FX  = src/fx/registry.cpp src/fx/dsp.cpp src/fx/chain.cpp $(wildcard src/fx/modules/*.cpp)
HOST_GFX = src/gfx/gfx.cpp src/gfx/fonts.cpp src/ui/ui.cpp src/ui/ui_draw.cpp $(HOST_FX)

test:
	@mkdir -p build/test
	clang++ -std=c++17 -Wall -Wextra -Werror -Isrc test/test_logic.cpp src/ui/ui.cpp $(HOST_FX) -o build/test/test_logic
	./build/test/test_logic
	clang++ -std=c++17 -Wall -Wextra -Werror -Isrc test/test_link.cpp src/link/link.cpp src/store/setlist_store.cpp src/ui/ui.cpp $(HOST_FX) -o build/test/test_link
	./build/test/test_link

# prova i moduli effetto sul Mac
test-fx:
	@mkdir -p build/test
	clang++ -std=c++17 -O2 -Wall -Wextra -Werror -Isrc test/test_fx.cpp $(HOST_FX) -o build/test/test_fx
	./build/test/test_fx

# disegna le schermate sul Mac in build/screens/*.png
screens:
	@mkdir -p build/test build/screens
	clang++ -std=c++17 -O2 -Wall -Wextra -Isrc test/render_screens.cpp $(HOST_GFX) -lz -o build/test/render_screens
	./build/test/render_screens

# Aggiorna il firmware senza tasti: il firmware riceve OM:DFU sulla seriale e riparte nel
# bootloader Daisy, che aspetta senza limite di tempo. Poi carica il firmware UNA volta.
# Firmware vecchio (senza il comando) o che non parte: stacca e riattacca l'alimentazione,
# il bootloader ascolta per 2,5 s a ogni accensione e `make flash` lo aspetta.
flash: all
	@python3 tools/dfu_request.py
	@echo "In attesa del bootloader Daisy (fino a 3 minuti)..."
	@for i in $$(seq 1 1800); do dfu-util -l 2>/dev/null | grep -q 0x90040000 && break; sleep 0.1; done
	@sleep 0.5
	@$(MAKE) --no-print-directory program-dfu 2>&1 | tr '\r' '\n' | grep -E "Download done|Erase done|No DFU|not writeable"; true
.PHONY: flash
