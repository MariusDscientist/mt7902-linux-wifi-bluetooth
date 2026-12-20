# Cómo se encontró la causa

El recorrido que llevó del síntoma ("no hay Bluetooth") al arreglo, con los
comandos y las salidas reales de este equipo. Sirve para repetir el
diagnóstico en otro equipo o con otro chip.

Todo es de solo lectura; solo `dmesg` puede pedir `sudo`.

## 1. Qué hardware hay

```
$ lspci -nnk | grep -iA3 network
02:00.0 Network controller [0280]: MEDIATEK Corp. Device [14c3:7902]
	Subsystem: AzureWave Device [1a3b:5520]
	Kernel driver in use: mt7921e_git
	Kernel modules: mt7921e_git
```

```
$ lsusb
Bus 001 Device 004: ID 13d3:3579 IMC Networks Wireless_Device
```

`14c3:7902` identifica el chip: MediaTek MT7902. Estas tarjetas combinadas
llevan el wifi por PCI y el Bluetooth por USB, así que el Bluetooth hay que
buscarlo en `lsusb`. `lsusb -v -d 13d3:3579` lo confirma: fabricante
`MediaTek Inc.`, interfaces de clase `224 Wireless`.

## 2. Si está bloqueado

```
$ rfkill list
0: hci0: Bluetooth
	Soft blocked: no
	Hard blocked: no
2: asus-bluetooth: Bluetooth
	Soft blocked: no
	Hard blocked: no
```

No hay bloqueo, y existe `hci0`: algún driver tomó el dispositivo. El
problema está más adelante.

## 3. Qué dice el adaptador

```
$ hciconfig -a
hci0:	Type: Primary  Bus: USB
	BD Address: 00:00:00:00:00:00  ACL MTU: 0:0  SCO MTU: 0:0
	DOWN
	TX bytes:3 acl:0 sco:0 commands:1 errors:0
```

Dirección en ceros y `DOWN`. Se envió un solo comando y no hubo respuesta
(`RX bytes:0`).

## 4. Qué dice el kernel

```
$ journalctl -k -b | grep -i bluetooth
Bluetooth: hci0: Opcode 0x0c03 failed: -110
```

`0x0c03` es *HCI Reset*; `-110` es `ETIMEDOUT`. El chip no contesta ni al
primer comando. En los chips MediaTek eso pasa cuando no se les cargó el
firmware: sin él no hablan HCI.

Lo que **no** aparece también informa: no hay ninguna línea de `btmtk`
cargando firmware. El driver ni lo intentó.

## 5. Qué módulos hay cargados

```
$ lsmod | grep -E "^bt|bluetooth"
btusb                  77824  0
btmtk                  40960  1 btusb
bluetooth            1093632  6 btrtl,btmtk,btintel,btbcm,btusb
```

`btusb` y `btmtk` están cargados. Si `btmtk` está y no cargó firmware, es que
`btusb` no le pasó el dispositivo.

## 6. Si está el firmware

```
$ ls /lib/firmware/mediatek/ | grep 7902
BT_RAM_CODE_MT7902_1_1_hdr.bin
WIFI_MT7902_patch_mcu_1_1_hdr.bin
WIFI_RAM_CODE_MT7902_1.bin
```

Está (lo copió el instalador del wifi). No es falta de firmware.

## 7. Si los drivers conocen el chip

`btusb` decide cómo tratar cada adaptador con una tabla de IDs USB. Se puede
mirar en el binario si un ID está, sin tener la fuente: en la tabla el ID se
guarda como dos números de 16 bits seguidos, vendedor y producto.

```sh
zstd -d /lib/modules/$(uname -r)/kernel/drivers/bluetooth/btusb.ko.zst -o /tmp/btusb.ko
python3 - <<'EOF'
import struct
d = open('/tmp/btusb.ko', 'rb').read()
for pid in (0x3579, 0x3578, 0x3568):
    print(hex(pid), d.count(struct.pack('<HH', 0x13d3, pid)))
EOF
```

```
0x3579 0      <- el nuestro: no está
0x3578 1      <- otros MediaTek del mismo fabricante: sí están
0x3568 1
```

Y `btmtk`, ¿tiene el caso del MT7902?

```
$ objdump -d /tmp/btmtk.ko | grep 0x7902
    2e17:	3d 02 79 00 00       	cmp    $0x7902,%eax
```

Sí. **Conclusión: lo único que falta es el ID `13d3:3579` en `btusb`.**

## 8. Confirmar con la fuente y buscar el parche

La fuente del kernel de Ubuntu lo confirma (`btmtk.c` tiene `case 0x7902:`,
`btusb.c` no tiene `0x3579`). La etiqueta de la fuente sale de:

```
$ cat /proc/version_signature
Ubuntu 7.0.0-44.44~24.04.1-generic 7.0.14
```

Buscando `btusb 13d3:3579 MT7902` aparece el parche de MediaTek, enviado en
febrero de 2026 y aceptado en `bluetooth-next`:

- [PATCH v2 3/8] Bluetooth: btusb: Add new VID/PID 13d3/3579 for MT7902 —
  <https://lists.infradead.org/pipermail/linux-mediatek/2026-February/103959.html>
- Bluetooth: btmtk: add MT7902 MCU support (el que Ubuntu ya trae) —
  <https://lkml.iu.edu/2604.2/05253.html>

## 9. Después del arreglo

```
$ hciconfig -a
hci0:	Type: Primary  Bus: USB
	BD Address: 10:68:38:XX:XX:XX  ACL MTU: 1021:6  SCO MTU: 240:8
	UP RUNNING
```

```
Bluetooth: hci0: Device setup in 2749692 usecs
Bluetooth: hci0: AOSP extensions version v0.96
```

## El mismo método para el wifi

| Pregunta | Comando | Aquí |
| --- | --- | --- |
| ¿Qué chip es? | `lspci -nnk \| grep -iA3 network` | `14c3:7902` |
| ¿Lo tomó algún driver? | línea `Kernel driver in use` | Sin el driver nuevo, ninguna |
| ¿El driver del kernel lo conoce? | `modinfo <módulo> \| grep -i <id>` | `mt7921e` no tiene `v000014C3d00007902` |
| ¿Está el firmware? | `ls /lib/firmware/mediatek/` | No venía en `linux-firmware` |

## Qué se descartó

- **Bloqueo por `rfkill` o por tecla de función:** no había.
- **Falta de firmware:** el archivo estaba.
- **Cambiar de kernel:** ninguno de los instalados sirve. La misma prueba del
  paso 7 en cada uno:

  | Kernel | `btusb` conoce `13d3:3579` | `btmtk` tiene el caso `0x7902` |
  | --- | --- | --- |
  | `6.14.0-37` | no | no |
  | `6.17.0-19` | no | no |
  | `7.0.0-43` | no | sí |
  | `7.0.0-44` | no | sí |

- **Añadir el ID sin compilar**, escribiendo en
  `/sys/bus/usb/drivers/btusb/new_id`: se descartó leyendo cómo funciona, sin
  probarlo. Ese mecanismo copia las marcas de un dispositivo de la tabla
  pública del driver, y `btusb` guarda las marcas `BTUSB_MEDIATEK` en una
  tabla interna (`quirks_table`), así que el dispositivo quedaría igual de
  genérico. Además habría que repetirlo en cada arranque.
