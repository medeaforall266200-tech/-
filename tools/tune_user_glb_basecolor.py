"""Tune only the embedded base-color PNGs in derived user GLBs.

Offline usage from the project root:
  python3 tools/tune_user_glb_basecolor.py tune assets/egypt_art/user_uploads /tmp/user_glb_b_tuned
  python3 tools/tune_user_glb_basecolor.py verify /tmp/user_glb_b_tuned

The tool processes the three model_b_guard_* GLBs, applies an sRGB-channel
power curve (gamma 0.75) to RGB, preserves alpha and the metallic/roughness map,
and writes new GLBs to a separate destination directory. It refuses to tune a
file twice. It never modifies the two original user uploads.
"""
from __future__ import annotations

import argparse
import io
import json
import math
import struct
from pathlib import Path

from PIL import Image, ImageStat

FILES = (
    "model_b_guard_1_rigged.glb",
    "model_b_guard_2_rigged.glb",
    "model_b_guard_3_rigged.glb",
)
GAMMA = 0.75
GLB_MAGIC = 0x46546C67
JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942


def parse_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError(f"Too short to be GLB: {path}")
    magic, version, total_length = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC or version != 2 or total_length != len(data):
        raise ValueError(f"Invalid GLB v2 header: {path}")
    cursor = 12
    gltf = None
    binary = None
    chunk_types = []
    while cursor < total_length:
        chunk_length, chunk_type = struct.unpack_from("<II", data, cursor)
        cursor += 8
        chunk = data[cursor:cursor + chunk_length]
        if len(chunk) != chunk_length:
            raise ValueError(f"Truncated GLB chunk: {path}")
        cursor += chunk_length
        chunk_types.append(chunk_type)
        if chunk_type == JSON_CHUNK:
            gltf = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
        elif chunk_type == BIN_CHUNK:
            binary = chunk
    if gltf is None or binary is None or chunk_types.count(JSON_CHUNK) != 1 or chunk_types.count(BIN_CHUNK) != 1:
        raise ValueError(f"Expected one JSON and one BIN chunk: {path}")
    if len(chunk_types) != 2:
        raise ValueError(f"Refusing to rewrite a GLB with unexpected extra chunks: {path}")
    return gltf, binary


def pack_glb(gltf: dict, binary: bytes) -> bytes:
    gltf_bytes = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    gltf_bytes += b" " * ((-len(gltf_bytes)) % 4)
    padded_binary = binary + b"\0" * ((-len(binary)) % 4)
    chunks = struct.pack("<II", len(gltf_bytes), JSON_CHUNK) + gltf_bytes
    chunks += struct.pack("<II", len(padded_binary), BIN_CHUNK) + padded_binary
    total_length = 12 + len(chunks)
    return struct.pack("<III", GLB_MAGIC, 2, total_length) + chunks


def basecolor_image_index(gltf: dict) -> int:
    material = gltf["materials"][0]
    texture_index = material["pbrMetallicRoughness"]["baseColorTexture"]["index"]
    return gltf["textures"][texture_index]["source"]


def embedded_image(gltf: dict, binary: bytes, image_index: int) -> tuple[dict, dict, bytes]:
    image = gltf["images"][image_index]
    if image.get("mimeType") != "image/png":
        raise ValueError(f"Expected embedded PNG image, got {image.get('mimeType')}")
    view = gltf["bufferViews"][image["bufferView"]]
    if view.get("buffer", 0) != 0:
        raise ValueError("Expected embedded image in GLB buffer 0")
    start = int(view.get("byteOffset", 0))
    end = start + int(view["byteLength"])
    payload = binary[start:end]
    if not payload.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("Image bufferView does not contain a PNG")
    return image, view, payload


def visible_rgb_mean(image: Image.Image) -> list[float]:
    rgba = image.convert("RGBA")
    alpha = rgba.getchannel("A")
    mask = alpha.point([255 if value > 8 else 0 for value in range(256)])
    rgb = rgba.convert("RGB")
    # Mean only over texels used as visible color; transparent atlas background is excluded.
    count = mask.histogram()[255]
    if count == 0:
        raise ValueError("Base-color image contains no visible texels")
    means = []
    for channel in rgb.split():
        histogram = channel.histogram(mask)
        means.append(round(sum(value * amount for value, amount in enumerate(histogram)) / count, 2))
    return means


def tune_one(source: Path, destination: Path) -> dict:
    gltf, binary = parse_glb(source)
    image_index = basecolor_image_index(gltf)
    image, view, original_png = embedded_image(gltf, binary, image_index)
    if image.get("extras", {}).get("local_basecolor_gamma_adjustment"):
        raise ValueError(f"Refusing to apply a second tone adjustment: {source}")
    source_image = Image.open(io.BytesIO(original_png))
    if source_image.size != (1024, 1024):
        raise ValueError(f"Unexpected base-color dimensions in {source}: {source_image.size}")
    before_mean = visible_rgb_mean(source_image)
    source_mode = source_image.mode
    if source_mode not in ("RGB", "RGBA"):
        source_image = source_image.convert("RGBA" if "A" in source_image.getbands() else "RGB")
    lut = [round(255 * ((value / 255.0) ** GAMMA)) for value in range(256)]
    channels = list(source_image.split())
    rgb_channels = [channel.point(lut) for channel in channels[:3]]
    tuned = Image.merge(source_image.mode, rgb_channels + channels[3:])
    after_mean = visible_rgb_mean(tuned)
    if not all(after > before for after, before in zip(after_mean, before_mean)):
        raise ValueError(f"Tone curve did not brighten every visible RGB channel: {before_mean} -> {after_mean}")
    encoded = io.BytesIO()
    tuned.save(encoded, format="PNG", compress_level=6)
    new_png = encoded.getvalue()

    old_start = int(view.get("byteOffset", 0))
    old_end = old_start + int(view["byteLength"])
    if old_start % 4 != 0:
        raise ValueError(f"Image bufferView is not 4-byte aligned: {source}")
    next_offset_padding = (-len(new_png)) % 4
    replacement = new_png + b"\0" * next_offset_padding
    new_binary = binary[:old_start] + replacement + binary[old_end:]
    delta = len(replacement) - (old_end - old_start)
    view["byteLength"] = len(new_png)
    for other_view in gltf.get("bufferViews", []):
        if other_view is view or other_view.get("buffer", 0) != 0:
            continue
        other_start = int(other_view.get("byteOffset", 0))
        other_end = other_start + int(other_view["byteLength"])
        if other_start >= old_end:
            other_view["byteOffset"] = other_start + delta
        elif other_end > old_start:
            raise ValueError(f"Unexpected overlapping bufferView while tuning {source}")
    gltf["buffers"][0]["byteLength"] = len(new_binary)
    adjustment = {
        "method": "sRGB channel power curve; output=round(255*(input/255)^gamma)",
        "gamma": GAMMA,
        "source_mode": source_mode,
        "alpha_preserved": True,
        "visible_rgb_mean_before": before_mean,
        "visible_rgb_mean_after": after_mean,
        "resolution": [1024, 1024],
        "metallic_roughness_image_unchanged": True,
        "scope": "derived project GLBs only; original uploaded GLBs remain unchanged",
    }
    image.setdefault("extras", {})["local_basecolor_gamma_adjustment"] = adjustment
    gltf.setdefault("asset", {}).setdefault("extras", {})["local_basecolor_gamma_adjustment"] = adjustment
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(pack_glb(gltf, new_binary))
    return {"file": source.name, "before": before_mean, "after": after_mean, "source_bytes": source.stat().st_size, "output_bytes": destination.stat().st_size}


def verify_one(path: Path) -> dict:
    gltf, binary = parse_glb(path)
    image_index = basecolor_image_index(gltf)
    image, _, payload = embedded_image(gltf, binary, image_index)
    adjustment = image.get("extras", {}).get("local_basecolor_gamma_adjustment", {})
    if not adjustment or float(adjustment.get("gamma", 0)) != GAMMA:
        raise ValueError(f"Missing expected gamma marker: {path}")
    actual = visible_rgb_mean(Image.open(io.BytesIO(payload)))
    recorded = adjustment.get("visible_rgb_mean_after", [])
    if len(recorded) != 3 or any(abs(float(a) - float(b)) > 0.02 for a, b in zip(actual, recorded)):
        raise ValueError(f"Embedded base-color mean does not match its audit metadata: {path}")
    if adjustment.get("alpha_preserved") is not True or adjustment.get("metallic_roughness_image_unchanged") is not True:
        raise ValueError(f"Texture preservation metadata is missing: {path}")
    return {"file": path.name, "gamma": GAMMA, "visible_rgb_mean": actual, "bytes": path.stat().st_size}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    tune_parser = commands.add_parser("tune", help="write brighter derived GLBs to a separate directory")
    tune_parser.add_argument("input_dir", type=Path)
    tune_parser.add_argument("output_dir", type=Path)
    verify_parser = commands.add_parser("verify", help="verify already-tuned GLBs and recorded metadata")
    verify_parser.add_argument("glb_dir", type=Path)
    args = parser.parse_args()
    if args.command == "tune":
        if args.input_dir.resolve() == args.output_dir.resolve():
            parser.error("input and output directories must differ; preserve source-derived GLBs")
        results = [tune_one(args.input_dir / name, args.output_dir / name) for name in FILES]
        print("USER_GLB_BASECOLOR_TUNE=PASS gamma=0.75")
    else:
        results = [verify_one(args.glb_dir / name) for name in FILES]
        print("USER_GLB_BASECOLOR_VERIFY=PASS gamma=0.75")
    for result in results:
        print(json.dumps(result, ensure_ascii=False, sort_keys=True))


if __name__ == "__main__":
    main()
