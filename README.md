# cuda-dictation

Attempt to swap OpenWhispr's bundled CPU sherpa-onnx with the
CUDA build, in order to move the Parakeet Unified EN 0.6B (INT8) model off CPU
and onto the RTX 3060's VRAM. See below for what was tried, the crash, and the
rollback.

## Considerations

- OpenWhispr ships the CPU sherpa-onnx build via
  `scripts/download-sherpa-onnx.js`. The CUDA build is a separate artifact on
  the k2-fsa/sherpa-onnx release page.
- The Parakeet path is in-process: `src/helpers/parakeetWsServer.js` spawns
  `resources/bin/sherpa-onnx-ws-win32-x64.exe` (renamed from
  `sherpa-onnx-offline-websocket-server`) and talks to it over a local
  WebSocket on `127.0.0.1:6006`.
- The "Server URL" field in OpenWhispr's Self-Hosted panel is wired to
  **whisper.cpp's `whisper-server` (port 8178)**, not sherpa-onnx. It cannot
  remap the Parakeet path to an external backend.
- `OfflineModelConfig::provider` defaults to `"cpu"`. OpenWhispr's spawn does
  not pass `--provider=cuda`, so a binary-only swap silently yields a CPU-running
  GPU-capable binary.
- OpenWhispr's `download-sherpa-onnx.js` wipes `resources/bin/` on every
  install/build, so any swap is perishable.
- The sherpa-onnx CUDA tarball does not ship a cuDNN runtime, and matching
  one against the onnxruntime build is fragile across cuDNN patch and cuBLAS
  minor versions.

## What was tried

### 1. Project-local venv with the CUDA + cuDNN runtimes

Using the the venv installed with uv lockfile. Its `Lib\site-packages\nvidia\` contains:

| Package | DLLs |
| --- | --- |
| `nvidia-cuda-runtime-cu12` | `cudart64_12.dll` |
| `nvidia-cublas-cu12` | `cublas64_12.dll`, `cublasLt64_12.dll`, `nvblas64_12.dll` |
| `nvidia-cudnn-cu12` | `cudnn64_9.dll` plus 10 `_cudnn_*.dll` siblings (adv, cnn, ext, graph, heuristic, ops, engines_precompiled, engines_runtime_compiled, engines_tensor_ir) |
| `nvidia-cuda-nvrtc-cu12` (transitive) | `nvrtc64_120_0.dll`, `nvrtc-builtins64_12.dll` |

```fish
uv venv
uv pip install nvidia-cuda-runtime-cu12 nvidia-cublas-cu12 nvidia-cudnn
```

### 2. Stage the CUDA tarball and swap into `resources/bin/`

`cuda-dictation/sherpa-onnx-v1.13.3-win-x64-cuda/` holds the
extracted CUDA tarball for staging. The tarball itself is not committed 

```fish
set SRC /mnt/d/Projects/cuda-dictation/sherpa-onnx-v1.13.3-win-x64-cuda
set DST "/mnt/d/Program Files/OpenWhispr/resources/bin"

# Verify WSL can write to the destination
touch "$DST/.write-test"; and rm "$DST/.write-test"

# Back up the four OpenWhispr-bundled CPU files
for f in sherpa-onnx-ws-win32-x64.exe onnxruntime.dll onnxruntime_providers_shared.dll cargs.dll
    if test -f "$DST/$f"
        cp "$DST/$f" "$DST/$f.bak"
    end
end

# Copy the CUDA-side replacements from the tarball
cp $SRC/bin/onnxruntime.dll                     $DST/onnxruntime.dll
cp $SRC/bin/onnxruntime_providers_shared.dll   $DST/onnxruntime_providers_shared.dll
cp $SRC/bin/onnxruntime_providers_cuda.dll     $DST/onnxruntime_providers_cuda.dll
cp $SRC/bin/onnxruntime_providers_tensorrt.dll $DST/onnxruntime_providers_tensorrt.dll
cp $SRC/lib/cargs.dll                          $DST/cargs.dll
cp $SRC/lib/sherpa-onnx-c-api.dll              $DST/sherpa-onnx-c-api.dll
cp $SRC/lib/sherpa-onnx-cxx-api.dll            $DST/sherpa-onnx-cxx-api.dll

# Rename the offline-websocket-server binary to the name OpenWhispr expects
cp $SRC/bin/sherpa-onnx-offline-websocket-server.exe $DST/sherpa-onnx-ws-win32-x64.exe

# Sweep every NVIDIA runtime DLL from the venv next to the executable
cp /mnt/d/Projects/cuda-dictation/.venv/Lib/site-packages/nvidia/*/bin/*.dll $DST/
```

### 3. Smoke test 1 — without `--provider=cuda` (binary works, but on CPU)

Windows PowerShell:

```powershell
& "D:\Program Files\OpenWhispr\resources\bin\sherpa-onnx-ws-win32-x64.exe" `
   --tokens="$env:USERPROFILE\.cache\openwhispr\parakeet-models\parakeet-unified-en-0.6b\tokens.txt" `
   --encoder="$env:USERPROFILE\.cache\openwhispr\parakeet-models\parakeet-unified-en-0.6b\encoder.int8.onnx" `
   --decoder="$env:USERPROFILE\.cache\openwhispr\parakeet-models\parakeet-unified-en-0.6b\decoder.int8.onnx" `
   --joiner="$env:USERPROFILE\.cache\openwhispr\parakeet-models\parakeet-unified-en-0.6b\joiner.int8.onnx" `
   --port=6006 --num-threads=2 --debug
```

Model loaded, server printed `Listening on: 6006`. `nvidia-smi` showed **no**
`sherpa-onnx-ws-win32-x64.exe` in its process table — the binary was running
on CPU because `--provider` defaults to `cpu` and OpenWhispr does not pass
`--provider=cuda`.

### 4. Smoke test 2 — with `--provider=cuda` (crashes)

Same command, `--provider=cuda` appended. Windows Event Viewer:

```
Faulting Application Path:  D:\Program Files\OpenWhispr\resources\bin\sherpa-onnx-ws-win32-x64.exe
Problem Event Name:          BEX64
Exception Code:              c0000409   # STATUS_STACK_BUFFER_OVERRUN
Exception Offset:            00000000001d36bd
```

The crash is inside the executable's address space during onnxruntime CUDA
provider init, after the model has already loaded. It is **not** a missing-DLL
error, and it is **not** a cuDNN major-version mismatch — the venv ships
`cudnn64_9.dll` (cuDNN 9.x), matching the v1.13.3 build's expected ABI. 

#### Likely root causes, in order:

- cuDNN 9.x patch-version drift (installed `9.23.2.1`, build was against an
  earlier 9.x).
- cuBLAS 12.9 minor-version drift (installed `cublas64_12.dll`/`cublasLt64_12.dll`
  from `nvidia-cublas-cu12 12.9.2.10`).
- CUDA 13.1-capable driver (`591.86`) interacting with a CUDA 12.x runtime
  in a way the onnxruntime 1.18+ in the tarball cannot tolerate.

The exact cause was not diagnosed; pinning cuDNN 9.x, cuBLAS 12.x, and a
matching CUDA driver was estimated at 30–60 min of trial-and-error.

## Decision

Introducing a `--provider=cuda` flag-injection shim, and runtime version mismatches introduce significant overhead.
that PyPI bumps will silently re-break on the next cuDNN/cuBLAS minor release.
The swap was rolled back.

## Rollback (fish shell, WSL)

Restores `D:\Program Files\OpenWhispr\resources\bin\` to the pre-swap state.
Run from any working directory; the only path the script needs is the
OpenWhispr bin directory.

```fish
set DST "/mnt/d/Program Files/OpenWhispr/resources/bin"

# Restore the four backed-up files
for f in sherpa-onnx-ws-win32-x64.exe onnxruntime.dll onnxruntime_providers_shared.dll cargs.dll
    if test -f "$DST/$f.bak"
        mv "$DST/$f.bak" "$DST/$f"
    end
end

# Remove the four DLLs that did not exist in the original install
rm -f $DST/onnxruntime_providers_cuda.dll \
      $DST/onnxruntime_providers_tensorrt.dll \
      $DST/sherpa-onnx-c-api.dll \
      $DST/sherpa-onnx-cxx-api.dll

# Remove the CUDA runtime DLLs swept in from the venv
rm -f $DST/cudart64_12.dll \
      $DST/cublas64_12.dll \
      $DST/cublasLt64_12.dll \
      $DST/nvblas64_12.dll \
      $DST/cudnn64_9.dll \
      $DST/cudnn_adv64_9.dll \
      $DST/cudnn_cnn64_9.dll \
      $DST/cudnn_ext64_9.dll \
      $DST/cudnn_graph64_9.dll \
      $DST/cudnn_heuristic64_9.dll \
      $DST/cudnn_ops64_9.dll \
      $DST/cudnn_engines_precompiled64_9.dll \
      $DST/cudnn_engines_runtime_compiled64_9.dll \
      $DST/cudnn_engines_tensor_ir64_9.dll \
      $DST/nvrtc64_120_0.dll \
      $DST/nvrtc-builtins64_12.dll
```

## Lessons

- A binary-only GPU swap is not enough when the host application does not pass
  the provider flag. A flag-injection shim `.exe` is required, and it has to
  be re-applied after every OpenWhispr update.
- Mixing a tarball-shipped onnxruntime with PyPI-sourced cuDNN/cuBLAS is
  fragile across minor and patch versions. The combination
  `cuDNN 9.23.2.1 + cuBLAS 12.9 + CUDA 13.1-capable driver` is **not** a
  working combination for sherpa-onnx v1.13.3, even though the major versions
  match.
- The OpenWhispr "Server URL" field is wired to whisper.cpp's `whisper-server`
  protocol and cannot be used to remap the Parakeet path to an external
  backend.
