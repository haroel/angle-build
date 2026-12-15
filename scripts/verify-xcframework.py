#!/usr/bin/env python3
"""Check the packaged ANGLE slices and cross-link the Metal test for both Macs."""

import argparse
import plistlib
from pathlib import Path
import subprocess
import tempfile


SLICES = {
    "ios-arm64": ("ios", None, {"arm64"}),
    "ios-arm64-simulator": ("ios", "simulator", {"arm64"}),
    "macos-arm64_x86_64": ("macos", None, {"arm64", "x86_64"}),
}


def verify(framework):
    with (framework / "Info.plist").open("rb") as stream:
        libraries = plistlib.load(stream)["AvailableLibraries"]
    names = [lib["LibraryIdentifier"] for lib in libraries]
    if sorted(names) != sorted(SLICES):
        raise SystemExit(f"Unexpected platform slices: {names}")

    for lib in libraries:
        name = lib["LibraryIdentifier"]
        platform, variant, architectures = SLICES[name]
        if (lib["SupportedPlatform"] != platform or lib.get("SupportedPlatformVariant") != variant
                or set(lib["SupportedArchitectures"]) != architectures
                or lib["LibraryPath"] != "libANGLE.a" or lib["HeadersPath"] != "Headers"):
            raise SystemExit(f"Unexpected metadata for {name}: {lib}")
        directory = framework / name
        archive = directory / lib["LibraryPath"]
        headers = directory / lib["HeadersPath"]
        actual = subprocess.check_output(["xcrun", "lipo", "-archs", archive], text=True).split()
        if set(actual) != architectures:
            raise SystemExit(f"Unexpected architectures in {archive}: {actual}")
        for header in ("EGL/egl.h", "GLES2/gl2.h", "GLES3/gl3.h", "KHR/khrplatform.h"):
            if not (headers / header).is_file():
                raise SystemExit(f"Missing {name}/Headers/{header}")
        print(f"{name}: {' '.join(actual)}", flush=True)
        if platform == "macos":
            check_links(archive, headers, actual)


def check_links(archive, headers, architectures):
    source = Path(__file__).resolve().parents[1] / "tests/MetalShaderSmoke.cpp"
    frameworks = ("Metal", "QuartzCore", "IOSurface", "Foundation", "CoreFoundation",
                  "CoreGraphics", "Cocoa", "IOKit")
    with tempfile.TemporaryDirectory() as temp:
        for arch in architectures:
            output = Path(temp) / f"angle-link-{arch}"
            command = ["xcrun", "--sdk", "macosx", "clang++", "-std=c++17",
                       "-target", f"{arch}-apple-macos12.0", "-I", headers,
                       source, archive, "-Wl,-ObjC", "-o", output]
            for framework in frameworks:
                command.extend(["-framework", framework])
            subprocess.run(command, check=True)
            subprocess.run(["xcrun", "lipo", output, "-verify_arch", arch], check=True)
            print(f"Linked MetalShaderSmoke for macOS {arch}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("framework", type=Path)
    verify(parser.parse_args().framework)
