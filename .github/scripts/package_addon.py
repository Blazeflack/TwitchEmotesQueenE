"""Validate and package the ready-to-use addon files in this repository."""
import argparse
from pathlib import Path
import re
import struct
import zipfile

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
RUNTIME_FILES = ("TwitchEmotesQueenE.toc", "Emotes.lua", "Core.lua", "Picker.lua", "Interface.lua")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def package(root: Path, output: Path, tag: str | None = None):
    toc = (root / RUNTIME_FILES[0]).read_text(encoding="utf-8-sig")
    match = re.search(r"^## Version:\s*(\S+)\s*$", toc, re.MULTILINE)
    require(match is not None, "Missing TOC version")
    version = match[1]
    require(re.fullmatch(r"(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)", version), "Invalid TOC version")
    require(tag is None or tag == f"v{version}", "Release tag does not match the TOC version")
    notes = None
    if tag is not None:
        changelog = (root / "CHANGELOG.md").read_text(encoding="utf-8-sig")
        section = re.search(
            rf"^## {re.escape(version)} - \d{{4}}-\d{{2}}-\d{{2}}[ \t]*\n(.*?)(?=^## |\Z)",
            changelog, re.MULTILINE | re.DOTALL,
        )
        require(section is not None and section[1].strip(), f"Missing dated changelog entry for {version}")
        notes = section[1].strip()
    load_order = [line.strip() for line in toc.splitlines() if line.strip() and not line.startswith("#")]
    require(load_order == list(RUNTIME_FILES[1:]), "Unexpected TOC load order")
    lua = LuaRuntime(unpack_returned_tuples=True)
    for filename in load_order:
        lua.compile((root / filename).read_text(encoding="utf-8-sig"), name=filename)
    namespace = lua.table()
    lua.execute((root / "Emotes.lua").read_text(encoding="utf-8-sig"), "TwitchEmotesQueenE", namespace)
    entries = list(namespace.emotes.values())
    names = [entry.name for entry in entries]
    require(names and all(isinstance(name, str) and re.fullmatch(r"[A-Za-z0-9_]+", name) for name in names),
            "Invalid or empty emote list")
    require(len({name.casefold() for name in names}) == len(names), "Duplicate emote names")
    textures = {f"Emotes/{name}.tga" for name in names}
    actual = {p.relative_to(root).as_posix() for p in (root / "Emotes").rglob("*") if p.is_file()}
    require(actual == textures, "Textures do not match Emotes.lua")
    for entry in entries:
        data = (root / "Emotes" / f"{entry.name}.tga").read_bytes()
        require(len(data) >= 18, f"Truncated texture: {entry.name}")
        width, height = struct.unpack_from("<HH", data, 12)
        require(data[1] == 0 and data[2] == 2 and data[16] == 32, f"Expected uncompressed RGBA TGA: {entry.name}")
        require(all(0 < n <= 2048 and n & (n - 1) == 0 for n in (width, height)),
                f"Invalid texture size: {entry.name}")
        require(len(data) >= 18 + data[0] + width * height * 4, f"Incomplete pixels: {entry.name}")
        animation = entry.animation
        if animation:
            require(animation.imageWidth == width and animation.imageHeight == height,
                    f"Texture dimensions do not match metadata: {entry.name}")
            fw, fh, count, columns = animation.frameWidth, animation.frameHeight, animation.nFrames, animation.columns
            require(all(isinstance(n, (int, float)) and n > 0 and int(n) == n for n in (fw, fh, count, columns)),
                    f"Invalid frame metadata: {entry.name}")
            require(width % fw == height % fh == 0 and columns == width // fw and
                    count <= (width // fw) * (height // fh) and animation.framerate > 0,
                    f"Animation exceeds texture bounds: {entry.name}")
    output.mkdir(parents=True, exist_ok=True)
    archive = output / f"TwitchEmotesQueenE-{version}.zip"
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as result:
        for name in (*RUNTIME_FILES, *sorted(textures)):
            result.write(root / name, f"TwitchEmotesQueenE/{name}")
    if notes is not None:
        (output / "release-notes.md").write_text(notes + "\n", encoding="utf-8")
    print(f"Validated Lua 5.1 and {len(entries)} emotes; packaged {len(RUNTIME_FILES) + len(textures)} files.")
    print(archive)
    return archive


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "build")
    parser.add_argument("--tag")
    args = parser.parse_args()
    try:
        package(ROOT, args.output, args.tag)
    except (ValueError, KeyError, OSError) as error:
        parser.exit(1, f"Package failed: {error}\n")


if __name__ == "__main__":
    main()
