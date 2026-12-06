#!/usr/bin/env python3
"""PNG → SVG vectorizer: black (potrace) or color (-c, vtracer).

Black path uses ImageMagick (`magick`/`convert`) to make a grayscale PGM,
then potrace to trace it. Color path delegates to vtracer for per-layer
color tracing (potrace cannot produce multi-color regions).
"""
import argparse, shutil, subprocess, sys
from pathlib import Path

def vectorize(inp: str, out: str | None = None, color: bool = False) -> str:
    inp = Path(inp)
    if out is None:
        out = str(inp.with_suffix(".svg"))

    if color:
        if shutil.which("vtracer"):
            subprocess.run([
                "vtracer", "--input", str(inp), "--output", out,
                "--colormode", "color", "--mode", "spline",
            ], check=True)
        elif shutil.which("uv"):
            # PyPI vtracer is a library (no CLI) -> run it in uv's cached env.
            subprocess.run([
                "uv", "run", "--quiet", "--no-project", "--with", "vtracer>=1",
                "python", "-c",
                "import sys, vtracer; vtracer.convert_file(sys.argv[1], sys.argv[2],"
                " vtracer.Config(clustering='color-cluster', mode='spline'))",
                str(inp), out,
            ], check=True)
        else:
            print("color tracing needs vtracer or uv: "
                  "curl -LsSf https://astral.sh/uv/install.sh | sh",
                  file=sys.stderr); sys.exit(1)
        print(f"→ {out}")
        return out

    if not shutil.which("potrace"):
        print("install potrace + imagemagick (see install/)", file=sys.stderr)
        sys.exit(1)
    conv = "magick" if shutil.which("magick") else "convert"
    tmp = inp.with_suffix(".pgm")
    subprocess.run([
        conv, str(inp), "-flatten", "-grayscale", "Rec709Luminance",
        "-threshold", "50%", str(tmp),
    ], check=True)
    subprocess.run(["potrace", str(tmp), "-s", "-o", out], check=True)
    tmp.unlink(missing_ok=True)
    print(f"→ {out}")
    return out

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="Vectorize raster → SVG")
    ap.add_argument("input", help="Input raster file")
    ap.add_argument("-o", "--output", help="Output SVG path")
    ap.add_argument("-c", "--color", action="store_true",
                    help="Color layers via vtracer")
    args = ap.parse_args()
    vectorize(args.input, args.output, args.color)
