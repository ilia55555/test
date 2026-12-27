# AR Studio (Windows)

Desktop AR app: phone camera (FileKit QR, USB or Wi‑Fi) or webcam, ArUco markers, and a content
library — images, videos, audio, 3D models (GLB/GLTF/OBJ/STL/FBX/PLY), text files, notes and any other file.

- Setup file: built automatically by GitHub Actions (Releases → `AR-Studio-Setup.exe`), or run
  `BUILD_EXE_WINDOWS.bat` locally (needs Node.js + Rust).
- USB: enable USB debugging; the app finds adb on PATH or in the Android Studio SDK
  (`%LOCALAPPDATA%\Android\Sdk\platform-tools`) and runs `adb reverse` automatically.
- Markers: «مارکرها» button → print or show one on another screen. Each item is attached to a marker number.
