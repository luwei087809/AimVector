"""Rebuild the committed OFL font subsets from Debian fonts-noto-cjk."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[1]
source = Path("/usr/share/fonts/opentype/noto")
with TemporaryDirectory() as directory:
    glyphs = Path(directory) / "text"
    glyphs.write_text("\n".join(
        script.read_text(encoding="utf-8")
        for part in ("ui", "core", "training")
        for script in sorted((root / part).glob("*.gd"))
    ), encoding="utf-8")
    for weight in ("Regular", "Bold"):
        run([
            "pyftsubset", str(source / f"NotoSansCJK-{weight}.ttc"),
            "--font-number=2", f"--text-file={glyphs}", "--unicodes=U+0020-007E",
            f"--output-file={root / 'assets' / (weight.lower() + '.otf')}",
            "--name-IDs=*", "--no-hinting",
        ], check=True)
