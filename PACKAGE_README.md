# ANGLE Metal XCFramework

This package contains a complete static `libANGLE.a` wrapped in
`ANGLE.xcframework`. The archive exports both EGL and OpenGL ES entry points
and uses the Metal renderer.

| Platform | Slice directory | Architectures |
| --- | --- | --- |
| iOS device | `ios-arm64` | arm64 |
| iOS simulator | `ios-arm64-simulator` | arm64 |
| macOS 12.0 or later | `macos-arm64_x86_64` | arm64 (Apple Silicon), x86_64 (Intel) |

## Xcode integration

1. Drag `ANGLE.xcframework` into the application target and select **Do Not
   Embed** (it is a static library).
2. Add `-ObjC` to **Other Linker Flags**. If the application has no C++ or
   Objective-C++ source, also link `libc++`.
3. Link these Apple frameworks:
   - iOS: `Metal`, `QuartzCore`, `IOSurface`, `Foundation`, `CoreFoundation`,
     `CoreGraphics`
   - macOS: all of the above plus `Cocoa` and `IOKit`
4. Include ANGLE APIs with headers such as `<EGL/egl.h>` and `<GLES3/gl3.h>`.

## Updating an existing macOS project

Replace the entire XCFramework when upgrading. Xcode selects the matching
architecture automatically when the target links `ANGLE.xcframework`.
If you set header search paths or link static libraries by path, change
`macos-arm64/Headers` and `macos-arm64/libANGLE.a` to
`macos-arm64_x86_64/Headers` and `macos-arm64_x86_64/libANGLE.a`.
Universal apps also need both architectures in the application target and
all other native dependencies.

Run this command from the unpacked `ANGLE` directory. The output should
include both `arm64` and `x86_64` in either order.

```sh
xcrun lipo -archs ANGLE.xcframework/macos-arm64_x86_64/libANGLE.a
```

The `build-config` directory records the exact GN arguments, expanded GN
arguments, ANGLE ref, source commit and packaging repository commit used for
the package. The macOS configurations are `args.mac.arm64.gn` and
`args.mac.x64.gn` (GN calls x86_64 `x64`).
It also includes `patches/` and `PATCHES.sha256` so the source
modifications can be reproduced.

## Metal shader compatibility

The build includes the Metal helper address-space fix for applications
targeting iOS/macOS 27. It adds the trailing `thread` qualifier to ANGLE's
out/inout, vector-element and swizzle conversion operators, preventing MSL
shader compilation failures followed by `GL_INVALID_OPERATION (0x502)`.
