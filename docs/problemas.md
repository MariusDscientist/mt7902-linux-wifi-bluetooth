# Actualizaciones del kernel y fallas frecuentes

Ante cualquier duda, empezar por `./diagnostico.sh`: dice qué pieza falta.

## Cuando llega un kernel nuevo

Los dos drivers están registrados en DKMS con `AUTOINSTALL`, así que se
recompilan solos cuando `apt` instala un kernel. Para verlo:

```
$ dkms status
btusb-mt7902/1.0, 7.0.0-44-generic, x86_64: installed
mt76/1.0, 7.0.0-44-generic, x86_64: installed
```

Debe haber una línea de cada uno para el kernel en uso (`uname -r`).

| Kernel nuevo | Wifi (`mt76`) | Bluetooth (`btusb-mt7902`) |
| --- | --- | --- |
| Otro `7.0.x` | Se recompila | Se recompila |
| `7.1` o posterior | Se recompila (admite `6.12` a `7.x`) | No se compila: ese kernel ya debería traer el ID |

### Falta la línea de un driver para el kernel nuevo

Compilarlo a mano para ese kernel:

```sh
sudo dkms install -m mt76 -v 1.0 -k $(uname -r)
sudo dkms install -m btusb-mt7902 -v 1.0 -k $(uname -r)
```

Si es el Bluetooth y nunca se instaló en ese kernel, también vale
`sudo ./bluetooth/instalar.sh` arrancando con él.

### `apt` muestra un error de DKMS al instalar el kernel

Algo interno del kernel cambió y la fuente guardada ya no compila. El sistema
arranca igual; solo queda sin ese driver en el kernel nuevo. El registro está
en `/var/lib/dkms/<paquete>/<versión>/build/make.log`.

- **Bluetooth:** traer el `btusb.c` de ese kernel y reinstalar.

  ```sh
  cd bluetooth
  ./traer-fuente.sh          # baja, parcha y compila de prueba
  git diff --stat            # ver qué cambió
  sudo ./instalar.sh
  ```

  Si `traer-fuente.sh` dice que ese `btusb.c` ya trae el ID, el paquete sobra:
  `sudo ./desinstalar.sh`.

- **Wifi:** actualizar el driver.

  ```sh
  ./wifi/instalar.sh --ultima
  ```

Mientras se arregla, se puede arrancar con el kernel anterior desde el menú
de GRUB (*Opciones avanzadas para Ubuntu*).

### El Bluetooth funciona en un kernel nuevo sin el paquete

Ubuntu ya incorporó el parche. Desinstalar con `sudo ./bluetooth/desinstalar.sh`.

## Wifi

### No aparece ninguna interfaz wifi

```sh
lspci -nnk | grep -iA3 "14c3:7902"
```

- Sin línea `Kernel driver in use`: el driver no está para este kernel. Ver
  `dkms status` y la sección anterior.
- Con `mt7921e_git` pero sin interfaz: mirar `sudo dmesg | grep -i mt79`. Si
  habla de firmware, comprobar que estén `WIFI_RAM_CODE_MT7902_1.bin` y
  `WIFI_MT7902_patch_mcu_1_1_hdr.bin` en `/lib/firmware/mediatek/`; si
  faltan, repetir `sudo ./install-driver.sh`.

### Reportar un problema del driver de wifi

```sh
cd ~/src/mt76 && ./check-driver.sh 2>&1 | tee mt76-diag.txt
```

Ese archivo es lo que pide el mantenedor en
<https://github.com/morrownr/mt76/issues>.

## Bluetooth

### `hci0` con dirección `00:00:00:00:00:00`

El firmware no cargó. En orden:

1. `modinfo -n btusb` debe terminar en `updates/dkms/btusb.ko.zst`. Si apunta
   a `kernel/drivers/bluetooth/`, el módulo parchado no está en este kernel:
   `sudo ./bluetooth/instalar.sh`.
2. `ls /lib/firmware/mediatek/BT_RAM_CODE_MT7902_1_1_hdr.bin` debe existir.
3. `sudo dmesg | grep -i bluetooth` para ver el error exacto.

### El adaptador está bien pero no se puede encender

```sh
systemctl is-active bluetooth      # debe decir active
rfkill list                        # sin "Soft blocked: yes" en Bluetooth
```

```sh
sudo systemctl enable --now bluetooth
rfkill unblock bluetooth
```

En este equipo el servicio venía deshabilitado; el instalador lo habilita.

### `instalar.sh` termina con "El adaptador todavía no muestra una dirección válida"

La comprobación espera 6 segundos tras recargar el módulo, y cargar el
firmware tardó aquí casi 3. Si el equipo va más lento, mirar de nuevo con
`hciconfig -a` unos segundos después antes de darlo por fallido.

### `sudo: a terminal is required to read the password`

`sudo` se lanzó desde un programa sin terminal. Usar una terminal normal, o
`pkexec "$PWD/instalar.sh"`, que pide la contraseña en una ventana.

## Arranque seguro (Secure Boot)

En este equipo está desactivado, así que esta parte no se probó. Con Secure
Boot activo el kernel rechaza módulos sin firmar y el síntoma es
`modprobe: ERROR: could not insert '...': Key was rejected by service`.

DKMS firma los módulos con la llave de `/var/lib/shim-signed/mok/`. Esa
llave tiene que estar inscrita en el firmware del equipo:

```sh
mokutil --sb-state
sudo mokutil --import /var/lib/shim-signed/mok/MOK.der
```

Pide inventar una contraseña; al reiniciar aparece una pantalla azul:
*Enroll MOK* → *Continue* → *Yes* → esa contraseña.
