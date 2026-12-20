#!/bin/sh
# Instala btusb con soporte para el Bluetooth del MT7902 (USB 13d3:3579)
# usando DKMS, recarga el módulo y enciende el servicio de Bluetooth.
#
# Uso:  sudo ./instalar.sh

set -eu

NOMBRE="btusb-mt7902"
VERSION="1.0"
ORIGEN="$(cd "$(dirname "$0")" && pwd)"
DESTINO="/usr/src/${NOMBRE}-${VERSION}"
KVER="$(uname -r)"

if [ "$(id -u)" -ne 0 ]; then
	echo "Hay que ejecutarlo con sudo: sudo $0" >&2
	exit 1
fi

for cmd in dkms make gcc; do
	command -v "$cmd" >/dev/null 2>&1 || {
		echo "Falta '$cmd'. Instalar con: apt install dkms build-essential" >&2
		exit 1
	}
done

if [ ! -d "/lib/modules/${KVER}/build" ]; then
	echo "Faltan los headers del kernel ${KVER}: apt install linux-headers-${KVER}" >&2
	exit 1
fi

# btmtk pide este archivo al arrancar el adaptador. No viene en el paquete
# linux-firmware de Ubuntu 24.04; lo deja el instalador del wifi (mt76).
FIRMWARE="/lib/firmware/mediatek/BT_RAM_CODE_MT7902_1_1_hdr.bin"
if [ ! -e "${FIRMWARE}" ] && [ ! -e "${FIRMWARE}.zst" ]; then
	echo "Falta el firmware ${FIRMWARE}" >&2
	echo "Instalar primero el wifi (ver ../wifi/README.md) o copiar ese archivo." >&2
	exit 1
fi

echo "[1/5] Copiando la fuente a ${DESTINO}"
if dkms status -m "${NOMBRE}" -v "${VERSION}" 2>/dev/null | grep -q "${NOMBRE}"; then
	dkms remove -m "${NOMBRE}" -v "${VERSION}" --all >/dev/null 2>&1 || true
fi
rm -rf "${DESTINO}"
mkdir -p "${DESTINO}"
for f in btusb.c btintel.h btbcm.h btrtl.h btmtk.h Makefile dkms.conf; do
	cp "${ORIGEN}/${f}" "${DESTINO}/"
done

echo "[2/5] Compilando e instalando con DKMS para el kernel ${KVER}"
dkms add -m "${NOMBRE}" -v "${VERSION}"
dkms build -m "${NOMBRE}" -v "${VERSION}" -k "${KVER}"
dkms install -m "${NOMBRE}" -v "${VERSION}" -k "${KVER}"
depmod -a "${KVER}"

echo "[3/5] Recargando btusb"
systemctl stop bluetooth 2>/dev/null || true
modprobe -r btusb 2>/dev/null || true
modprobe btusb

echo "[4/5] Encendiendo el servicio de Bluetooth"
systemctl enable --now bluetooth
rfkill unblock bluetooth 2>/dev/null || true

echo "[5/5] Comprobando"
sleep 6
echo "Módulo en uso: $(modinfo -n btusb)"
if command -v hciconfig >/dev/null 2>&1; then
	hciconfig -a 2>/dev/null | head -4 || true
fi
dmesg | grep -i "bluetooth: hci0" | tail -5 || true

# sysfs no publica la dirección del adaptador; se lee de hciconfig.
DIR="$(hciconfig hci0 2>/dev/null | sed -n 's/.*BD Address: \([0-9A-Fa-f:]*\).*/\1/p')"
if [ -n "${DIR}" ] && [ "${DIR}" != "00:00:00:00:00:00" ]; then
	echo "Listo: el adaptador responde con la dirección ${DIR}."
else
	echo "El adaptador todavía no muestra una dirección válida." >&2
	echo "Revisar: sudo dmesg | grep -i bluetooth" >&2
	exit 2
fi
