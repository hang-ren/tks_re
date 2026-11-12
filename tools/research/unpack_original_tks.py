#!/usr/bin/env python3
"""Reproduce the original TKS loader's method-2 decoder without execution.

Source: original_tks_rea records for 401000/4010AA/4011E6/40177E,
401E3F, 402539, 402618, 402813 and 406139. No 2013 bytes are used.
The default extracts the first block stream. --loader-chain also reconstructs
the observed original text-restoration path for static analysis, never execution.
"""

import argparse
import binascii
from bisect import bisect_right
import hashlib
import json
from pathlib import Path
import struct

ORIGINAL_SHA256 = "aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a"
BLOCK_LIMIT = 0x10000
U32 = 0xFFFFFFFF


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


class TksCipher:
    """403C7B/40420E/4042C3/4043E4: seeded-S-box Blowfish variant."""

    def __init__(self, key: bytes, seed: int):
        if not key:
            raise ValueError("empty loader cipher key")
        self.p = [0x243F6A88, 0x85A308D3, 0x13198A2E, 0x03707344,
                  0xA4093822, 0x299F31D0, 0x082EFA98, 0xEC4E6C89,
                  0x452821E6, 0x38D01377, 0xBE5466CF, 0x34E90C6C,
                  0xC0AC29B7, 0xC97C50DD, 0x3F84D5B5, 0xB5470917,
                  0x9216D5D9, 0x8979FB1B]
        self.s = []
        # Original constants at 40C1C0/4/8: 100000000 / 10000 / 31415821.
        for _ in range(1024):
            word = 0
            for _ in range(4):
                seed = (seed * 31415821 + 1) % 100000000
                word = (word << 8) | ((seed // 10000) * 256 // 10000)
            self.s.append(word)
        position = 0
        for index in range(18):
            word = 0
            for _ in range(4):
                value = key[position]
                position = (position + 1) % len(key)
                # MOVSX in 403C7B sign-extends each key byte before OR.
                word = ((word << 8) | (value if value < 128 else value - 256)) & U32
            self.p[index] ^= word
        left = right = 0
        for index in range(0, 18, 2):
            left, right = self.encrypt_pair(left, right)
            self.p[index:index + 2] = [left, right]
        for index in range(0, 1024, 2):
            left, right = self.encrypt_pair(left, right)
            self.s[index:index + 2] = [left, right]

    def f(self, word: int) -> int:
        value = (self.s[word >> 24] + self.s[256 + (word >> 16 & 255)]) & U32
        return ((value ^ self.s[512 + (word >> 8 & 255)])
                + self.s[768 + (word & 255)]) & U32

    def encrypt_pair(self, left: int, right: int) -> tuple[int, int]:
        for index in range(16):
            value = left ^ self.p[index]
            left, right = self.f(value) ^ right, value
        return right ^ self.p[17], left ^ self.p[16]

    def decrypt(self, data: bytes) -> bytes:
        output = bytearray(data)
        # 40438B deliberately leaves the last incomplete eight-byte block alone.
        for offset in range(0, len(data) // 8 * 8, 8):
            left, right = struct.unpack_from("<II", data, offset)
            for index in range(17, 1, -1):
                value = left ^ self.p[index]
                left, right = self.f(value) ^ right, value
            struct.pack_into("<II", output, offset, right ^ self.p[0], left ^ self.p[1])
        return bytes(output)


def program_information(data: bytes, config_key: int) -> tuple[int, dict]:
    """100026CA + DEFAULT path 10003F9B -> 1000301A; no registry access."""
    position = 2

    def string() -> bytes:
        nonlocal position
        if position + 2 > len(data):
            raise ValueError("truncated program-information string length")
        size = struct.unpack_from("<H", data, position)[0]
        position += 2
        if position + size > len(data):
            raise ValueError("truncated program-information string")
        value = data[position:position + size]
        position += size
        return value

    name = string()
    while True:
        if position + 8 > len(data):
            raise ValueError("program-information pair terminator missing")
        pair = struct.unpack_from("<II", data, position)
        position += 8
        if pair == (0, 0):
            break
    for _ in range(44):
        string()
    encrypted_records_offset = position
    # 404EF4 is reflected CRC32 initialized with FFFFFFFF, without final XOR.
    default_crc = binascii.crc32(b"DEFAULT") ^ U32
    seed = default_crc ^ config_key
    words = []
    value = 0
    for _ in range(14):
        value = (((value >> 2) | (value << 30)) & U32) ^ seed
        words.append(value)
    cipher = TksCipher(struct.pack("<14I", *words), 0x31415921)
    while position + 4 <= len(data):
        size = struct.unpack_from("<I", data, position)[0]
        position += 4
        if not size:
            break
        if size < 8 or position + size > len(data):
            raise ValueError("invalid encrypted program-information record")
        record = data[position:position + size]
        position += size
        for _ in range(1000):
            record = cipher.decrypt(record)
        key, complement = struct.unpack_from("<II", record)
        if key == complement ^ U32:
            return key, {"name": name.decode("ascii"), "mode": data[0] & 3,
                         "encrypted_records_offset": hex(encrypted_records_offset),
                         "default_crc32_raw": hex(default_crc),
                         "record_size": size, "record_sha256": digest(record),
                         "complement_verified": True, "payload_key": hex(key)}
    raise ValueError("DEFAULT record did not pass original key/complement check")


class BitReader:
    def __init__(self, data: bytes):
        self.data = data
        self.position = 0

    def bit(self) -> int:
        if self.position >= len(self.data) * 8:
            raise ValueError("arithmetic input exhausted")
        value = (self.data[self.position // 8] >> (7 - self.position % 8)) & 1
        self.position += 1
        return value


def arithmetic_decode(data: bytes) -> tuple[bytes, int]:
    bits = BitReader(data)
    code = 0
    for _ in range(16):
        code = code * 2 + bits.bit()
    low, high = 0, 0xFFFF
    frequencies = [1] * 258
    symbols = list(range(258))
    cumulative = list(range(1, 259))

    def symbol() -> int:
        nonlocal code, low, high, cumulative
        # 40177E renormalizes before selecting each symbol.
        while True:
            if low >= 0x8000 or high < 0x8000:
                low = (low * 2) & 0xFFFF
                high = (high * 2 + 1) & 0xFFFF
                code = (code * 2 + bits.bit()) & 0xFFFF
            elif low >= 0x4000 and high <= 0xBFFF:
                low = (low * 2 - 0x8000) & 0xFFFF
                high = (high * 2 + 0x8001) & 0xFFFF
                code = (code * 2 + 0x8000 + bits.bit()) & 0xFFFF
            else:
                break
        width = high - low + 1
        total = cumulative[-1]
        scaled = ((code - low + 1) * total - 1) // width
        if not 0 <= scaled < total:
            raise ValueError("invalid arithmetic interval")
        index = bisect_right(cumulative, scaled)
        value = symbols[index]
        high = low - 1 + cumulative[index] * width // total
        low += (cumulative[index - 1] if index else 0) * width // total
        # 4011E6: increment, move right past strictly smaller frequencies,
        # and halve all frequencies (rounding up) when total reaches 3FFF.
        frequency = frequencies.pop(index) + 1
        symbols.pop(index)
        while index < len(frequencies) and frequencies[index] < frequency:
            index += 1
        frequencies.insert(index, frequency)
        symbols.insert(index, value)
        if total + 1 == 0x3FFF:
            frequencies[:] = [(frequency + 1) // 2 for frequency in frequencies]
        cumulative = []
        total = 0
        for frequency in frequencies:
            total += frequency
            cumulative.append(total)
        return value

    output = bytearray()
    last = 0
    while len(output) < BLOCK_LIMIT:
        value = symbol()
        if value == 0x101:
            return bytes(output), bits.position
        if value == 0x100:
            count = symbol() + 8
            if len(output) + count >= BLOCK_LIMIT:
                raise ValueError("arithmetic run exceeds original scratch limit")
            output.extend(bytes([last]) * count)
        else:
            last = value
            output.append(value)
    raise ValueError("arithmetic block has no end marker")


def inverse_mtf(data: bytes) -> bytes:
    alphabet = list(range(256))
    output = bytearray()
    for index in data:
        value = alphabet.pop(index)
        output.append(value)
        alphabet.insert(0, value)
    return bytes(output)


def inverse_bwt(data: bytes) -> bytes:
    if len(data) < 5:
        raise ValueError("BWT block too short")
    primary = struct.unpack_from("<I", data)[0]
    column = data[4:]
    if primary >= len(column):
        raise ValueError("invalid BWT primary index")
    counts = [0] * 256
    for value in column:
        counts[value] += 1
    starts = [0] * 256
    for index in range(1, 256):
        starts[index] = starts[index - 1] + counts[index - 1]
    links = [0] * len(column)
    for index, value in enumerate(column):
        links[starts[value]] = index
        starts[value] += 1
    output = bytearray()
    index = primary
    for _ in column:
        output.append(column[index])
        index = links[index]
    return bytes(output)


def inverse_rle(data: bytes) -> bytes:
    if not data:
        raise ValueError("empty RLE block")
    if data[0] == 0:
        return data[1:]
    output = bytearray()
    last = 0xFF
    position = 1
    while position < len(data):
        value = data[position]
        position += 1
        if value == 0xFF:
            if position == len(data):
                raise ValueError("truncated RLE escape")
            count = data[position]
            position += 1
            if count == 0xFF:
                last = 0xFF
                output.append(last)
            else:
                output.extend(bytes([last]) * (count + 3))
        else:
            last = value
            output.append(value)
        if len(output) > BLOCK_LIMIT:
            raise ValueError("RLE output exceeds original block limit")
    return bytes(output)


def extract(data: bytes, offset: int, cipher: TksCipher | None = None) -> tuple[bytes, dict]:
    position = offset
    blocks = []
    output = bytearray()
    while True:
        if position + 4 > len(data):
            raise ValueError("truncated block header")
        header_position = position
        header = struct.unpack_from("<I", data, position)[0]
        position += 4
        size = header & 0x7FFFFFFF
        if not size:
            break
        if position + size > len(data):
            raise ValueError("truncated compressed block")
        encoded = data[position:position + size]
        position += size
        record = {"file_offset": hex(header_position), "stored_size": size,
                  "stored_sha256": digest(encoded), "uncompressed": bool(header >> 31)}
        if cipher is not None:
            encoded = cipher.decrypt(encoded)
            record["decrypted_sha256"] = digest(encoded)
        if header >> 31:
            decoded = encoded
        else:
            decoded, bit_count = arithmetic_decode(encoded)
            record["arithmetic_bits_read"] = bit_count
            for name, transform in [("arithmetic", None), ("mtf", inverse_mtf),
                                    ("bwt", inverse_bwt), ("rle", inverse_rle)]:
                if transform:
                    decoded = transform(decoded)
                record[name] = {"size": len(decoded), "sha256": digest(decoded)}
        output.extend(decoded)
        blocks.append(record)
    return bytes(output), {"offset": hex(offset), "stream_end": hex(position),
                           "trailing_size": len(data) - position, "blocks": blocks}


def restore_text(data: bytes, scaffold: bytes, offset: int,
                 cipher: TksCipher) -> tuple[bytes, dict]:
    """406271 memory writes plus 405FA8 two-byte entry restoration, offline."""
    stream, report = extract(data, offset, cipher)
    destination, size, entry_word = struct.unpack_from("<IIH", stream)
    if len(stream) != size + 10:
        raise ValueError("text restoration size mismatch")
    nt = struct.unpack_from("<I", scaffold, 0x3C)[0]
    if scaffold[nt:nt + 4] != b"PE\0\0":
        raise ValueError("payload is not a PE scaffold")
    sections = struct.unpack_from("<H", scaffold, nt + 6)[0]
    optional_size = struct.unpack_from("<H", scaffold, nt + 20)[0]
    entry_rva = struct.unpack_from("<I", scaffold, nt + 24 + 16)[0]
    imagebase = struct.unpack_from("<I", scaffold, nt + 24 + 28)[0]
    section_table = nt + 24 + optional_size
    for index in range(sections):
        section = section_table + index * 40
        rva, raw_size, raw_offset = struct.unpack_from("<III", scaffold, section + 12)
        if imagebase + rva == destination and raw_size == size:
            break
    else:
        raise ValueError("restoration does not match an exact PE raw section")
    if scaffold[raw_offset:raw_offset + size] != b"X" * size:
        raise ValueError("observed text scaffold is not entirely 58 placeholders")
    output = bytearray(scaffold)
    output[raw_offset:raw_offset + size] = stream[10:]
    entry_offset = raw_offset + entry_rva - rva
    if not raw_offset <= entry_offset < raw_offset + size - 1:
        raise ValueError("entry outside restored section")
    entry_before = bytes(output[entry_offset:entry_offset + 2])
    if entry_before != b"\xEB\xFE":
        raise ValueError("original paused-entry loop not found")
    struct.pack_into("<H", output, entry_offset, entry_word)
    final, final_report = extract(data, int(report["stream_end"], 16), cipher)
    if final or final_report["trailing_size"]:
        raise ValueError("unexpected data after final original terminator")
    report.update(source_sha256=digest(data), scaffold_sha256=digest(scaffold),
                  restoration_stream_sha256=digest(stream), destination=hex(destination),
                  section_size=size, raw_offset=hex(raw_offset),
                  entry_address=hex(imagebase + entry_rva), entry_before=entry_before.hex(),
                  entry_restored=struct.pack("<H", entry_word).hex(),
                  final_terminator=final_report, output_size=len(output),
                  output_sha256=digest(output), target_executed=False,
                  scope="Offline reproduction of original .text writes and entry bytes; static analysis only.")
    return bytes(output), report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path, help="new directory; never overwrites")
    parser.add_argument("--loader-chain", action="store_true",
                        help="also decode original metadata, mode-2 splash and game payload")
    args = parser.parse_args()
    data = args.input.read_bytes()
    if digest(data) != ORIGINAL_SHA256:
        raise ValueError("input is not the documented original release")
    if args.output.exists():
        raise FileExistsError(args.output)
    decoded, report = extract(data, 0xF000)
    report.update({"source": str(args.input.resolve()), "source_sha256": digest(data),
                   "source_size": len(data), "output_sha256": digest(decoded),
                   "output_size": len(decoded), "target_executed": False,
                   "scope": "first loader block stream only; remaining overlay not interpreted"})
    args.output.mkdir(parents=True)
    (args.output / "loader_payload.bin").write_bytes(decoded)
    (args.output / "manifest.json").write_text(json.dumps(report, indent=2) + chr(10))
    if args.loader_chain:
        prefix_offset = int(report["stream_end"], 16)
        prefix = struct.unpack_from("<I", data, prefix_offset)[0]
        metadata, metadata_report = extract(data, prefix_offset + 4)
        key, information = program_information(metadata, 0x403C362E)
        metadata_report.update(source_sha256=digest(data), output_sha256=digest(metadata),
                               output_size=len(metadata), length_prefix_offset=hex(prefix_offset),
                               length_prefix_value=prefix, program_information=information,
                               target_executed=False)
        (args.output / "program_info.bin").write_bytes(metadata)
        (args.output / "program_info_manifest.json").write_text(
            json.dumps(metadata_report, indent=2) + chr(10))
        if information["mode"] != 2:
            raise ValueError("only the observed original mode-2 loader path is implemented")
        splash_prefix = int(metadata_report["stream_end"], 16)
        flags, size = struct.unpack_from("<II", data, splash_prefix)
        splash, splash_report = extract(data, splash_prefix + 8)
        if len(splash) != size or not splash.startswith(b"BM"):
            raise ValueError("original mode-2 bitmap payload mismatch")
        splash_report.update(source_sha256=digest(data), flags=hex(flags),
                             allocation_size=size, output_size=len(splash),
                             output_sha256=digest(splash), target_executed=False)
        (args.output / "loader_splash.bmp").write_bytes(splash)
        (args.output / "splash_manifest.json").write_text(
            json.dumps(splash_report, indent=2) + chr(10))
        payload, payload_report = extract(
            data, int(splash_report["stream_end"], 16),
            TksCipher(struct.pack("<I", key), 0xC7717FA1))
        payload_report.update(source_sha256=digest(data), output_sha256=digest(payload),
                              output_size=len(payload), target_executed=False,
                              scope="decrypted payload; PE/import/runtime completeness requires separate verification")
        (args.output / "game_payload.bin").write_bytes(payload)
        (args.output / "game_payload_manifest.json").write_text(
            json.dumps(payload_report, indent=2) + chr(10))
        restored, restoration_report = restore_text(
            data, payload, int(payload_report["stream_end"], 16),
            TksCipher(struct.pack("<I", key), 0xC7717FA1))
        (args.output / "game_restored.exe").write_bytes(restored)
        (args.output / "code_restore_manifest.json").write_text(
            json.dumps(restoration_report, indent=2) + chr(10))
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
