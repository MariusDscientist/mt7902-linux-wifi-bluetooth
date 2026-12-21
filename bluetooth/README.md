# Bluetooth del MT7902

## Por qué no funciona de fábrica

El Bluetooth del MT7902 es un dispositivo USB interno:

```
$ lsusb | grep 13d3
Bus 001 Device 004: ID 13d3:3579 IMC Networks Wireless_Device
```

Para que funcione tienen que coincidir tres piezas. En el kernel
`7.0.0-44-generic` de Ubuntu dos ya están y falta una:

| Pieza | Estado | Cómo se comprobó |
| --- | --- | --- |
| `btmtk` sabe cargar el firmware del MT7902 | Está | `case 0x7902:` en `btmtk.c`; en el binario, `cmp $0x7902,%eax` |
| Firmware `BT_RAM_CODE_MT7902_1_1_hdr.bin` | Está, si ya se instaló el wifi | `ls /lib/firmware/mediatek/` |
| `btusb` reconoce `13d3:3579` como MediaTek | **Falta** | El ID no aparece en `btusb.ko` |

`btusb` atiende cualquier Bluetooth USB, pero decide *cómo* tratarlo con una
tabla de IDs conocidos (`quirks_table`). Como `13d3:3579` no está, lo toma por
un adaptador genérico: crea `hci0`, pero nunca llama a `btmtk` para cargarle
el firmware. El chip sin firmware no responde:

```
Bluetooth: hci0: Opcode 0x0c03 failed: -110
```

```
$ hciconfig -a
hci0:	Type: Primary  Bus: USB
	BD Address: 00:00:00:00:00:00  ACL MTU: 0:0  SCO MTU: 0:0
	DOWN
```

`0x0c03` es el comando *HCI Reset*, el primero que se envía; `-110` es tiempo
de espera agotado. La dirección en ceros es la señal de que el firmware no
cargó.

## La solución

Una entrada en la tabla, y nada más ([mt7902-btusb.patch](mt7902-btusb.patch)):

```c
	/* MediaTek MT7902 Bluetooth devices */
	{ USB_DEVICE(0x13d3, 0x3579), .driver_info = BTUSB_MEDIATEK |
						     BTUSB_WIDEBAND_SPEECH },
```

Es el parche de MediaTek *"Bluetooth: btusb: Add new VID/PID 13d3/3579 for
MT7902"*, aceptado en `bluetooth-next`. Mientras no llegue al kernel de
Ubuntu, se compila aparte solo `btusb.ko` y se instala con DKMS:

- La fuente es el `btusb.c` **del mismo kernel de Ubuntu** (etiqueta
  `Ubuntu-7.0.0-44.44`), no el de kernel.org, para que encaje con el resto de
  módulos Bluetooth que ya están cargados.
- `btmtk`, `btintel`, `btbcm` y `btrtl` siguen siendo los del kernel.
- El módulo va a `/lib/modules/<kernel>/updates/dkms/`, que tiene prioridad
  sobre el original. El original no se toca.

## Instalar

Requisito: el wifi ya instalado (deja el firmware), o el archivo
`BT_RAM_CODE_MT7902_1_1_hdr.bin` copiado a `/lib/firmware/mediatek/`.

```sh
sudo ./instalar.sh
```

| Paso | Qué hace |
| --- | --- |
| 1 | Copia la fuente a `/usr/src/btusb-mt7902-1.0/` |
| 2 | `dkms add`, `build` e `install` para el kernel en uso |
| 3 | Detiene el servicio y recarga `btusb` (`modprobe -r`, `modprobe`) |
| 4 | `systemctl enable --now bluetooth` y `rfkill unblock bluetooth` |
| 5 | Comprueba que `hci0` tenga una dirección válida |

No hace falta reiniciar.

Si `sudo` no puede pedir la contraseña (por ejemplo, lanzado desde un
programa sin terminal), `pkexec "$PWD/instalar.sh"` la pide en una ventana.

## Comprobar

```sh
modinfo -n btusb          # .../updates/dkms/btusb.ko.zst
hciconfig -a              # BD Address distinta de ceros, UP RUNNING
bluetoothctl show         # Powered: yes
sudo dmesg | grep -i "bluetooth: hci0"
```

Con el firmware cargado, el kernel dice algo así:

```
Bluetooth: hci0: Device setup in 2749692 usecs
Bluetooth: hci0: AOSP extensions version v0.96
```

Estos avisos son normales en este chip y no impiden que funcione:

```
Bluetooth: hci0: HCI Enhanced Setup Synchronous Connection command is advertised, but not supported.
Bluetooth: hci0: Failed to read MSFT supported features (-56)
Bluetooth: hci0: AOSP quality report is not supported
```

## Limitación: audio con wifi de 2,4 GHz

El wifi y el Bluetooth comparten una sola antena. Con el wifi en 2,4 GHz,
reproducir audio por Bluetooth lo deja casi sin servicio; con el wifi en
5 GHz conviven bien. Detalle y mediciones en
[../docs/problemas.md](../docs/problemas.md#audio-bluetooth-y-wifi-de-24-ghz).

## Desinstalar

```sh
sudo ./desinstalar.sh
```

Quita el módulo de DKMS y recarga el `btusb` del kernel. El servicio
`bluetooth` queda habilitado.

## Otros kernels

- **Otro `7.0.x`:** DKMS recompila solo. Si la compilación falla porque
  Ubuntu cambió algo interno, `./traer-fuente.sh` baja el `btusb.c` de ese
  kernel, le aplica el parche y prueba que compile; después se repite
  `sudo ./instalar.sh`.
- **`7.1` o posterior:** `dkms.conf` no compila ahí
  (`BUILD_EXCLUSIVE_KERNEL="^7\.0\."`), porque el parche ya debería venir en
  el kernel. Si el Bluetooth funciona sin este paquete, desinstalarlo.
- **Un kernel anterior al 7.0:** además de `btusb.c` haría falta el
  `case 0x7902` en `btmtk`, que este paquete no incluye.

## Otros módulos MT7902

MediaTek envió entradas iguales para `13d3:3580`, `13d3:3594` y `13d3:3596`.
Este paquete solo añade `13d3:3579`, el único que se pudo probar. Para otro
ID, la entrada es la misma cambiando el número.
