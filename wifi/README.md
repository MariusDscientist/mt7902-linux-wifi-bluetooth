# Wifi del MT7902

## Por qué no funciona de fábrica

El wifi del MT7902 aparece como dispositivo PCI `14c3:7902`:

```
$ lspci -nnk | grep -iA3 network
02:00.0 Network controller [0280]: MEDIATEK Corp. Device [14c3:7902]
	Subsystem: AzureWave Device [1a3b:5520]
```

Faltan dos cosas en Ubuntu 24.04:

1. **El driver.** La familia correcta es `mt7921e`, pero el que trae el kernel
   no tiene ese ID en su lista, así que ningún driver toma la tarjeta. Se
   comprobó en los kernels `6.14.0-37`, `6.17.0-19` y `7.0.0-44` de Ubuntu:

   ```sh
   modinfo /lib/modules/$(uname -r)/kernel/drivers/net/wireless/mediatek/mt76/mt7921/mt7921e.ko.zst \
     | grep -ci v000014C3d00007902      # 0 = no lo conoce
   ```

2. **El firmware.** `WIFI_RAM_CODE_MT7902_1.bin` y
   `WIFI_MT7902_patch_mcu_1_1_hdr.bin` no vienen en el paquete
   `linux-firmware` (`20240318`).

## La solución

[morrownr/mt76](https://github.com/morrownr/mt76) es el driver `mt76` de Linux
empaquetado para compilarse fuera del kernel, con soporte para el MT7902 y con
el firmware incluido.

```sh
./instalar.sh
```

El script hace tres cosas:

1. Clona el repositorio en `~/src/mt76` (o en `$MT76_DIR`).
2. Se para en el commit `38f40b4`, del 2026-11-11, que es el instalado en este
   equipo. Con `--ultima` usa lo más reciente.
3. Ejecuta `sudo ./install-driver.sh`, el instalador oficial.

A mano es lo mismo:

```sh
git clone https://github.com/morrownr/mt76.git ~/src/mt76
cd ~/src/mt76
git checkout 38f40b4c20e7be59150bb50948adf559ef97a771
sudo ./install-driver.sh
```

## Qué hace el instalador oficial

Sus ocho pasos, tal como los anuncia en pantalla:

| Paso | Qué hace |
| --- | --- |
| 1. Checking prerequisites | Revisa `gcc`, `make`, `iw` y los headers del kernel |
| 2. Removing previous installation | Quita una instalación anterior, si la hay |
| 3. Configuring | Copia `mt76_git.conf` a `/etc/modprobe.d/` |
| 4. Installing firmware | Copia el firmware a `/lib/firmware/mediatek/`, incluido el del **Bluetooth** del MT7902 |
| 5. Building modules | Compila con DKMS (versión `mt76/1.0`) |
| 6. Installing modules | Los instala en `/lib/modules/<kernel>/updates/dkms/` |
| 7. Verifying installation | Comprueba que quedaron |
| 8. Rebuilding initramfs | Regenera el initramfs |

Al terminar pregunta si reiniciar. Hay que reiniciar para que cargue.

## Cómo convive con el driver del kernel

Los módulos nuevos llevan el sufijo `_git` (`mt7921e_git`, `mt76_git`, ...),
así que no reemplazan a los del kernel. Lo que decide cuál carga es
`/etc/modprobe.d/mt76_git.conf`, que pone en lista de bloqueo los originales
(`blacklist mt7921e`, `blacklist mt76`, ...). Desinstalar quita ese archivo y
todo vuelve a como estaba.

## Comprobar

```sh
lspci -nnk | grep -iA3 "14c3:7902"    # Kernel driver in use: mt7921e_git
iw dev                                # debe listar la interfaz (wlp2s0)
dkms status                           # mt76/1.0, <kernel>, x86_64: installed
```

El repositorio de `mt76` trae además `./check-driver.sh`, que reúne todo lo
que pide su mantenedor para reportar un problema.

## Actualizar o desinstalar

```sh
./instalar.sh --ultima                          # actualizar a lo más reciente
cd ~/src/mt76 && sudo ./uninstall-driver.sh     # desinstalar
```

`instalar.sh` deja el repositorio parado en un commit fijo, así que un
`git pull` directo no avanza; `--ultima` trae lo nuevo y reinstala.

`dkms.conf` limita la compilación a kernels `6.12` a `7.x`.

## Arranque seguro (Secure Boot)

En este equipo está desactivado. Qué hacer si está activo:
[../docs/problemas.md](../docs/problemas.md#arranque-seguro-secure-boot).
