# fastuuid Android arm64 wheels

Prebuilt Android (arm64-v8a, API 24 / Android 7.0+) wheels for [`fastuuid`](https://pypi.org/project/fastuuid/) 0.14.0.

## Wheels

- Package: `fastuuid==0.14.0`
- Platform tag: `android_24_arm64_v8a`
- Python versions:
- `cp310` (Python 3.10)
- `cp311` (Python 3.11)
- `cp312` (Python 3.12)
- `cp313` (Python 3.13)
- `cp314` (Python 3.14)
- Requires-Python (upstream): `>=3.8`

## Install (Pydroid / Android)

```bash
pip install --platform android_24_arm64_v8a --no-deps --only-binary=:all: --target <site-packages> <wheel-file>
```

Use `--no-deps` and install dependencies separately (many deps are pure-Python wheels).

## Build

Wheels are built by GitHub Actions (`.github/workflows/build.yml`) on `ubuntu-24.04-arm` using:
- Android NDK r31 beta1 (arm64 host)
- Android CPython prefixes built with the same approach as [`np4android`](https://github.com/Kash-KLM-001/np4android) (`scripts/setup-android-python.sh`: prebuilt 3.13/3.14 prefixes, cross-compiled 3.10–3.12 with `SHAREDMODS=` / API 24 patch)

The post-processing script (`scripts/fix_android_wheel.py`) normalizes the wheel tag to `android_24_arm64_v8a`, renames extensions to `.cpython-XYZ-aarch64-linux-android.so`, removes bundled `libc++_shared.so` when present, and regenerates `RECORD`.

