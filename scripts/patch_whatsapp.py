#!/usr/bin/env python3
"""
Zero-dependency Mach-O 64-bit LC_LOAD_DYLIB Injector.
Supports both thin 64-bit Mach-O binaries and Universal (FAT) Mach-O binaries.
"""

import sys
import struct

MH_MAGIC_64 = 0xfeedfacf
MH_CIGAM_64 = 0xcffaedfe
FAT_MAGIC = 0xcafebabe
FAT_CIGAM = 0xbebafeca
FAT_MAGIC_64 = 0xcafebabf
FAT_CIGAM_64 = 0xbfbafeca

CPU_TYPE_ARM64 = 0x0100000c
LC_LOAD_DYLIB = 0x0c
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_REQ_DYLD = 0x80000000


def _patch_slice(f, slice_offset, dylib_path):
    f.seek(slice_offset)
    data = f.read(32)
    if len(data) < 32:
        print(f"[-] Slice at {hex(slice_offset)} too small")
        return False

    magic_le = struct.unpack("<I", data[:4])[0]
    if magic_le == MH_MAGIC_64:
        endian = "<"
    elif magic_le == MH_CIGAM_64:
        endian = ">"
    else:
        print(f"[*] Skipping non-64-bit slice at {hex(slice_offset)} (magic={hex(magic_le)})")
        return True

    magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack(
        f"{endian}8I", data
    )
    print(f"[+] Mach-O 64-bit slice @ {hex(slice_offset)}: CPU={hex(cputype)}, ncmds={ncmds}, sizeofcmds={sizeofcmds}")

    f.seek(slice_offset + 32)
    commands_data = f.read(sizeofcmds)
    offset = 0
    first_section_offset = 0xFFFFFFFF

    for _ in range(ncmds):
        if offset + 8 > len(commands_data):
            break
        cmd, cmdsize = struct.unpack(f"{endian}2I", commands_data[offset:offset + 8])
        if cmdsize == 0:
            break

        if cmd == 0x19:  # LC_SEGMENT_64
            nsects = struct.unpack(f"{endian}I", commands_data[offset + 64:offset + 68])[0]
            if nsects > 0:
                sect_offset = offset + 72
                for _ in range(nsects):
                    if sect_offset + 52 <= len(commands_data):
                        s_offset = struct.unpack(f"{endian}I", commands_data[sect_offset + 48:sect_offset + 52])[0]
                        if 0 < s_offset < first_section_offset:
                            first_section_offset = s_offset
                    sect_offset += 80

        if cmd in (LC_LOAD_DYLIB, LC_LOAD_DYLIB | LC_REQ_DYLD, LC_LOAD_WEAK_DYLIB):
            name_offset = struct.unpack(f"{endian}I", commands_data[offset + 8:offset + 12])[0]
            name = commands_data[offset + name_offset:offset + cmdsize].split(b'\x00')[0].decode('utf-8', 'ignore')
            if dylib_path in name:
                print(f"[*] Slice @ {hex(slice_offset)} already loads '{dylib_path}'")
                return True

        offset += cmdsize

    dylib_bytes = dylib_path.encode('utf-8') + b'\x00'
    dylib_cmd_offset = 24
    total_cmd_size = dylib_cmd_offset + len(dylib_bytes)
    rem = total_cmd_size % 8
    if rem != 0:
        total_cmd_size += (8 - rem)
    padding = total_cmd_size - (dylib_cmd_offset + len(dylib_bytes))
    dylib_payload = dylib_bytes + (b'\x00' * padding)

    cmd_end_offset = 32 + sizeofcmds
    if first_section_offset != 0xFFFFFFFF and (cmd_end_offset + total_cmd_size) > first_section_offset:
        print(f"[-] Insufficient header padding in slice @ {hex(slice_offset)} "
              f"(need {cmd_end_offset + total_cmd_size}, first section @ {first_section_offset})")
        return False

    cmd_header = struct.pack(
        f"{endian}6I",
        LC_LOAD_DYLIB,
        total_cmd_size,
        dylib_cmd_offset,
        2,          # timestamp
        0x00010000, # current_version 1.0.0
        0x00010000  # compatibility_version 1.0.0
    )
    full_command = cmd_header + dylib_payload

    f.seek(slice_offset + cmd_end_offset)
    f.write(full_command)

    f.seek(slice_offset + 16)
    f.write(struct.pack(f"{endian}2I", ncmds + 1, sizeofcmds + total_cmd_size))

    print(f"[+] Injected LC_LOAD_DYLIB '{dylib_path}' into slice @ {hex(slice_offset)} (+{total_cmd_size} bytes)")
    return True


def patch_macho(binary_path, dylib_path, arm64_only=True):
    with open(binary_path, "r+b") as f:
        magic_bytes = f.read(4)
        if len(magic_bytes) < 4:
            print(f"[-] File too small: {binary_path}")
            return False

        magic_be = struct.unpack(">I", magic_bytes)[0]
        magic_le = struct.unpack("<I", magic_bytes)[0]

        # Thin 64-bit Mach-O
        if magic_le in (MH_MAGIC_64, MH_CIGAM_64):
            return _patch_slice(f, 0, dylib_path)

        # Universal (FAT) 32-bit header (always big-endian on disk)
        if magic_be == FAT_MAGIC or magic_le == FAT_CIGAM:
            nfat_arch = struct.unpack(">I", f.read(4))[0]
            print(f"[+] Universal (FAT) binary detected with {nfat_arch} slices")
            slices = []
            for _ in range(nfat_arch):
                cputype, cpusubtype, slice_off, slice_size, align = struct.unpack(">5I", f.read(20))
                slices.append((cputype, slice_off))

            patched_any = False
            for cputype, slice_off in slices:
                if arm64_only and cputype != CPU_TYPE_ARM64:
                    print(f"[*] Skipping non-arm64 slice (CPU={hex(cputype)})")
                    continue
                if not _patch_slice(f, slice_off, dylib_path):
                    return False
                patched_any = True

            if not patched_any:
                print("[-] No matching arm64 slice found in Universal binary")
                return False
            return True

        # Universal (FAT) 64-bit header
        if magic_be == FAT_MAGIC_64 or magic_le == FAT_CIGAM_64:
            nfat_arch = struct.unpack(">I", f.read(4))[0]
            print(f"[+] Universal (FAT64) binary detected with {nfat_arch} slices")
            slices = []
            for _ in range(nfat_arch):
                cputype, cpusubtype, slice_off, slice_size, align, _res = struct.unpack(">2I2Q2I", f.read(32))
                slices.append((cputype, slice_off))

            patched_any = False
            for cputype, slice_off in slices:
                if arm64_only and cputype != CPU_TYPE_ARM64:
                    continue
                if not _patch_slice(f, slice_off, dylib_path):
                    return False
                patched_any = True
            return patched_any

        print(f"[-] Unsupported binary format (magic={hex(magic_le)})")
        return False


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print("Usage: patch_whatsapp.py <target_binary> <dylib_path>")
        sys.exit(1)
    ok = patch_macho(sys.argv[1], sys.argv[2])
    sys.exit(0 if ok else 1)
