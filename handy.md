# Handy

Migration from OpenWhispr to [Handy](https://handy.computer/)
([GitHub](https://github.com/cjpais/Handy)). Handy has the same principles of being a free, open-source, local speech-to-text app

## Why I moved away from OpenWhispr

- **Engine flexibility.** OpenWhispr's Parakeet path is locked into the bundled CPU sherpa-onnx build and can't be reconfigured to GPU at runtime (see [README.md](README.md)). Handy lets me pick the backend: CPU, DirectML (the iGPU<->dGPU bridge over DirectX), or a hand-built CUDA build — see [GPU acceleration](#gpu-acceleration-cuda-workaround) below.
- **Memory.** OpenWhispr sits at ~1.1 GB RAM with ~700 MB of that tied up by the model running on CPU. Handy is ~300 MB (Tauri = React+TS frontend + Rust backend), and the model runs in VRAM through the DirectML/DirectX bridge — a brief GPU spike, no fan ramp.
- **Idle unload.** Handy unmounts the model after 5 min of inactivity, freeing system and video memory for other work.
- **Paste method.** Handy's `C-Shift-v` paste is built in; OpenWhispr needed AutoHotKey workarounds.

## How I'm using it

- **General settings:** `C-Super` binding,  push-to-talk off, `C-Super` again to transcribe and paste. 
- **Paste Method**: Paste as `C-Shift-v` setting to paste to terminal. This is not in OpenWhispr
- **Models:** Parakeet V3. The [Models](https://handy.computer/docs/models)
  page recommends it for English; Whisper is the multilingual option.
- **Use case:** Voice-to-text for coding sessions and general writing — the
  same flow the OpenWhispr `cuda-dictation` attempt was trying to serve, just
  on a tool that isn't fighting me on the engine side.

## GPU acceleration (CUDA workaround)

Handy's official build targets Vulkan, not CUDA. For an NVIDIA-only
build with the GPU actually engaged on Parakeet, see
[discussion #494, comment by ballyhoo38923](https://github.com/cjpais/Handy/discussions/494#discussioncomment-15965540)
— a non-developer-tested build guide that swaps the `whisper-rs` feature flag
from `vulkan` to `cuda` in a local `transcribe-rs` checkout, points Handy's
`src-tauri/Cargo.toml` at that path, and sets three env vars before the
build:

```
$env:CMAKE_GENERATOR = "Ninja"
$env:CUDAFLAGS       = "-allow-unsupported-compiler --std=c++17"
$env:CUDAARCHS       = "86"   # RTX 30-series / Ampere. Use 75/89/120 for 20-/40-/50-series.
```

Reported numbers on an RTX 4060 Ti 16GB, 3 min 10 s of medical dictation:

| Build                       | Time     | GPU util | Speedup |
| --------------------------- | -------- | -------- | ------- |
| Official Handy (Vulkan)     | 1 m 1 s  | ~55%     | 1.0x    |
| CUDA Debug                  | 23 s     | 90%+     | 2.7x    |
| CUDA Release (run 1)        | 19.27 s  | 97%      | 3.2x    |
| CUDA Release (run 2)        | 18.98 s  | 97%      | 3.2x    |

The full thread is the canonical reference:
[Support for NVIDIA GPU on parakeet models #494](https://github.com/cjpais/Handy/discussions/494).
cjpais has noted that official CUDA distribution is gated on CI/CD and code
signing, not on engine support — the underlying libraries already do it.

For the RTX 3060 in this box, the only delta from the guide is `CUDAARCHS=86`
(sm_86, Ampere). The other six build-error fixes in that comment
(`LIBCLANG_PATH`, Ninja, `-allow-unsupported-compiler`, dropping legacy
arches, `--std=c++17`, feature flags) still apply as written.

## Open items

- [ ] Rebuild Handy fork with `CUDAARCHS=86` on the RTX 3060 and re-benchmark
      Parakeet V3 against the Vulkan build.
- [ ] Try Moonshine and SenseVoice on the same transcribe-rs build — they're
      on the same feature-gate list as Parakeet.
