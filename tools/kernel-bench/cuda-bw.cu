// SPDX-License-Identifier: LicenseRef-VOLNOSTI
// Simple CUDA bandwidth sanity benchmark: PCIe H2D/D2H, device D2D, vector add.
// Build: nvcc -O3 -arch=sm_61 -o cuda-bw cuda-bw.cu
#include <cstdio>
#include <cstdlib>
#include <cuda_runtime.h>

#define CUDA_CHECK(x) do { \
    cudaError_t e = (x); \
    if (e != cudaSuccess) { \
        std::fprintf(stderr, "CUDA %s:%d: %s\n", __FILE__, __LINE__, cudaGetErrorString(e)); \
        std::exit(1); \
    } \
} while (0)

__global__ void vadd(const float *a, const float *b, float *c, size_t n) {
    size_t i = blockIdx.x * (size_t)blockDim.x + threadIdx.x;
    if (i < n) c[i] = a[i] + b[i];
}

static float bench_memcpy(void *dst, const void *src, size_t bytes, cudaMemcpyKind kind) {
    cudaEvent_t start, stop;
    CUDA_CHECK(cudaEventCreate(&start));
    CUDA_CHECK(cudaEventCreate(&stop));
    CUDA_CHECK(cudaMemcpy(dst, src, bytes, kind));  // warm-up
    CUDA_CHECK(cudaDeviceSynchronize());
    CUDA_CHECK(cudaEventRecord(start));
    for (int i = 0; i < 5; ++i) CUDA_CHECK(cudaMemcpy(dst, src, bytes, kind));
    CUDA_CHECK(cudaEventRecord(stop));
    CUDA_CHECK(cudaEventSynchronize(stop));
    float ms = 0.0f;
    CUDA_CHECK(cudaEventElapsedTime(&ms, start, stop));
    cudaEventDestroy(start);
    cudaEventDestroy(stop);
    return ms / 5.0f;
}

int main() {
    const size_t n = 64ull * 1024 * 1024;  // 64M floats = 256 MiB per buffer
    const size_t bytes = n * sizeof(float);

    // Pinned host memory so the transfers measure the PCIe link instead of
    // per-copy page-locking overhead (worth ~1.5 GB/s difference on this box).
    float *h = nullptr;
    CUDA_CHECK(cudaHostAlloc(&h, bytes, cudaHostAllocDefault));
    for (size_t i = 0; i < n; ++i) h[i] = 1.0f;

    float *d1 = nullptr, *d2 = nullptr, *d3 = nullptr;
    CUDA_CHECK(cudaMalloc(&d1, bytes));
    CUDA_CHECK(cudaMalloc(&d2, bytes));
    CUDA_CHECK(cudaMalloc(&d3, bytes));
    CUDA_CHECK(cudaMemcpy(d1, h, bytes, cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(d2, h, bytes, cudaMemcpyHostToDevice));

    auto report = [&](const char *name, float ms, double traffic_bytes) {
        double gbs = traffic_bytes / (ms / 1000.0) / 1e9;
        std::printf("%s %.2f GB/s (%.3f ms/iter)\n", name, gbs, ms);
    };

    report("H2D", bench_memcpy(d2, h, bytes, cudaMemcpyHostToDevice), bytes);
    report("D2H", bench_memcpy(h, d1, bytes, cudaMemcpyDeviceToHost), bytes);
    report("D2D", bench_memcpy(d2, d1, bytes, cudaMemcpyDeviceToDevice), bytes);

    const int threads = 256;
    const int blocks = static_cast<int>((n + threads - 1) / threads);
    cudaEvent_t start, stop;
    CUDA_CHECK(cudaEventCreate(&start));
    CUDA_CHECK(cudaEventCreate(&stop));
    vadd<<<blocks, threads>>>(d1, d2, d3, n);  // warm-up
    CUDA_CHECK(cudaDeviceSynchronize());
    CUDA_CHECK(cudaEventRecord(start));
    for (int i = 0; i < 5; ++i) vadd<<<blocks, threads>>>(d1, d2, d3, n);
    CUDA_CHECK(cudaEventRecord(stop));
    CUDA_CHECK(cudaEventSynchronize(stop));
    float ms = 0.0f;
    CUDA_CHECK(cudaEventElapsedTime(&ms, start, stop));
    report("VADD", ms / 5.0f, 3.0 * bytes);

    cudaFree(d1);
    cudaFree(d2);
    cudaFree(d3);
    CUDA_CHECK(cudaFreeHost(h));
    return 0;
}
