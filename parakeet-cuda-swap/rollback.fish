set DST "/mnt/d/Program Files/OpenWhispr/resources/bin"

for f in sherpa-onnx-ws-win32-x64.exe onnxruntime.dll onnxruntime_providers_shared.dll cargs.dll
    if test -f "$DST/$f.bak"
        mv "$DST/$f.bak" "$DST/$f"
    end
end

rm -f $DST/onnxruntime_providers_cuda.dll \
      $DST/onnxruntime_providers_tensorrt.dll \
      $DST/sherpa-onnx-c-api.dll \
      $DST/sherpa-onnx-cxx-api.dll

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