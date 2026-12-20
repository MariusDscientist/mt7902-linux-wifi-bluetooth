# Compila solo btusb.ko fuera del árbol del kernel.
# btmtk, btintel, btbcm y btrtl se usan tal como vienen con el kernel.

obj-m := btusb.o

KVER ?= $(shell uname -r)
KDIR ?= /lib/modules/$(KVER)/build

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean
