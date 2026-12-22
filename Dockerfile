FROM nvidia/cuda:13.2.1-devel-ubuntu24.04@sha256:44a9504c6dfb50b1241464241b02a93871928f373de6f5a644cf5fe9f080aa63 AS build

RUN apt-get update && apt-get install -y --no-install-recommends build-essential cmake ninja-build

# v0.7.0. Verifica l'archivio prima di estrarlo, compila senza rete.
ADD --checksum=sha256:ac112cd8bea8a3e39e12aafa411294f359c82723a50ad960d056694d7a9ecf41 \
    https://codeload.github.com/ewhacc/tandem.cpp/tar.gz/e3c76c5b21c74beb215fbae27c4e229fa22587e4 /tmp/tandem.tar.gz
WORKDIR /src
RUN --network=none tar -xzf /tmp/tandem.tar.gz --strip-components=1
# La cache evita di ricompilare i file già pronti se la build si interrompe.
# Tre processi limitano il picco di RAM di nvcc nella VM.
RUN --network=none --mount=type=cache,target=/build,id=tandem-e3c76c5b-sm120,sharing=locked \
    cmake -S . -B /build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
    -DGGML_NATIVE=OFF -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=120-real \
    -DGGML_CUDA_NCCL=OFF -DGGML_CUDA_FA_QUANTS="q8_0-q8_0;f16-f16" \
    -DCMAKE_EXE_LINKER_FLAGS=-Wl,--allow-shlib-undefined \
    -DLLAMA_BUILD_COMMIT=e3c76c5b -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF \
    -DLLAMA_BUILD_APP=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF \
    -DLLAMA_OPENSSL=OFF -DLLAMA_CONNECT=OFF -DLLAMA_SUBPROCESS=OFF \
    && cmake --build /build --target llama-server --parallel 3 \
    && cp /build/bin/llama-server /usr/local/bin/

FROM nvidia/cuda:13.2.1-runtime-ubuntu24.04@sha256:4c17c2e7474ca1d470428b25e87e95756f51e7da3b663859894a03bc5a7ebdae
LABEL org.opencontainers.image.source="https://github.com/ewhacc/tandem.cpp" \
      org.opencontainers.image.revision="e3c76c5b21c74beb215fbae27c4e229fa22587e4" \
      org.opencontainers.image.version="v0.7.0"
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 curl
COPY --from=build /usr/local/bin/llama-server /usr/local/bin/llama-server
USER 1000:1000
HEALTHCHECK --interval=15s --timeout=5s --start-period=120s --retries=4 \
    CMD ["curl", "-fsS", "http://127.0.0.1:8080/health"]
ENTRYPOINT ["/usr/local/bin/llama-server"]
