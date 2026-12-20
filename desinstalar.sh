#!/bin/sh
# Quita el btusb de DKMS y vuelve al btusb que trae el kernel.
#
# Uso:  sudo ./desinstalar.sh

set -eu

NOMBRE="btusb-mt7902"
VERSION="1.0"

if [ "$(id -u)" -ne 0 ]; then
	echo "Hay que ejecutarlo con sudo: sudo $0" >&2
	exit 1
fi

dkms remove -m "${NOMBRE}" -v "${VERSION}" --all || true
rm -rf "/usr/src/${NOMBRE}-${VERSION}"
depmod -a

systemctl stop bluetooth 2>/dev/null || true
modprobe -r btusb 2>/dev/null || true
modprobe btusb
systemctl start bluetooth 2>/dev/null || true

echo "Módulo en uso: $(modinfo -n btusb)"
