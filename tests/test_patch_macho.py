#!/usr/bin/env python3
"""
Unit tests for scripts/patch_whatsapp.py.
Covers both:
1. Thin 64-bit ARM64 Mach-O binaries
2. Universal (FAT) x86_64 + ARM64 Mach-O binaries
"""

import os
import struct
import tempfile
import unittest
import importlib.util

script_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "scripts", "patch_whatsapp.py"))
spec = importlib.util.spec_from_file_location("patch_whatsapp", script_path)
patch_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch_module)


def build_thin_macho(cputype, total_size=4096):
    header = struct.pack(
        "<8I",
        0xfeedfacf,  # MH_MAGIC_64
        cputype,
        0,
        0x2,         # MH_EXECUTE
        1,           # ncmds
        72,          # sizeofcmds
        0x00200085,
        0,
    )
    seg_body = struct.pack(
        "<2I16s4Q2I2I",
        0x19,        # LC_SEGMENT_64
        72,
        b"__PAGEZERO\x00\x00\x00\x00\x00\x00",
        0,
        0x100000000,
        0,
        0,
        0,
        0,
        0,
        0,
    )
    padding = b"\x00" * (total_size - len(header) - len(seg_body))
    return header + seg_body + padding


class TestMachOPatcher(unittest.TestCase):
    def setUp(self):
        self.created_files = []

    def tearDown(self):
        for p in self.created_files:
            if os.path.exists(p):
                os.remove(p)

    def _make_temp(self, content):
        tf = tempfile.NamedTemporaryFile(delete=False, suffix=".macho")
        tf.write(content)
        tf.close()
        self.created_files.append(tf.name)
        return tf.name

    def test_thin_arm64_injection_and_idempotency(self):
        path = self._make_temp(build_thin_macho(0x0100000c))
        dylib = "@executable_path/../Frameworks/libwatusimac.dylib"

        self.assertTrue(patch_module.patch_macho(path, dylib))
        with open(path, "rb") as f:
            ncmds, sizeofcmds = struct.unpack("<2I", f.read(24)[16:24])
            self.assertEqual(ncmds, 2)
            self.assertGreater(sizeofcmds, 72)

        # Idempotent second run
        self.assertTrue(patch_module.patch_macho(path, dylib))
        with open(path, "rb") as f:
            ncmds2 = struct.unpack("<I", f.read(20)[16:20])[0]
            self.assertEqual(ncmds2, 2)

    def test_universal_fat_arm64_injection(self):
        slice_x86 = build_thin_macho(0x01000007, 4096)
        slice_arm = build_thin_macho(0x0100000c, 4096)

        # FAT header (8 bytes) + 2 fat_arch entries (40 bytes), padded to 4096
        fat_header = struct.pack(">2I", 0xcafebabe, 2)
        arch1 = struct.pack(">5I", 0x01000007, 3, 4096, len(slice_x86), 12)
        arch2 = struct.pack(">5I", 0x0100000c, 0, 8192, len(slice_arm), 12)
        pad = b"\x00" * (4096 - len(fat_header) - len(arch1) - len(arch2))

        path = self._make_temp(fat_header + arch1 + arch2 + pad + slice_x86 + slice_arm)
        dylib = "@executable_path/../Frameworks/libwatusimac.dylib"

        self.assertTrue(patch_module.patch_macho(path, dylib, arm64_only=True))

        with open(path, "rb") as f:
            # x86_64 slice untouched (ncmds == 1)
            f.seek(4096 + 16)
            self.assertEqual(struct.unpack("<I", f.read(4))[0], 1)
            # arm64 slice patched (ncmds == 2)
            f.seek(8192 + 16)
            self.assertEqual(struct.unpack("<I", f.read(4))[0], 2)

        # Idempotent second run on Universal binary
        self.assertTrue(patch_module.patch_macho(path, dylib, arm64_only=True))
        with open(path, "rb") as f:
            f.seek(8192 + 16)
            self.assertEqual(struct.unpack("<I", f.read(4))[0], 2)


if __name__ == "__main__":
    unittest.main()
