#!/usr/bin/env python3
"""Generate ucd_data.ml from the four pinned Unicode 17.0 UCD inputs."""

import functools
import hashlib
import sys
from pathlib import Path


SOURCES = {
    "UnicodeData": "2e1efc1dcb59c575eedf5ccae60f95229f706ee6d031835247d843c11d96470c",
    "SpecialCasing": "efc25faf19de21b92c1194c111c932e03d2a5eaf18194e33f1156e96de4c9588",
    "DerivedCoreProperties": "24c7fed1195c482faaefd5c1e7eb821c5ee1fb6de07ecdbaa64b56a99da22c08",
    "CaseFolding": "ff8d8fefbf123574205085d6714c36149eb946d717a0c585c27f0f4ef58c4183",
}


def records(directory, name):
    path = directory / (name + ".txt")
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != SOURCES[name]:
        raise ValueError(f"{path}: expected the pinned Unicode 17.0 input")
    for line in raw.decode("utf-8").splitlines():
        record = line.split("#", 1)[0].strip()
        if record:
            yield [part.strip() for part in record.split(";")]


def code_points(value):
    return tuple(int(raw, 16) for raw in value.split())


def integer(value, width):
    return value.to_bytes(width, "little")


def mapping_tables(mappings):
    index, values = bytearray(), bytearray()
    for code, replacement in sorted(mappings.items()):
        index += integer(code, 3)
        index += integer(len(values) // 3, 2)
        index += integer(len(replacement), 1)
        for target in replacement:
            values += integer(target, 3)
    return index, values


def ranges(properties):
    result = []
    for code, value in sorted(properties.items()):
        if result and result[-1][1] == code and result[-1][2] == value:
            start, _, _ = result[-1]
            result[-1] = (start, code + 1, value)
        else:
            result.append((code, code + 1, value))
    return b"".join(
        integer(start, 3) + integer(end, 3) + integer(value, 1)
        for start, end, value in result
    )


def hangul(code):
    s_index = code - 0xAC00
    if not 0 <= s_index < 11172:
        return None
    leading = 0x1100 + s_index // 588
    vowel = 0x1161 + (s_index % 588) // 28
    trailing = s_index % 28
    return (leading, vowel, 0x11A7 + trailing) if trailing else (leading, vowel)


def tables(directory):
    decomposition, combining, lowercase, uppercase = {}, {}, {}, {}
    for fields in records(directory, "UnicodeData"):
        code = int(fields[0], 16)
        if fields[3] != "0":
            if fields[1].endswith(("First>", "Last>")):
                raise ValueError("Unexpected combining class on a UnicodeData range")
            combining[code] = int(fields[3])
        mapping = fields[5]
        if mapping:
            if mapping.startswith("<"):
                mapping = mapping.split(" ", 1)[1]
            decomposition[code] = code_points(mapping)
        if fields[12]:
            uppercase[code] = code_points(fields[12])
        if fields[13]:
            lowercase[code] = code_points(fields[13])

    for fields in records(directory, "SpecialCasing"):
        if not fields[4]:
            code, replacement = int(fields[0], 16), code_points(fields[1])
            if replacement != (code,):
                lowercase[code] = replacement
            replacement = code_points(fields[3])
            if replacement == (code,):
                uppercase.pop(code, None)
            else:
                uppercase[code] = replacement

    case_context = {}
    for fields in records(directory, "DerivedCoreProperties"):
        if fields[1] not in ("Cased", "Case_Ignorable"):
            continue
        bounds = fields[0].split("..")
        start, end = int(bounds[0], 16), int(bounds[-1], 16)
        flag = 1 if fields[1] == "Cased" else 2
        for code in range(start, end + 1):
            case_context[code] = max(flag, case_context.get(code, 0))

    fold = {}
    for fields in records(directory, "CaseFolding"):
        if fields[1] in ("C", "S"):
            (target,) = code_points(fields[2])
            fold[int(fields[0], 16)] = target

    @functools.cache
    def expand(code):
        parts = decomposition.get(code) or hangul(code)
        return (code,) if parts is None else tuple(
            expanded for part in parts for expanded in expand(part)
        )

    nfkd_index, nfkd_values = mapping_tables(
        {code: expand(code) for code in decomposition}
    )
    lowercase_index, lowercase_values = mapping_tables(lowercase)
    uppercase_index, uppercase_values = mapping_tables(uppercase)
    return {
        "nfkd_index": nfkd_index,
        "nfkd_values": nfkd_values,
        "combining": ranges(combining),
        "lowercase_index": lowercase_index,
        "lowercase_values": lowercase_values,
        "uppercase_index": uppercase_index,
        "uppercase_values": uppercase_values,
        "case_context": ranges(case_context),
        "simple_fold": b"".join(
            integer(code, 3) + integer(target, 3)
            for code, target in sorted(fold.items())
        ),
    }


def emit(tables_by_name):
    print("(* Generated from Unicode 17.0 by tools/generate_data.py. See LICENSE.unicode. *)")
    for name, data in tables_by_name.items():
        print(f"\nlet {name} =")
        rows = [
            "".join(f"\\x{byte:02x}" for byte in data[start : start + 18])
            for start in range(0, len(data), 18)
        ]
        print('  "' + "\\\n   ".join(rows) + '"')


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: generate_data.py <directory containing UCD files>")
    emit(tables(Path(sys.argv[1])))
