# MediaTek MT7902 on Linux: Wi-Fi and Bluetooth

**Español (full guide):** [README.md](README.md)

How to get both Wi-Fi and Bluetooth working on a laptop with the **MediaTek
MT7902** card (AzureWave module) on Ubuntu, when a fresh install sees neither.

Tested on an **ASUS Vivobook Go E1504FA**, **Ubuntu 24.04.4**, kernel
**7.0.0-44-generic** (HWE). It should apply to other machines with the same
card; `./diagnostico.sh` tells you whether yours is one.

The detailed documentation and the script messages are in Spanish. This page
has everything needed to follow the fix.

## The problem

The MT7902 is a combo chip: Wi-Fi over PCI, Bluetooth over USB. They fail for
two different reasons and need two different fixes.

| | Wi-Fi | Bluetooth |
| --- | --- | --- |
| Shows up as | PCI `14c3:7902` | USB `13d3:3579` |
| Symptom | No wireless interface, no networks | Bluetooth will not turn on or finds nothing |
| Cause | The in-kernel `mt7921e` driver does not list `14c3:7902`, and the firmware is not in `linux-firmware` | The in-kernel `btusb` driver does not list `13d3:3579`, so it never loads the firmware |
| Fix | Out-of-tree `mt76` driver from [morrownr/mt76](https://github.com/morrownr/mt76), which also installs the firmware | Ubuntu's own `btusb` plus one table entry, installed through DKMS |

Order matters: **Wi-Fi first**. Its installer copies to
`/lib/firmware/mediatek/` the firmware that Bluetooth needs afterwards.

### How to recognise the Bluetooth failure

```
$ hciconfig -a
hci0:	Type: Primary  Bus: USB
	BD Address: 00:00:00:00:00:00  ACL MTU: 0:0  SCO MTU: 0:0
	DOWN

$ sudo dmesg | grep -i bluetooth
Bluetooth: hci0: Opcode 0x0c03 failed: -110
```

`btusb` treats the adapter as a generic one and never hands it to `btmtk`, so
no firmware is loaded and the chip does not answer the first HCI command.

On Ubuntu's 7.0 kernel `btmtk` already supports the MT7902 (`case 0x7902`);
the only missing piece is the USB ID in `btusb`. The whole fix is
[bluetooth/mt7902-btusb.patch](bluetooth/mt7902-btusb.patch):

```c
	/* MediaTek MT7902 Bluetooth devices */
	{ USB_DEVICE(0x13d3, 0x3579), .driver_info = BTUSB_MEDIATEK |
						     BTUSB_WIDEBAND_SPEECH },
```

It is MediaTek's own patch, *"Bluetooth: btusb: Add new VID/PID 13d3/3579 for
MT7902"*, already accepted in `bluetooth-next`.

## Before you start

1. **Internet without Wi-Fi.** USB tethering from a phone works out of the
   box on Ubuntu. A USB network adapter also works.
2. **Packages:**

   ```sh
   sudo apt update
   sudo apt install git dkms build-essential iw bluez linux-headers-$(uname -r)
   ```

3. **This repository:**

   ```sh
   git clone https://github.com/MariusDscientist/mt7902-linux-wifi-bluetooth.git
   cd mt7902-linux-wifi-bluetooth
   ```

## Steps

```sh
./diagnostico.sh                 # 0. read-only check; [FALTA] marks what is missing
./wifi/instalar.sh               # 1. Wi-Fi: downloads morrownr/mt76 and runs its installer
                                 # 2. reboot when the installer asks, connect to your network
sudo ./bluetooth/instalar.sh     # 3. Bluetooth: builds, installs via DKMS, reloads btusb
./diagnostico.sh                 # 4. both sections must end with "funcionando" (working)
```

Notes:

- `wifi/instalar.sh` runs **without** `sudo`; it asks for it when installing.
  It pins the `morrownr/mt76` commit that was tested here; `--ultima` uses the
  latest one instead.
- `bluetooth/instalar.sh` needs no reboot. It must end with
  `Listo: el adaptador responde con la dirección XX:XX:XX:XX:XX:XX`
  ("Done: the adapter answers with address ...").
- These kernel messages are normal on this chip once it works:
  `HCI Enhanced Setup Synchronous Connection command is advertised, but not supported`,
  `Failed to read MSFT supported features (-56)`.

## Known limitation: Bluetooth audio with 2.4 GHz Wi-Fi

This card has a **single antenna** shared by Wi-Fi and Bluetooth. With Wi-Fi
on a **5 GHz** network both work together fine. With Wi-Fi on **2.4 GHz**,
playing Bluetooth audio leaves the Wi-Fi almost unusable:

| While Bluetooth audio is playing | Wi-Fi on 2.4 GHz | Wi-Fi on 5 GHz |
| --- | --- | --- |
| Download | 0.7 to 2.5 Mbit/s | 44 to 50 Mbit/s |
| Packet loss to the router | 0 to 27 % | 0 % |
| Associating with the network | Fails while audio plays | Normal |

**Fix: connect Wi-Fi to a 5 GHz network.** Bluetooth only uses the 2.4 GHz
band, so they stop competing. Without 5 GHz, the options are a USB Bluetooth
adapter (it has its own antenna) or wired audio. Turning Wi-Fi power save off
did not help. Measurements and details (in Spanish):
[docs/problemas.md](docs/problemas.md#audio-bluetooth-y-wifi-de-24-ghz).

Light Bluetooth use (a paired phone, a file transfer) did work on 2.4 GHz.

## Which kernels

| Kernel | Wi-Fi (`mt76`) | Bluetooth (this package) |
| --- | --- | --- |
| Ubuntu `7.0.x` | Works | Works. Tested on `7.0.0-44`; also builds on `7.0.0-43` |
| `7.1` or newer | Supported by `mt76` up to `7.x` | Not built: the patch should already be in the kernel |
| Older than `7.0` | `mt76` supports `6.12`+ | Not enough: those kernels also lack MT7902 support in `btmtk` |

DKMS rebuilds both drivers automatically when a new kernel is installed. If a
`7.0.x` update breaks the Bluetooth build, `bluetooth/traer-fuente.sh`
downloads `btusb.c` for that kernel, applies the patch and test-builds it.

Other MT7902 modules use USB IDs `13d3:3580`, `13d3:3594` and `13d3:3596`.
This package only adds `13d3:3579`, the one that could be tested; for another
ID, add the same entry with that number.

## Undo

```sh
sudo ./bluetooth/desinstalar.sh               # Bluetooth
cd ~/src/mt76 && sudo ./uninstall-driver.sh   # Wi-Fi
```

Nothing from the original kernel is deleted or overwritten: the new modules
go to `updates/dkms/`, which takes precedence.

## What was and was not tested

- **Bluetooth:** everything under `bluetooth/` was run on this machine on
  2026-12-20: install, firmware load, device scan. Then with real devices:
  pairing a phone, receiving a 3.4 MB photo (intact) and A2DP audio to a
  speaker.
- **Not tested:** Bluetooth microphone, Bluetooth mouse or keyboard,
  suspend/resume, and Bluetooth coming up by itself after a reboot.
- **Wi-Fi:** the driver was installed on 2026-11-12 with the `morrownr/mt76`
  installer and is still in use. For `wifi/instalar.sh` only the download was
  tested; its last step is that same installer.
- **Secure Boot:** it is off on this machine, so those instructions
  ([docs/problemas.md](docs/problemas.md)) are untested.

## Status in Ubuntu

The Bluetooth failure has been reported to Ubuntu since June 2026 as
[bug #2157012](https://bugs.launchpad.net/bugs/2157012) and is still open. The
upstream fix is Linux commit `51c4173b89fe`, included since 7.1. Once Ubuntu
picks it up for its 7.0 kernel, the `bluetooth/` package is no longer needed.

## How this was made

The diagnosis, the scripts and this guide were made with the help of an AI
(Claude Code, by Anthropic) and verified on the real machine. Every fact comes
from a command run on this laptop or from the kernel source, and *What was and
was not tested* says where that verification ends.

## Author

Jhon Mario Cano Torres — [@MariusDscientist](https://github.com/MariusDscientist)

## Credits and licence

- Wi-Fi driver: [morrownr/mt76](https://github.com/morrownr/mt76).
- Bluetooth patch: Sean Wang (MediaTek), accepted in `bluetooth-next`.
- `bluetooth/btusb.c` and its headers come from Ubuntu's Linux kernel (tag
  `Ubuntu-7.0.0-44.44`), GPL-2.0-or-later. The rest of the repository is under
  the same licence: see [LICENSE](LICENSE).
