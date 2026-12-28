#!/usr/bin/env python3
"""Write Hyprland GLSL screen shaders for accessibility color filters.

Writes clean GLSL 300 es shaders into ~/.config/hypr/shaders/ (or --dir)
and prints a single JSON object listing the written paths. Stdlib only.
"""
import argparse
import json
import os
import sys

HEADER = """#version 300 es
precision mediump float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;
"""

SHADERS = {
    "deuteranopia.glsl": HEADER + """
void main() {
    vec4 c = texture(tex, v_texcoord);
    // Machado et al. (2009) deuteranopia simulation matrix (severity 1.0)
    vec3 rgb = vec3(
        0.625 * c.r + 0.375 * c.g,
        0.700 * c.r + 0.300 * c.g,
        0.000 * c.r + 0.300 * c.g + 0.700 * c.b);
    fragColor = vec4(rgb, c.a);
}
""",
    "protanopia.glsl": HEADER + """
void main() {
    vec4 c = texture(tex, v_texcoord);
    // Machado et al. (2009) protanopia simulation matrix (severity 1.0)
    vec3 rgb = vec3(
        0.567 * c.r + 0.433 * c.g,
        0.558 * c.r + 0.442 * c.g,
        0.000 * c.r + 0.242 * c.g + 0.758 * c.b);
    fragColor = vec4(rgb, c.a);
}
""",
    "tritanopia.glsl": HEADER + """
void main() {
    vec4 c = texture(tex, v_texcoord);
    // Machado et al. (2009) tritanopia simulation matrix (severity 1.0)
    vec3 rgb = vec3(
        0.950 * c.r + 0.050 * c.g,
        0.000 * c.r + 0.433 * c.g + 0.567 * c.b,
        0.000 * c.r + 0.475 * c.g + 0.525 * c.b);
    fragColor = vec4(rgb, c.a);
}
""",
    "grayscale.glsl": HEADER + """
void main() {
    vec4 c = texture(tex, v_texcoord);
    float lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
    fragColor = vec4(vec3(lum), c.a);
}
""",
    "invert.glsl": HEADER + """
void main() {
    vec4 c = texture(tex, v_texcoord);
    fragColor = vec4(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, c.a);
}
""",
}


def main() -> int:
    parser = argparse.ArgumentParser(description="Write Hyprland accessibility screen shaders")
    parser.add_argument(
        "--dir",
        default=os.path.expanduser("~/.config/hypr/shaders"),
        help="Destination directory (default: ~/.config/hypr/shaders)",
    )
    args = parser.parse_args()

    written = []
    shaders = {}
    try:
        os.makedirs(args.dir, exist_ok=True)
        for name, body in SHADERS.items():
            path = os.path.join(args.dir, name)
            with open(path, "w", encoding="utf-8") as f:
                f.write(body)
            written.append(path)
            shaders[name[: -len(".glsl")]] = path
    except OSError as exc:
        print(json.dumps({"ok": False, "error": str(exc), "written": written}))
        return 1

    print(json.dumps({"ok": True, "dir": args.dir, "written": written, "shaders": shaders}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
