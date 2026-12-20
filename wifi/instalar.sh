#!/bin/sh
# Descarga el driver mt76 mantenido por morrownr (el que sí reconoce el wifi
# del MT7902, PCI 14c3:7902) en la versión probada en este equipo, y lanza su
# instalador oficial.
#
# Se ejecuta SIN sudo: la descarga se hace como usuario normal y el script
# pide sudo solo para instalar.
#
# Uso:
#   ./instalar.sh                    # versión probada
#   ./instalar.sh --ultima           # lo más reciente del repositorio
#   ./instalar.sh --solo-descargar   # descarga y no instala
#
# La carpeta de descarga se puede cambiar con MT76_DIR (por defecto ~/src/mt76).

set -eu

REPO="https://github.com/morrownr/mt76.git"
# Versión instalada el 2026-11-12 en este equipo (kernel 7.0 de Ubuntu 24.04).
COMMIT_PROBADO="38f40b4c20e7be59150bb50948adf559ef97a771"
DESTINO="${MT76_DIR:-${HOME}/src/mt76}"

ULTIMA=0
SOLO_DESCARGAR=0
for arg in "$@"; do
	case "${arg}" in
		--ultima) ULTIMA=1 ;;
		--solo-descargar) SOLO_DESCARGAR=1 ;;
		*)
			echo "Uso: $0 [--ultima] [--solo-descargar]" >&2
			exit 1
			;;
	esac
done

if [ "$(id -u)" -eq 0 ]; then
	echo "Ejecutar sin sudo; el script lo pide cuando hace falta." >&2
	exit 1
fi

for cmd in git gcc make dkms iw; do
	command -v "${cmd}" >/dev/null 2>&1 || {
		echo "Falta '${cmd}'. Instalar con:" >&2
		echo "  sudo apt install git dkms build-essential iw linux-headers-$(uname -r)" >&2
		exit 1
	}
done

if [ ! -d "/lib/modules/$(uname -r)/build" ]; then
	echo "Faltan los headers del kernel: sudo apt install linux-headers-$(uname -r)" >&2
	exit 1
fi

echo "[1/3] Descargando ${REPO} en ${DESTINO}"
if [ -d "${DESTINO}/.git" ]; then
	git -C "${DESTINO}" fetch --quiet origin
else
	mkdir -p "$(dirname "${DESTINO}")"
	git clone --quiet "${REPO}" "${DESTINO}"
fi

echo "[2/3] Eligiendo la versión"
if [ "${ULTIMA}" -eq 1 ]; then
	git -C "${DESTINO}" checkout --quiet origin/HEAD
else
	git -C "${DESTINO}" checkout --quiet "${COMMIT_PROBADO}"
fi
git -C "${DESTINO}" log -1 --format='  %h %ad %s' --date=short

if [ "${SOLO_DESCARGAR}" -eq 1 ]; then
	echo "Descargado. Para instalar: cd ${DESTINO} && sudo ./install-driver.sh"
	exit 0
fi

echo "[3/3] Lanzando el instalador oficial (pide la contraseña de sudo)"
echo "      Al final pregunta si reiniciar: hay que reiniciar para que cargue."
cd "${DESTINO}"
exec sudo ./install-driver.sh
