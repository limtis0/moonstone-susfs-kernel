#!/usr/bin/env python3
import argparse
import struct
import sys

BOOT_MAGIC = b"ANDROID!"
HEADER_VERSION = 3
PAGE_SIZE = 4096
KERNEL_SIZE_OFFSET = 8
RAMDISK_SIZE_OFFSET = 12
HEADER_SIZE_OFFSET = 20
HEADER_VERSION_OFFSET = 40
CMDLINE_OFFSET = 44
CMDLINE_SIZE = 1536


def read_image(path):
    with open(path, "rb") as handle:
        return handle.read()


def write_image(path, image):
    with open(path, "wb") as handle:
        handle.write(image)


def boot_header(data):
    if data[:8] != BOOT_MAGIC:
        sys.exit("not an Android boot image: %s" % data[:8])
    kernel_size, ramdisk_size, _, header_size = struct.unpack_from("<IIII", data, KERNEL_SIZE_OFFSET)
    header_version = struct.unpack_from("<I", data, HEADER_VERSION_OFFSET)[0]
    if header_version != HEADER_VERSION:
        sys.exit("unsupported boot header version: %d" % header_version)
    return kernel_size, ramdisk_size, header_size


def page_padding(size):
    return (PAGE_SIZE - size % PAGE_SIZE) % PAGE_SIZE


def kernel_offset(header_size):
    return PAGE_SIZE


def ramdisk_offset(kernel_size):
    return PAGE_SIZE + kernel_size + page_padding(kernel_size)


def repack(template, kernel, cmdline=None):
    template_kernel_size, ramdisk_size, header_size = boot_header(template)
    if header_size > PAGE_SIZE:
        sys.exit("header does not fit in one page: %d" % header_size)
    template_ramdisk_start = ramdisk_offset(template_kernel_size)
    ramdisk = template[template_ramdisk_start:template_ramdisk_start + ramdisk_size]
    if len(ramdisk) != ramdisk_size:
        sys.exit("template ramdisk is truncated")
    if cmdline is not None:
        encoded = cmdline.encode()
        if len(encoded) >= CMDLINE_SIZE:
            sys.exit("cmdline is longer than %d bytes" % (CMDLINE_SIZE - 1))
    header = bytearray(template[:header_size])
    struct.pack_into("<I", header, KERNEL_SIZE_OFFSET, len(kernel))
    struct.pack_into("<I", header, RAMDISK_SIZE_OFFSET, len(ramdisk))
    if cmdline is not None:
        header[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE] = encoded + b"\0" * (CMDLINE_SIZE - len(encoded))
    return b"".join([
        bytes(header),
        b"\0" * (PAGE_SIZE - header_size),
        kernel,
        b"\0" * page_padding(len(kernel)),
        ramdisk,
        b"\0" * page_padding(len(ramdisk)),
    ])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--template", required=True)
    parser.add_argument("--kernel", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--cmdline")
    parser.add_argument("--verify", action="store_true")
    arguments = parser.parse_args()
    template = read_image(arguments.template)
    kernel = read_image(arguments.kernel)
    if arguments.verify:
        template_kernel_size, _, _ = boot_header(template)
        original_kernel = template[kernel_offset(0):kernel_offset(0) + template_kernel_size]
        if repack(template, original_kernel) != template:
            sys.exit("repacking the template does not reproduce it byte for byte")
    image = repack(template, kernel, arguments.cmdline)
    write_image(arguments.out, image)
    print("%s: %d bytes" % (arguments.out, len(image)))


if __name__ == "__main__":
    main()
