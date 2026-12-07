properties() { '
kernel.string=moonstone SUSFS
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=moonstone
device.name2=stone
device.name3=
device.name4=
device.name5=
supported.versions=14
supported.patchlevels=
supported.vendorpatchlevels=
'; }

boot_attributes() {
    set_perm_recursive 0 0 755 644 "$RAMDISK"/*
    set_perm_recursive 0 0 750 750 "$RAMDISK"/init* "$RAMDISK"/sbin
}

export BLOCK=boot
export IS_SLOT_DEVICE=1
export RAMDISK_COMPRESSION=auto
export PATCH_VBMETA_FLAG=0

. tools/ak3-core.sh

dump_boot
write_boot
