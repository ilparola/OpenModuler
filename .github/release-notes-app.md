Desktop app to prepare setlists for the OpenModuler pedal and load them onto it over USB.

| System | Download |
|---|---|
| Windows 10 and 11 (64-bit) | `OpenModuler-Windows.zip` |
| macOS 11 or later (Apple silicon and Intel) | `OpenModuler-macOS.zip` |
| Linux x64 (GTK 3) | `OpenModuler-Linux.tar.gz` |

The connection to the pedal has been tested on macOS. On Windows and Linux it still needs testing: if something doesn't work, please [open an issue](https://github.com/ilparola/OpenModuler/issues).

### The app isn't signed

So the first time you open it, the system shows a warning.

- **macOS:** unzip the file and move *OpenModuler* to Applications. Double-click it: macOS says it can't verify the developer. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
- **Windows:** unzip the folder and open `openmoduler.exe`. If the SmartScreen window appears, click **More info → Run anyway**.
- **Linux:** extract the archive and run `OpenModuler/openmoduler`. To reach the pedal over USB your user must be in the `dialout` group: `sudo usermod -aG dialout $USER`, then log out and back in.
