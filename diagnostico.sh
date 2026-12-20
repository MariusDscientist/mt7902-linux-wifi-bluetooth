#!/bin/sh
# Dice en qué estado están el wifi y el Bluetooth del MediaTek MT7902.
# Solo lee: no cambia nada y no necesita sudo.
#
# Uso:  ./diagnostico.sh

KVER="$(uname -r)"
FW="/lib/firmware/mediatek"

bien() { printf '  [ OK ]   %s\n' "$1"; }
mal()  { printf '  [FALTA]  %s\n' "$1"; PENDIENTE=1; }
nota() { printf '           %s\n' "$1"; }
existe_fw() { [ -e "${FW}/$1" ] || [ -e "${FW}/$1.zst" ]; }

echo "Equipo:  $(cat /sys/class/dmi/id/sys_vendor 2>/dev/null) $(cat /sys/class/dmi/id/product_name 2>/dev/null)"
echo "Sistema: $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-desconocido}")"
echo "Kernel:  ${KVER}"
if command -v mokutil >/dev/null 2>&1; then
	echo "Arranque seguro: $(mokutil --sb-state 2>/dev/null | head -1)"
fi

# --- ¿Es este el chip? ------------------------------------------------------
echo
echo "Hardware"
if lspci -nn 2>/dev/null | grep -qi "14c3:7902"; then
	bien "Wifi MT7902 presente (PCI 14c3:7902)"
else
	mal "No aparece el wifi MT7902 (PCI 14c3:7902)"
	nota "Si el equipo tiene otro chip, esta guía no aplica tal cual."
fi
BT_USB="$(lsusb 2>/dev/null | grep -iE "13d3:(3579|3580|3594|3596)" | head -1)"
if [ -n "${BT_USB}" ]; then
	bien "Bluetooth MT7902 presente (USB $(echo "${BT_USB}" | sed 's/.*ID \([0-9a-f:]*\).*/\1/'))"
	if ! echo "${BT_USB}" | grep -q "13d3:3579"; then
		nota "El paquete de bluetooth/ solo añade el ID 13d3:3579; para este"
		nota "ID hay que añadir su entrada igual en btusb.c."
	fi
else
	mal "No aparece el Bluetooth MT7902 (USB 13d3:3579)"
fi

# --- Wifi -------------------------------------------------------------------
PENDIENTE=0
echo
echo "Wifi"
DRV="$(lspci -nnk 2>/dev/null | grep -iA3 "14c3:7902" | sed -n 's/.*Kernel driver in use: //p')"
if [ -n "${DRV}" ]; then
	bien "Driver en uso: ${DRV}"
else
	mal "Ningún driver tomó la tarjeta"
fi
for f in WIFI_RAM_CODE_MT7902_1.bin WIFI_MT7902_patch_mcu_1_1_hdr.bin; do
	if existe_fw "${f}"; then bien "Firmware ${f}"; else mal "Firmware ${f}"; fi
done
if [ -e /etc/modprobe.d/mt76_git.conf ]; then
	bien "Lista de bloqueo /etc/modprobe.d/mt76_git.conf"
else
	mal "No está /etc/modprobe.d/mt76_git.conf"
fi
IFACE="$(iw dev 2>/dev/null | sed -n 's/^\s*Interface //p' | head -1)"
if [ -n "${IFACE}" ]; then
	bien "Interfaz ${IFACE}"
	iw dev "${IFACE}" link 2>/dev/null | grep -E "SSID|signal|tx bitrate" | sed 's/^\s*/           /'
else
	mal "No hay interfaz wifi"
fi
if [ "${PENDIENTE}" -eq 1 ]; then
	echo "  => Wifi sin terminar: seguir wifi/README.md"
else
	echo "  => Wifi funcionando"
fi

# --- Bluetooth --------------------------------------------------------------
PENDIENTE=0
echo
echo "Bluetooth"
if existe_fw "BT_RAM_CODE_MT7902_1_1_hdr.bin"; then
	bien "Firmware BT_RAM_CODE_MT7902_1_1_hdr.bin"
else
	mal "Firmware BT_RAM_CODE_MT7902_1_1_hdr.bin (lo instala el paso del wifi)"
fi
BTUSB="$(modinfo -n btusb 2>/dev/null)"
case "${BTUSB}" in
	*/updates/dkms/*) bien "btusb parchado (DKMS): ${BTUSB}" ;;
	"") mal "No se encuentra el módulo btusb" ;;
	*)
		mal "btusb es el del kernel, sin el ID 13d3:3579"
		nota "${BTUSB}"
		nota "Si con este kernel el Bluetooth ya funciona, es que el kernel"
		nota "ya trae el ID y el paquete no hace falta."
		;;
esac
if [ "$(systemctl is-enabled bluetooth 2>/dev/null)" = "enabled" ]; then
	bien "Servicio bluetooth habilitado al arranque"
else
	mal "Servicio bluetooth deshabilitado"
fi
if [ "$(systemctl is-active bluetooth 2>/dev/null)" = "active" ]; then
	bien "Servicio bluetooth activo"
else
	mal "Servicio bluetooth detenido"
fi
DIR="$(hciconfig hci0 2>/dev/null | sed -n 's/.*BD Address: \([0-9A-Fa-f:]*\).*/\1/p')"
if [ -n "${DIR}" ] && [ "${DIR}" != "00:00:00:00:00:00" ]; then
	bien "Adaptador hci0 con dirección ${DIR}"
else
	mal "hci0 sin dirección válida (firmware no cargado)"
fi
if [ "${PENDIENTE}" -eq 1 ]; then
	echo "  => Bluetooth sin terminar: seguir bluetooth/README.md"
else
	echo "  => Bluetooth funcionando"
fi

echo
echo "DKMS"
dkms status 2>/dev/null | sed 's/^/  /'
