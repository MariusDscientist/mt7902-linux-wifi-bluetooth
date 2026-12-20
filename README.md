# btusb-mt7902

Módulo `btusb` del kernel de Ubuntu con el ID USB `13d3:3579` añadido
(Bluetooth del MediaTek MT7902, módulo AzureWave), empaquetado para DKMS.

## Por qué hace falta

En el kernel `7.0.0-44-generic` de Ubuntu:

- `btmtk` ya sabe cargar el firmware del MT7902 (`case 0x7902`).
- El firmware `mediatek/BT_RAM_CODE_MT7902_1_1_hdr.bin` ya está en
  `/lib/firmware` (lo dejó el instalador del driver de wifi `mt76`).
- `btusb` **no** tiene el ID `13d3:3579` en su tabla, así que trata el
  adaptador como un Bluetooth genérico, no le carga firmware y queda sin
  dirección: `Bluetooth: hci0: Opcode 0x0c03 failed: -110`.

El cambio es el parche oficial de MediaTek
("Bluetooth: btusb: Add new VID/PID 13d3/3579 for MT7902"), ya aceptado en
bluetooth-next: una entrada en la tabla de dispositivos de `btusb.c`.

## Qué hay aquí

| Archivo | Qué es |
| --- | --- |
| `btusb.c` | Fuente de Ubuntu (etiqueta `Ubuntu-7.0.0-44.44`) más la entrada del MT7902 |
| `btintel.h`, `btbcm.h`, `btrtl.h`, `btmtk.h` | Cabeceras que `btusb.c` incluye, sin cambios |
| `Makefile`, `dkms.conf` | Compilación fuera del árbol y registro en DKMS |
| `instalar.sh`, `desinstalar.sh` | Instalar y volver atrás |

Solo se reemplaza `btusb.ko`. `btmtk`, `btintel`, `btbcm` y `btrtl` siguen
siendo los del kernel.

## Instalar

```sh
sudo ./instalar.sh
```

Copia la fuente a `/usr/src/btusb-mt7902-1.0`, la compila con DKMS, recarga
`btusb` y deja el servicio `bluetooth` encendido y habilitado al arranque.

## Desinstalar

```sh
sudo ./desinstalar.sh
```

## Actualizaciones del kernel

- DKMS vuelve a compilar el módulo solo cuando llega un kernel `7.0.x` nuevo.
- En otra serie (7.1 en adelante) no se compila (`BUILD_EXCLUSIVE_KERNEL`):
  esas versiones ya deben traer el ID. Si con un kernel nuevo el Bluetooth
  funciona sin este módulo, se puede desinstalar.
- Si una actualización de `7.0.x` cambia algo interno y la compilación falla,
  `apt` avisará de un error de DKMS; el sistema arranca igual, con el `btusb`
  del kernel (sin Bluetooth). En ese caso hay que traer de nuevo `btusb.c` de
  la etiqueta de ese kernel y volver a aplicar la entrada.
