#!/usr/bin/env python3
import argparse
import json
import struct
import sys
from pathlib import Path

ELF_CLASS_64 = 2
ELF_DATA_LSB = 1
SECTION_HEADER = struct.Struct("<IIQQQQIIQQ")
VERSION_ENTRY_SIZE = 64
VERSION_NAME_SIZE = 56
VERMAGIC_MARKER = b"vermagic="


def section_headers(data):
    if data[:4] != b"\x7fELF":
        raise ValueError("not an ELF file")
    if data[4] != ELF_CLASS_64 or data[5] != ELF_DATA_LSB:
        raise ValueError("not a 64-bit little-endian ELF")
    section_offset = struct.unpack_from("<Q", data, 0x28)[0]
    section_entry_size = struct.unpack_from("<H", data, 0x3A)[0]
    section_count = struct.unpack_from("<H", data, 0x3C)[0]
    section_name_index = struct.unpack_from("<H", data, 0x3E)[0]
    if section_offset == 0 or section_count == 0:
        raise ValueError("missing section headers")
    if section_entry_size < SECTION_HEADER.size:
        raise ValueError("invalid section header size")
    sections = []
    for index in range(section_count):
        offset = section_offset + index * section_entry_size
        fields = SECTION_HEADER.unpack_from(data, offset)
        sections.append(
            {
                "name_offset": fields[0],
                "offset": fields[4],
                "size": fields[5],
            }
        )
    if section_name_index >= len(sections):
        raise ValueError("invalid section name table")
    names = sections[section_name_index]
    name_blob = data[names["offset"] : names["offset"] + names["size"]]
    for section in sections:
        start = section["name_offset"]
        end = name_blob.find(b"\0", start)
        section["name"] = name_blob[start:end].decode("utf-8", "replace")
    return sections


def version_symbols(data, path):
    sections = section_headers(data)
    section = next((item for item in sections if item["name"] == "__versions"), None)
    if section is None:
        return {}
    blob = data[section["offset"] : section["offset"] + section["size"]]
    if len(blob) % VERSION_ENTRY_SIZE != 0:
        raise ValueError(f"{path}: unexpected __versions size {len(blob)}")
    symbols = {}
    for offset in range(0, len(blob), VERSION_ENTRY_SIZE):
        crc = struct.unpack_from("<Q", blob, offset)[0] & 0xFFFFFFFF
        raw_name = blob[offset + 8 : offset + 8 + VERSION_NAME_SIZE]
        name = raw_name.split(b"\0", 1)[0].decode("utf-8", "replace")
        if not name:
            continue
        value = f"0x{crc:08x}"
        if name in symbols and symbols[name] != value:
            raise ValueError(f"{path}: conflicting CRC for {name}")
        symbols[name] = value
    return symbols


def module_vermagic(data):
    start = data.find(VERMAGIC_MARKER)
    if start < 0:
        return None
    end = data.find(b"\0", start)
    return data[start + len(VERMAGIC_MARKER) : end].decode("utf-8", "replace")


def parse_arguments(argv):
    parser = argparse.ArgumentParser(description="Extract vendor module symbol CRCs")
    parser.add_argument("module_dir")
    parser.add_argument("--output")
    parser.add_argument("--label")
    parser.add_argument("--vermagic")
    return parser.parse_args(argv)


def main(argv):
    arguments = parse_arguments(argv)
    root = Path(arguments.module_dir)
    modules = sorted(root.rglob("*.ko"))
    if not modules:
        print(f"no .ko files under {root}", file=sys.stderr)
        return 1
    symbols = {}
    used_modules = []
    skipped = 0
    for module in modules:
        data = module.read_bytes()
        vermagic = module_vermagic(data)
        if arguments.vermagic and (vermagic is None or arguments.vermagic not in vermagic):
            skipped += 1
            continue
        try:
            entries = version_symbols(data, module)
        except ValueError as error:
            print(f"skip {module}: {error}", file=sys.stderr)
            skipped += 1
            continue
        if not entries:
            skipped += 1
            continue
        used_modules.append(module.name)
        for name, crc in entries.items():
            if name in symbols and symbols[name] != crc:
                print(f"conflicting CRC for {name} in {module}", file=sys.stderr)
                return 1
            symbols[name] = crc
    label = arguments.label or str(root)
    document = {
        "generated_from": label,
        "module_count": len(used_modules),
        "symbol_count": len(symbols),
        "symbols": dict(sorted(symbols.items())),
    }
    if skipped:
        print(f"skipped {skipped} modules", file=sys.stderr)
    output = json.dumps(document, indent=2, sort_keys=True) + "\n"
    if arguments.output:
        Path(arguments.output).write_text(output)
    else:
        sys.stdout.write(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
