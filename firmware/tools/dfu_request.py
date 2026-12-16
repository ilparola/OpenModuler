#!/usr/bin/env python3
"""Chiede al firmware OpenModuler di riavviarsi nel bootloader Daisy (per `make flash`).

Scrive "OM:DFU" su ogni seriale USB trovata (macOS /dev/cu.usbmodem*, Linux /dev/ttyACM*).
Il firmware riconosce il comando, mette il rele' a riposo e riparte nel bootloader, che resta
in attesa del nuovo firmware senza limite di tempo. Nessuna libreria esterna.
"""
import glob
import os
import sys
import termios
import time

ports = sorted(glob.glob("/dev/cu.usbmodem*") + glob.glob("/dev/ttyACM*"))
sent = 0
for p in ports:
    try:
        fd = os.open(p, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
        a = termios.tcgetattr(fd)  # modo grezzo, altrimenti la seriale puo' non spedire niente
        a[0] = a[1] = a[3] = 0
        a[2] |= termios.CLOCAL | termios.CREAD
        termios.tcsetattr(fd, termios.TCSANOW, a)
        os.write(fd, b"\nOM:DFU\n")
        termios.tcdrain(fd)  # aspetta che il comando sia partito prima di chiudere
        time.sleep(0.3)
        os.close(fd)
        sent += 1
    except OSError as e:
        print(f"  {p}: {e.strerror}", file=sys.stderr)
print(f"Comando di aggiornamento inviato a {sent} seriale/i USB." if sent else
      "Nessuna seriale USB: se il Daisy e' gia' nel bootloader va bene lo stesso.")
