# MediaTek MT7902 en Linux: wifi y Bluetooth

**English:** [README.en.md](README.en.md)

Cómo dejar funcionando el wifi y el Bluetooth de un portátil con la tarjeta
**MediaTek MT7902** (módulo AzureWave) en Ubuntu, cuando el sistema recién
instalado no ve ninguno de los dos.

Probado en un **ASUS Vivobook Go E1504FA** con **Ubuntu 24.04.4** y kernel
**7.0.0-44-generic** (HWE). Debería servir igual en otros equipos con la misma
tarjeta; `./diagnostico.sh` dice si es el caso.

## El problema

El MT7902 es un chip combinado: el wifi va por PCI y el Bluetooth por USB. Son
dos fallas distintas, con dos arreglos distintos.

| | Wifi | Bluetooth |
| --- | --- | --- |
| Cómo aparece | PCI `14c3:7902` | USB `13d3:3579` |
| Síntoma | No hay interfaz wifi; no aparecen redes | El interruptor de Bluetooth no enciende o no encuentra nada |
| Causa | El driver `mt7921e` del kernel no conoce el ID `14c3:7902`, y el firmware no viene en `linux-firmware` | El driver `btusb` del kernel no conoce el ID `13d3:3579`, así que no le carga firmware |
| Arreglo | Driver `mt76` fuera del kernel (de [morrownr/mt76](https://github.com/morrownr/mt76)), que además instala el firmware | `btusb` del propio kernel con una entrada añadida, instalado por DKMS |
| Detalle | [wifi/README.md](wifi/README.md) | [bluetooth/README.md](bluetooth/README.md) |

El orden importa: **primero el wifi**. Su instalador es el que copia a
`/lib/firmware/mediatek/` el firmware que después necesita el Bluetooth.

## Antes de empezar

1. **Internet sin wifi.** Hay que descargar paquetes y el driver antes de
   tener wifi. Lo más simple es compartir internet del celular por cable USB
   (*anclaje USB*), que Ubuntu reconoce sin instalar nada. También sirve un
   adaptador USB de red.

2. **Paquetes.**

   ```sh
   sudo apt update
   sudo apt install git dkms build-essential iw bluez linux-headers-$(uname -r)
   ```

3. **Este repositorio:**

   ```sh
   git clone https://github.com/MariusDscientist/mt7902-linux-wifi-bluetooth.git
   cd mt7902-linux-wifi-bluetooth
   ```

## Pasos

### 0. Ver en qué estado está el equipo

```sh
./diagnostico.sh
```

No cambia nada ni pide contraseña. Confirma que el equipo tiene el MT7902 y
marca con `[FALTA]` lo que haya que arreglar. Si no aparece `14c3:7902`, el
equipo tiene otro chip y esta guía no aplica tal cual.

### 1. Wifi

```sh
./wifi/instalar.sh
```

Descarga `morrownr/mt76` en `~/src/mt76`, en la versión probada, y lanza su
instalador, que pide la contraseña de `sudo`. Compila 26 módulos, así
que tarda unos minutos. Al final pregunta si reiniciar: **sí**.

### 2. Reiniciar

Tras el reinicio debe aparecer el wifi. Conectarse a la red como siempre.

### 3. Bluetooth

```sh
sudo ./bluetooth/instalar.sh
```

Compila el `btusb` parchado, lo instala con DKMS, lo recarga y deja el
servicio `bluetooth` encendido. No hace falta reiniciar. Debe terminar con:

```
Listo: el adaptador responde con la dirección XX:XX:XX:XX:XX:XX.
```

### 4. Comprobar

```sh
./diagnostico.sh
```

Las dos secciones deben terminar en `=> Wifi funcionando` y
`=> Bluetooth funcionando`.

## Limitación conocida: audio Bluetooth con wifi de 2,4 GHz

Esta tarjeta tiene **una sola antena** para wifi y Bluetooth. Con el wifi en
una red de **5 GHz** los dos conviven sin problema. Con el wifi en **2,4 GHz**,
reproducir audio por Bluetooth deja el wifi casi sin servicio:

| Con audio Bluetooth sonando | Wifi en 2,4 GHz | Wifi en 5 GHz |
| --- | --- | --- |
| Descarga | 0,7 a 2,5 Mbit/s | 44 a 50 Mbit/s |
| Paquetes perdidos hacia el router | 0 a 27 % | 0 % |
| Conectarse a la red | Falla mientras suena | Normal |

**Solución: conectar el wifi a una red de 5 GHz.** El Bluetooth solo usa la
banda de 2,4 GHz, así que dejan de competir. Si no hay 5 GHz disponible, las
salidas son un adaptador Bluetooth USB (trae su propia antena) o audio por
cable. El detalle y lo que se probó sin éxito están en
[docs/problemas.md](docs/problemas.md#audio-bluetooth-y-wifi-de-24-ghz).

Usos ligeros del Bluetooth (tener el celular emparejado, pasar un archivo) sí
funcionaron en 2,4 GHz.

## Qué queda instalado en el sistema

| Dónde | Qué | Lo pone |
| --- | --- | --- |
| `/usr/src/mt76-1.0/` | Fuente del driver de wifi para DKMS | wifi |
| `/lib/modules/<kernel>/updates/dkms/*_git.ko` | Módulos de wifi (`mt7921e_git` y los que necesita) | wifi |
| `/etc/modprobe.d/mt76_git.conf` | Opciones y lista de bloqueo de los `mt76` del kernel | wifi |
| `/lib/firmware/mediatek/*MT7902*` | Firmware del wifi **y del Bluetooth** | wifi |
| `/usr/src/btusb-mt7902-1.0/` | Fuente del `btusb` parchado para DKMS | bluetooth |
| `/lib/modules/<kernel>/updates/dkms/btusb.ko.zst` | `btusb` con el ID del MT7902 | bluetooth |
| Servicio `bluetooth` | Habilitado al arranque | bluetooth |

Nada del kernel original se borra ni se sobrescribe: los módulos nuevos van en
`updates/dkms/`, que tiene prioridad.

## Cuando llega un kernel nuevo

DKMS recompila los dos drivers solo, al instalarse el kernel. Normalmente no
hay que hacer nada. Qué puede pasar y cómo resolverlo está en
[docs/problemas.md](docs/problemas.md).

## Volver atrás

```sh
sudo ./bluetooth/desinstalar.sh          # Bluetooth
cd ~/src/mt76 && sudo ./uninstall-driver.sh   # wifi
```

## Qué hay en este repositorio

```
diagnostico.sh              Estado del wifi y el Bluetooth (solo lectura)
wifi/
  instalar.sh               Descarga morrownr/mt76 y lanza su instalador
  README.md                 Qué hace y por qué
bluetooth/
  btusb.c                   btusb del kernel de Ubuntu + la entrada del MT7902
  btintel.h btbcm.h         Cabeceras que btusb.c incluye, sin cambios
  btrtl.h btmtk.h
  mt7902-btusb.patch        El cambio, aislado
  Makefile, dkms.conf       Compilación y registro en DKMS
  instalar.sh               Instala, recarga y enciende el servicio
  desinstalar.sh            Vuelve al btusb del kernel
  traer-fuente.sh           Trae btusb.c de otro kernel y le aplica el parche
  README.md                 Qué hace y por qué
docs/
  diagnostico.md            Cómo se encontró la causa, con las salidas reales
  problemas.md              Actualizaciones del kernel y fallas frecuentes
```

El historial de git separa la fuente original de `btusb.c` del parche:
`git log --oneline --follow -- bluetooth/btusb.c`.

## Qué se probó y qué no

- **Bluetooth:** todo lo de `bluetooth/` se ejecutó en este equipo el
  2026-12-20: instalación, carga del firmware y búsqueda de dispositivos.
  Después se probó con dispositivos reales: emparejar un celular, recibir una
  foto de 3,4 MB (llegó íntegra) y reproducir audio en un parlante (A2DP).
- **Sin probar:** micrófono por Bluetooth, mouse o teclado Bluetooth,
  suspender y reanudar, y que el Bluetooth arranque solo tras reiniciar.
- **Wifi:** el driver se instaló el 2026-11-12 con el instalador de
  `morrownr/mt76` y sigue en uso. De `wifi/instalar.sh` se probó la descarga
  (`--solo-descargar`, con y sin `--ultima`); el paso final es ese mismo instalador, que no se
  volvió a ejecutar para no tocar un wifi que funciona.

## Estado en Ubuntu

La falla del Bluetooth está reportada a Ubuntu desde junio de 2026 en el
[bug #2157012](https://bugs.launchpad.net/bugs/2157012) y sigue abierta. El
parche oficial es el commit `51c4173b89fe` del kernel Linux, incluido desde la
versión 7.1. Cuando Ubuntu lo incorpore a su kernel 7.0, el paquete de
`bluetooth/` deja de hacer falta.

## Cómo se hizo

El diagnóstico, los scripts y esta guía se hicieron con ayuda de una IA
(Claude Code, de Anthropic) y se verificaron en el equipo real. Cada dato
sale de un comando ejecutado en este portátil o de la fuente del kernel, y la
sección *Qué se probó y qué no* dice dónde termina esa verificación.

## Autor

Jhon Mario Cano Torres — [@MariusDscientist](https://github.com/MariusDscientist)

Si te sirvió, una estrella al repositorio ayuda a que otros lo encuentren. Si
en tu equipo algo sale distinto (otro ID USB, otro kernel), abre un *issue*
con la salida de `./diagnostico.sh`, quitando la dirección del Bluetooth y el
nombre de tu red.

## Créditos y licencia

- Driver de wifi: [morrownr/mt76](https://github.com/morrownr/mt76), que
  empaqueta el `mt76` de Linux con soporte para el MT7902.
- Parche de Bluetooth: *"Bluetooth: btusb: Add new VID/PID 13d3/3579 for
  MT7902"*, de Sean Wang (MediaTek), aceptado en `bluetooth-next`.
- `bluetooth/btusb.c` y sus cabeceras vienen del kernel Linux de Ubuntu
  (etiqueta `Ubuntu-7.0.0-44.44`) y son GPL-2.0-or-later. El resto del
  repositorio se publica bajo la misma licencia: ver [LICENSE](LICENSE).
