#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["Pillow==13.0.0", "pydantic>=2,<3"]
# ///
# ─── How to run ───
# From the app root: uv run tool/pack_wardrobe.py <exported items directory>
# The source PNG/WebP files stay in the export directory.
"""Pack the colours of one garment on one breed without changing any RGBA."""

from __future__ import annotations

import io
import json
import sys
from pathlib import Path
from typing import Annotated

from PIL import Image
from pydantic import BaseModel, Field

WARDROBE = Path("assets/wardrobe")
OUTPUT = WARDROBE / "colours"
Name = Annotated[str, Field(pattern=r"^[a-z0-9-]+$")]


class Item(BaseModel):
    colours: list[Name] = Field(min_length=1)
    layered: list[Name] = Field(min_length=1)


class Catalog(BaseModel):
    items: dict[Name, Item] = Field(min_length=1)


def layer(stem: Path) -> Image.Image:
    """Reject ambiguous exports instead of accidentally packing a stale layer."""
    sources = [
        p for p in (stem.with_suffix(".png"), stem.with_suffix(".webp")) if p.is_file()
    ]
    if len(sources) != 1:
        raise ValueError(f"Expected one PNG or WebP for {stem}")
    source = sources[0]
    with Image.open(source, formats=("PNG", "WEBP")) as image:
        if getattr(image, "is_animated", False) or image.info.get("icc_profile"):
            raise ValueError(source)
        return image.convert("RGBA")


def pack(images: list[Image.Image]) -> tuple[bytes, int, int]:
    """Use the same crop for every colour, even when their outlines differ."""
    boxes = [box for im in images if (box := im.getchannel("A").getbbox())]
    if not boxes:
        raise ValueError("All colours are empty")
    x = min(box[0] for box in boxes)
    y = min(box[1] for box in boxes)
    bounds = x, y, max(box[2] for box in boxes), max(box[3] for box in boxes)
    width, height = bounds[2] - x, bounds[3] - y
    sheet = Image.new("RGBA", (width * len(images), height))
    for i, image in enumerate(images):
        sheet.paste(image.crop(bounds), (i * width, 0))

    buffer = io.BytesIO()
    sheet.save(buffer, "WEBP", lossless=True, exact=True, quality=100, method=4)
    with Image.open(buffer) as decoded:
        for i, original in enumerate(images):
            tile = decoded.crop((i * width, 0, (i + 1) * width, height))
            restored = Image.new("RGBA", original.size)
            restored.paste(tile, (x, y))
            if restored.tobytes() != original.tobytes():
                raise ValueError(f"RGBA mismatch in column {i}")
    return buffer.getvalue(), x, y


def main(source: Path) -> None:
    """Finish validation of the entire export before replacing bundled files."""
    catalog = Catalog.model_validate_json((WARDROBE / "catalog.json").read_bytes())
    index: dict[str, dict[str, int | list[str]]] = {}
    files: dict[Path, bytes] = {}
    for item, spec in catalog.items.items():
        colours = spec.colours
        if len(colours) == 1:
            continue
        for breed in spec.layered:
            path = OUTPUT / f"{item}.{breed}.webp"
            images = [layer(source / item / colour / breed) for colour in colours]
            with Image.open(f"assets/first_meeting/dogs/{breed}.png") as dog:
                if any(image.size != dog.size for image in images):
                    raise ValueError(f"Wrong canvas for {item}/{breed}")
            data, x, y = pack(images)
            files[path] = data
            index[path.as_posix()] = {"x": x, "y": y, "colours": colours}
    OUTPUT.mkdir(exist_ok=True)
    for path, data in files.items():
        _ = path.write_bytes(data)
    _ = (OUTPUT / "index.json").write_text(
        json.dumps(index, indent=1, sort_keys=True) + "\n", encoding="utf-8"
    )
    print(f"{len(files)} sheets, {sum(map(len, files.values()))} bytes")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(
            "Usage: uv run tool/pack_wardrobe.py <exported items directory>"
        )
    main(Path(sys.argv[1]))
