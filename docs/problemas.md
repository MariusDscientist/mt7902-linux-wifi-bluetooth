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

### Audio Bluetooth y wifi de 2,4 GHz

**Síntoma:** al reproducir audio en un parlante o audífonos Bluetooth, el
wifi se pone muy lento o deja de cargar páginas, y si se intenta conectar a
la red mientras suena, no conecta. Al apagar el Bluetooth o pausar el audio,
el wifi vuelve enseguida.

**Solución:** conectar el wifi a una red de **5 GHz**. La tarjeta la soporta.

**Por qué:** la tarjeta tiene una sola antena (`iw phy` informa una sola
cadena, `TX 0x1 RX 0x1`) que comparten el wifi y el Bluetooth, y el Bluetooth
trabaja en 2,4 GHz. En esa banda tienen que turnarse, y el audio es un flujo
continuo que casi no deja turnos al wifi. El código del driver `mt7921` no
tiene ninguna configuración de convivencia con Bluetooth, así que el reparto
queda en lo que haga el chip por defecto. Con Windows, en este mismo equipo,
el problema no se presentaba; por eso se atribuye al driver y no al hardware,
aunque esa parte no está demostrada.

**Mediciones** (2026-12-20, parlante por A2DP sonando todo el tiempo, red en
el canal de 2437 MHz, con 19 redes vecinas visibles en 2,4 GHz):

| | 2,4 GHz, ahorro de energía activado | 2,4 GHz, ahorro apagado | 5 GHz |
| --- | --- | --- | --- |
| Descarga (Mbit/s) | 1,6 · 2,0 · 1,0 | 0,7 · 0,9 · 2,5 | 50 · 44 |
| Paquetes perdidos al router | 0 % · 15 % · 0 % | 5 % · 0 % · 5 % | 0 % · 0 % |
| Peor demora al router (s) | 0,3 · 1,1 · 0,8 | 0,6 · 0,5 · 0,3 | 0,3 · 0,4 |

Cada valor es una muestra de unos 30 segundos: 40 pings al router y una
descarga de 3 MB. Son pocas muestras y varían mucho (una séptima en 2,4 GHz
dio 29 Mbit/s con 27 % de pérdida), así que sirven como orden de magnitud.

Además, conectarse a la red de 2,4 GHz con el audio sonando falló las tres
veces que se intentó (`authentication with ... timed out`); la tercera solo
conectó al pausar el audio.

**Lo que no sirvió:** apagar el ahorro de energía del wifi
(`iw dev wlp2s0 set power_save off`). No hay diferencia que se distinga del
ruido.

**Lo que no se midió:** la misma red de 2,4 GHz sin audio, que sería la
referencia para saber cuánto de la lentitud es del Bluetooth y cuánto de la
saturación de la banda. Tampoco se probó un códec de audio más liviano.

**Si no hay red de 5 GHz:** un adaptador Bluetooth USB, que trae su propia
antena, o audio por cable. Los usos ligeros del Bluetooth sí funcionaron en
2,4 GHz: con el celular emparejado el wifi siguió funcionando, y una foto de
3,4 MB llegó completa, aunque despacio (73 segundos).

**Para medirlo en otro equipo**, con el audio sonando:

```sh
iw dev wlp2s0 link | grep -E "freq|tx bitrate"
ping -c 40 -i 0.25 -q "$(ip route | awk '/default/{print $3; exit}')"
curl -s -o /dev/null -w '%{speed_download}\n' 'https://speed.cloudflare.com/__down?bytes=3000000'
```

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
