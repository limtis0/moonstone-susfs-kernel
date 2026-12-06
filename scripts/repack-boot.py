#!/usr/bin/env python3
import argparse
import struct
import sys

BOOT_MAGIC = b"ANDROID!"
HEADER_VERSION = 3
PAGE_SIZE = 4096
KERNEL_SIZE_OFFSET = 8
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
    kernel_size = struct.unpack_from("<I", data, KERNEL_SIZE_OFFSET)[0]
    header_size = struct.unpack_from("<I", data, HEADER_SIZE_OFFSET)[0]
    header_version = struct.unpack_from("<I", data, HEADER_VERSION_OFFSET)[0]
    if header_version != HEADER_VERSION:
        sys.exit("unsupported boot header version: %d" % header_version)
    return kernel_size, header_size


def page_padding(size):
    return (PAGE_SIZE - size % PAGE_SIZE) % PAGE_SIZE


def kernel_offset(header):
    return header[1]


def ramdisk_offset(header):
    return header[1] + header[0] + page_padding(header[0])


def repack(template, kernel, cmdline=None):
    header = boot_header(template)
    ramdisk_and_trailer = template[ramdisk_offset(header):]
    new_header = bytearray(template[:kernel_offset(header)])
    struct.pack_into("<I", new_header, KERNEL_SIZE_OFFSET, len(kernel))
    if cmdline is not None:
        encoded = cmdline.encode()
        if len(encoded) >= CMDLINE_SIZE:
            sys.exit("cmdline is longer than %d bytes" % (CMDLINE_SIZE - 1))
        new_header[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE] = encoded + b"\0" * (CMDLINE_SIZE - len(encoded))
    return b"".join([
        bytes(new_header),
        kernel,
        b"\0" * page_padding(len(kernel)),
        ramdisk_and_trailer,
    ])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--template", required=True)
    parser.add_argument("--kernel", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--cmdline")
    arguments = parser.parse_args()
    image = repack(read_image(arguments.template), read_image(arguments.kernel), arguments.cmdline)
    write_image(arguments.out, image)
    print("%s: %d bytes" % (arguments.out, len(image)))


if __name__ == "__main__":
    main()
