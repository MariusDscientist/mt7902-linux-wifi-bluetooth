#!/bin/sh
# Trae btusb.c y sus cabeceras de la fuente de un kernel de Ubuntu, les aplica
# mt7902-btusb.patch y comprueba que compilan. Solo si todo sale bien
# reemplaza los archivos de esta carpeta.
#
# Sirve cuando una actualización del kernel hace que el btusb.c guardado aquí
# ya no compile, o para preparar el paquete en otro equipo.
#
# No necesita sudo y no instala nada.
#
# Uso:
#   ./traer-fuente.sh                        # kernel en uso, serie "resolute"
#   ./traer-fuente.sh Ubuntu-7.0.0-45.45     # otra etiqueta
#   ./traer-fuente.sh Ubuntu-7.0.0-45.45 resolute
#
# La serie es la versión de Ubuntu donde ese kernel es el de fábrica. El 7.0
# nació en Ubuntu 26.04 ("resolute"); en 24.04 llega como kernel HWE, pero su
# fuente es la misma etiqueta de "resolute".

set -eu

AQUI="$(cd "$(dirname "$0")" && pwd)"
ARCHIVOS="btusb.c btintel.h btbcm.h btrtl.h btmtk.h"

# "Ubuntu 7.0.0-44.44~24.04.1-generic 7.0.14"  ->  "Ubuntu-7.0.0-44.44"
etiqueta_en_uso() {
	awk '{print $2}' /proc/version_signature | sed -e 's/~.*//' -e 's/-[a-z][a-z0-9]*$//' -e 's/^/Ubuntu-/'
}

ETIQUETA="${1:-$(etiqueta_en_uso)}"
SERIE="${2:-resolute}"
KVER="${KVER:-$(uname -r)}"
BASE="https://git.launchpad.net/~ubuntu-kernel/ubuntu/+source/linux/+git/${SERIE}/plain/drivers/bluetooth"

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

echo "Etiqueta: ${ETIQUETA}   Serie: ${SERIE}   Compilar contra: ${KVER}"

echo "[1/4] Descargando la fuente"
for f in ${ARCHIVOS}; do
	if ! curl -sf -m 120 -o "${TMP}/${f}" "${BASE}/${f}?h=${ETIQUETA}"; then
		echo "No se pudo descargar ${f}." >&2
		echo "Revisar que la etiqueta '${ETIQUETA}' exista en la serie '${SERIE}':" >&2
		echo "  https://git.launchpad.net/~ubuntu-kernel/ubuntu/+source/linux/+git/${SERIE}/refs/tags" >&2
		exit 1
	fi
done

echo "[2/4] Aplicando el parche del MT7902"
if grep -q "0x13d3, 0x3579" "${TMP}/btusb.c"; then
	echo "Esta versión de btusb.c ya trae el ID 13d3:3579."
	echo "Ese kernel no necesita este paquete; no se cambia nada."
	exit 0
fi
if ! patch -s "${TMP}/btusb.c" < "${AQUI}/mt7902-btusb.patch"; then
	echo "El parche no encajó. Hay que añadir la entrada a mano en quirks_table" >&2
	echo "de btusb.c, junto a los demás dispositivos BTUSB_MEDIATEK." >&2
	exit 1
fi
rm -f "${TMP}/btusb.c.orig"

echo "[3/4] Compilando de prueba"
cp "${AQUI}/Makefile" "${TMP}/"
if ! make -C "${TMP}" KVER="${KVER}" >"${TMP}/make.log" 2>&1; then
	tail -30 "${TMP}/make.log" >&2
	echo "No compila contra ${KVER}. No se cambia nada." >&2
	exit 1
fi

echo "[4/4] Reemplazando los archivos de ${AQUI}"
for f in ${ARCHIVOS}; do
	cp "${TMP}/${f}" "${AQUI}/${f}"
done

echo "Listo. Revisar con 'git diff' y después: sudo ./instalar.sh"
