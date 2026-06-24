set SRC /mnt/d/Projects/cuda-dictation/sherpa-onnx-v1.13.3-win-x64-cuda
set DST "/mnt/d/Program Files/OpenWhispr/resources/bin"

# Check if we can write to the destination directory
touch "$DST/.write-test"; and rm "$DST/.write-test"

for f in sherpa-onnx-ws-win32-x64.exe onnxruntime.dll onnxruntime_providers_shared.dll cargs.dll
    if test -f "$DST/$f"
        cp "$DST/$f" "$DST/$f.bak"
    end
end

cp $SRC/bin/onnxruntime.dll                     $DST/onnxruntime.dll
cp $SRC/bin/onnxruntime_providers_shared.dll   $DST/onnxruntime_providers_shared.dll
cp $SRC/bin/onnxruntime_providers_cuda.dll     $DST/onnxruntime_providers_cuda.dll
cp $SRC/bin/onnxruntime_providers_tensorrt.dll $DST/onnxruntime_providers_tensorrt.dll
cp $SRC/lib/cargs.dll                          $DST/cargs.dll
cp $SRC/lib/sherpa-onnx-c-api.dll              $DST/sherpa-onnx-c-api.dll
cp $SRC/lib/sherpa-onnx-cxx-api.dll            $DST/sherpa-onnx-cxx-api.dll

cp $SRC/bin/sherpa-onnx-offline-websocket-server.exe $DST/sherpa-onnx-ws-win32-x64.exe

cp /mnt/d/Projects/cuda-dictation/.venv/Lib/site-packages/nvidia/*/bin/*.dll $DST/parakeet-cuda-swap\stage_tarball.fish