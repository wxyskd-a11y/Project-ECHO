#!/usr/bin/env python3
"""
Pure-Python spec-compliant Adobe Photoshop PSD (Version 1, 8-bit RGB) multi-layer writer
with folder groups (lsct), Unicode layer names (luni), PackBits RLE compression,
and composite merged image — engineered specifically for Live2D Cubism 5.3 PSD import.
"""
from __future__ import annotations

import struct
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable
import numpy as np


@dataclass
class PsdLayer:
    name: str
    rgba: np.ndarray | None = None  # HxWx4 uint8 (cropped to bbox or full canvas)
    top: int = 0
    left: int = 0
    visible: bool = True
    opacity: int = 255
    kind: str = "layer"  # "layer" | "group_open" | "group_close"


def packbits_encode(row: bytes) -> bytes:
    """Adobe PackBits RLE encoder for one scanline."""
    n = len(row)
    if n == 0:
        return b""
    out = bytearray()
    i = 0
    while i < n:
        # Check for run of >= 3 identical bytes
        run = 1
        while i + run < n and run < 128 and row[i + run] == row[i]:
            run += 1
        if run >= 3:
            out.append((257 - run) & 0xFF)
            out.append(row[i])
            i += run
        else:
            start = i
            i += run
            while i < n and (i - start) < 128:
                # Peek if next 3 bytes form a run
                if i + 2 < n and row[i] == row[i + 1] == row[i + 2]:
                    break
                i += 1
            lit_len = i - start
            out.append((lit_len - 1) & 0xFF)
            out.extend(row[start:i])
    return bytes(out)


def encode_rle_plane(plane: np.ndarray) -> bytes:
    """Encode a 2D uint8 plane with PSD PackBits (compression=1 + 2-byte row lengths + data)."""
    h, w = plane.shape
    if h == 0 or w == 0:
        return struct.pack(">H", 0)
    rows = [packbits_encode(plane[y].tobytes()) for y in range(h)]
    counts = b"".join(struct.pack(">H", len(r)) for r in rows)
    return struct.pack(">H", 1) + counts + b"".join(rows)


def _pascal_name(name: str) -> bytes:
    raw = name.encode("ascii", errors="replace")[:255]
    chunk = bytes([len(raw)]) + raw
    pad = (4 - (len(chunk) % 4)) % 4
    return chunk + b"\x00" * pad


def _tagged_block(key: bytes, data: bytes) -> bytes:
    assert len(key) == 4
    pad = len(data) % 2
    return b"8BIM" + key + struct.pack(">I", len(data)) + data + (b"\x00" * pad)


def _luni_block(name: str) -> bytes:
    utf16 = name.encode("utf-16-be")
    data = struct.pack(">I", len(name)) + utf16
    return _tagged_block(b"luni", data)


def _lsct_block(section_type: int) -> bytes:
    # 1 = open folder, 2 = closed folder, 3 = bounding section divider (group close)
    data = struct.pack(">I4s4s", section_type, b"8BIM", b"pass")
    return _tagged_block(b"lsct", data)


def write_psd(
    path: Path | str,
    width: int,
    height: int,
    items: list[PsdLayer],
    composite_rgba: np.ndarray | None = None,
) -> dict:
    """
    Write a standard RGB 8-bit multi-layer PSD file.
    `items` must be ordered bottom-to-top (Photoshop & Cubism draw order: index 0 is bottommost,
    last item is topmost). For a group folder containing [child1, child2] (bottom to top),
    emit: PsdLayer("</Layer group>", kind="group_close"), child1, child2, PsdLayer("PartName", kind="group_open").
    """
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)

    # Prepare layer records and channel image data
    records = bytearray()
    channel_blobs = bytearray()

    for item in items:
        if item.kind in ("group_open", "group_close"):
            top = left = bottom = right = 0
            ch_data = [
                (-1, struct.pack(">H", 0)),
                (0, struct.pack(">H", 0)),
                (1, struct.pack(">H", 0)),
                (2, struct.pack(">H", 0)),
            ]
            flags = 0x00 if item.visible else 0x02
            extra_blocks = _luni_block(item.name) + _lsct_block(1 if item.kind == "group_open" else 3)
        else:
            assert item.rgba is not None and item.rgba.ndim == 3 and item.rgba.shape[2] == 4
            lh, lw = item.rgba.shape[:2]
            top, left = int(item.top), int(item.left)
            bottom, right = top + lh, left + lw
            ch_data = [
                (-1, encode_rle_plane(item.rgba[:, :, 3])),
                (0, encode_rle_plane(item.rgba[:, :, 0])),
                (1, encode_rle_plane(item.rgba[:, :, 1])),
                (2, encode_rle_plane(item.rgba[:, :, 2])),
            ]
            flags = 0x00 if item.visible else 0x02
            extra_blocks = _luni_block(item.name)

        records.extend(struct.pack(">iiiiH", top, left, bottom, right, len(ch_data)))
        for ch_id, blob in ch_data:
            records.extend(struct.pack(">hI", ch_id, len(blob)))
            channel_blobs.extend(blob)

        # Blend mode signature '8BIM', key 'norm', opacity, clipping=0, flags, filler=0
        records.extend(struct.pack(">4s4sBBBB", b"8BIM", b"norm", int(item.opacity), 0, flags, 0))

        # Extra data field: mask(4)=0, blending ranges(4)=0, pascal name, tagged blocks
        pname = _pascal_name(item.name)
        extra = struct.pack(">II", 0, 0) + pname + extra_blocks
        records.extend(struct.pack(">I", len(extra)))
        records.extend(extra)

    # Layer info section: layer count (negative => first alpha channel is merged transparency) + records + channel data
    layer_info_body = struct.pack(">h", -len(items)) + bytes(records) + bytes(channel_blobs)
    if len(layer_info_body) % 2 == 1:
        layer_info_body += b"\x00"

    # Layer and Mask Information Section: layer_info + global_layer_mask_info(0)
    layer_and_mask = struct.pack(">I", len(layer_info_body)) + layer_info_body + struct.pack(">I", 0)

    # Composite merged image (4 channels RGBA for transparency preview)
    if composite_rgba is None:
        comp = np.zeros((height, width, 4), dtype=np.uint8)
    else:
        comp = composite_rgba
        assert comp.shape == (height, width, 4)

    # Composite image data uses compression=1 (PackBits RLE) with all row byte-counts first, then all scanlines
    all_rows: list[bytes] = []
    for ch_idx in (0, 1, 2, 3):
        plane = comp[:, :, ch_idx]
        for y in range(height):
            all_rows.append(packbits_encode(plane[y].tobytes()))
    comp_counts = b"".join(struct.pack(">H", len(r)) for r in all_rows)
    comp_section = struct.pack(">H", 1) + comp_counts + b"".join(all_rows)

    # File Header Section (26 bytes): '8BPS', version=1, 6 zero bytes, channels=4 (RGBA), H, W, depth=8, mode=3 (RGB)
    header = struct.pack(">4sH6sHIIHH", b"8BPS", 1, b"\x00" * 6, 4, height, width, 8, 3)
    color_mode = struct.pack(">I", 0)
    # Image Resources: include basic resolution info (72 DPI) for Photoshop/Cubism friendliness
    res_data = struct.pack(">IHHIHH", 72 << 16, 1, 2, 72 << 16, 1, 2)
    res_block = b"8BIM" + struct.pack(">H", 0x03ED) + b"\x00\x00" + struct.pack(">I", len(res_data)) + res_data
    image_resources = struct.pack(">I", len(res_block)) + res_block

    psd_bytes = (
        header
        + color_mode
        + image_resources
        + struct.pack(">I", len(layer_and_mask))
        + layer_and_mask
        + comp_section
    )
    path.write_bytes(psd_bytes)
    return validate_psd(path)


def validate_psd(path: Path | str) -> dict:
    """Strict binary parser to verify header, layer count, group nesting, and bounds."""
    data = Path(path).read_bytes()
    pos = 0
    sig, ver, _res, ch, h, w, depth, mode = struct.unpack_from(">4sH6sHIIHH", data, pos)
    pos += 26
    assert sig == b"8BPS" and ver == 1 and depth == 8 and mode == 3, "Invalid PSD header"

    cm_len = struct.unpack_from(">I", data, pos)[0]
    pos += 4 + cm_len
    ir_len = struct.unpack_from(">I", data, pos)[0]
    pos += 4 + ir_len
    lm_len = struct.unpack_from(">I", data, pos)[0]
    lm_end = pos + 4 + lm_len
    pos += 4

    li_len = struct.unpack_from(">I", data, pos)[0]
    pos += 4
    layer_count_raw = struct.unpack_from(">h", data, pos)[0]
    pos += 2
    layer_count = abs(layer_count_raw)

    names = []
    groups = 0
    group_balance = 0
    total_ch_bytes = 0
    for _ in range(layer_count):
        top, left, bottom, right, nch = struct.unpack_from(">iiiiH", data, pos)
        pos += 18
        for _c in range(nch):
            _cid, clen = struct.unpack_from(">hI", data, pos)
            pos += 6
            total_ch_bytes += clen
        bsig, _bkey, _op, _clip, _flags, _fill = struct.unpack_from(">4s4sBBBB", data, pos)
        assert bsig == b"8BIM", "Bad layer blend signature"
        pos += 12
        extra_len = struct.unpack_from(">I", data, pos)[0]
        extra_start = pos + 4
        extra_end = extra_start + extra_len
        # Parse pascal name and blocks
        p = extra_start
        mlen = struct.unpack_from(">I", data, p)[0]; p += 4 + mlen
        blen = struct.unpack_from(">I", data, p)[0]; p += 4 + blen
        nlen = data[p]; p += 1
        pname = data[p:p + nlen].decode("ascii", errors="replace")
        p += nlen
        pad = (4 - ((nlen + 1) % 4)) % 4
        p += pad
        uname = pname
        sec_type = 0
        while p + 12 <= extra_end:
            tsig, tkey, tlen = struct.unpack_from(">4s4sI", data, p)
            p += 12
            if tsig != b"8BIM":
                break
            tdata = data[p:p + tlen]
            p += tlen + (tlen % 2)
            if tkey == b"luni" and len(tdata) >= 4:
                ulen = struct.unpack_from(">I", tdata, 0)[0]
                uname = tdata[4:4 + ulen * 2].decode("utf-16-be", errors="replace")
            elif tkey == b"lsct" and len(tdata) >= 4:
                sec_type = struct.unpack_from(">I", tdata, 0)[0]
        if sec_type == 3:
            group_balance += 1
        elif sec_type in (1, 2):
            group_balance -= 1
            groups += 1
        names.append(uname)
        pos = extra_end

    assert group_balance == 0, f"Unbalanced PSD layer groups: {group_balance}"
    assert pos + total_ch_bytes <= lm_end, "Channel data overflows layer section"
    # Verify composite section starts at lm_end
    comp_flag = struct.unpack_from(">H", data, lm_end)[0]
    assert comp_flag in (0, 1), f"Invalid composite compression flag {comp_flag}"
    return {
        "valid": True,
        "width": w,
        "height": h,
        "channels": ch,
        "layer_records": layer_count,
        "groups": groups,
        "art_layers": layer_count - groups * 2,
        "bytes": len(data),
    }


if __name__ == "__main__":
    # Self-test round trip
    import tempfile
    img = np.zeros((16, 16, 4), dtype=np.uint8)
    img[2:14, 2:14] = [200, 180, 255, 255]
    with tempfile.TemporaryDirectory() as td:
        out = Path(td) / "test.psd"
        info = write_psd(out, 32, 32, [
            PsdLayer("</Layer group>", kind="group_close"),
            PsdLayer("TestLayer", rgba=img, top=4, left=4),
            PsdLayer("PartTest", kind="group_open"),
        ])
        print("PSD writer self-test OK:", info)
