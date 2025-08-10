// matmul.cpp
// Single-file intensive C++ computation: parallel blocked matrix multiplication.
// Compile: g++ -O3 -march=native -std=c++17 -pthread -o matmul matmul.cpp
// Run example: ./matmul 4096 64 0
// Arguments: <N> <tile_size> <num_threads>
// If num_threads == 0, uses hardware_concurrency().

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstddef>
#include <iostream>
#include <random>
#include <thread>
#include <vector>

using Clock = std::chrono::high_resolution_clock;
using f64 = double;

// Simple function to allocate vector with contiguous data
static inline std::vector<f64> make_matrix(std::size_t N) {
    std::vector<f64> M;
    M.resize(N * N);
    return M;
}

void fill_random(std::vector<f64> &M, std::size_t N, uint64_t seed) {
    std::mt19937_64 rng(seed);
    std::uniform_real_distribution<f64> dist(-1.0, 1.0);
    for (std::size_t i = 0; i < N * N; ++i) M[i] = dist(rng);
}

// Blocked multiplication: C += A * B
// A, B, C are row-major flattened N x N matrices.
void blocked_matmul_worker(const std::vector<f64> &A,
                           const std::vector<f64> &B,
                           std::vector<f64> &C,
                           std::size_t N,
                           std::size_t tile,
                           std::size_t row_start,
                           std::size_t row_end) {
    for (std::size_t ii = row_start; ii < row_end; ii += tile) {
        std::size_t i_max = std::min(ii + tile, row_end);
        for (std::size_t kk = 0; kk < N; kk += tile) {
            std::size_t k_max = std::min(kk + tile, N);
            for (std::size_t jj = 0; jj < N; jj += tile) {
                std::size_t j_max = std::min(jj + tile, N);
                // Triple inner loops with tile ranges
                for (std::size_t i = ii; i < i_max; ++i) {
                    std::size_t a_base = i * N;
                    std::size_t c_base = i * N;
                    for (std::size_t k = kk; k < k_max; ++k) {
                        f64 a_ik = A[a_base + k];
                        const f64 *b_ptr = &B[k * N + jj];
                        f64 *c_ptr = &C[c_base + jj];
                        // inner j loop (tile)
                        for (std::size_t j = jj; j < j_max; ++j) {
                            c_ptr[j - jj] += a_ik * b_ptr[j - jj];
                        }
                    }
                }
            }
        }
    }
}

// Wrapper that spawns threads and assigns row ranges
void blocked_matmul_parallel(const std::vector<f64> &A,
                             const std::vector<f64> &B,
                             std::vector<f64> &C,
                             std::size_t N,
                             std::size_t tile,
                             unsigned num_threads) {
    std::vector<std::thread> threads;
    threads.reserve(num_threads);

    // Determine row chunks per thread (aligned to tile to avoid mixed tiles)
    std::size_t rows_per_thread = (N + num_threads - 1) / num_threads;
    // Round rows_per_thread up to a multiple of tile
    if (rows_per_thread % tile != 0) {
        rows_per_thread += tile - (rows_per_thread % tile);
    }

    for (unsigned t = 0; t < num_threads; ++t) {
        std::size_t row_start = t * rows_per_thread;
        if (row_start >= N) break;
        std::size_t row_end = std::min(N, row_start + rows_per_thread);
        threads.emplace_back(blocked_matmul_worker, std::cref(A), std::cref(B),
                             std::ref(C), N, tile, row_start, row_end);
    }

    for (auto &th : threads) th.join();
}

int main(int argc, char **argv) {
    // Defaults
    std::size_t N = 2048;         // matrix size N x N
    std::size_t tile = 64;        // tile (block) size
    unsigned num_threads = 0;     // 0 => auto

    if (argc >= 2) N = std::stoul(argv[1]);
    if (argc >= 3) tile = std::stoul(argv[2]);
    if (argc >= 4) num_threads = static_cast<unsigned>(std::stoul(argv[3]));
    if (num_threads == 0) num_threads = std::max(1u, std::thread::hardware_concurrency());

    std::cout << "Matrix multiply: N=" << N << "  tile=" << tile
              << "  threads=" << num_threads << "\n";

    // Create matrices
    auto A = make_matrix(N);
    auto B = make_matrix(N);
    auto C = make_matrix(N); // output initially zero

    // initialize
    std::cout << "Filling matrices with random values...\n";
    fill_random(A, N, 12345);
    fill_random(B, N, 54321);
    std::fill(C.begin(), C.end(), 0.0);

    // Warm-up small run (helps with dynamic frequency scaling warming)
    {
        const std::size_t w = std::min<std::size_t>(64, N);
        for (std::size_t i = 0; i < w * w; ++i) C[i] = 0.0;
    }

    std::cout << "Starting blocked parallel multiplication...\n";
    auto t0 = Clock::now();
    blocked_matmul_parallel(A, B, C, N, tile, num_threads);
    auto t1 = Clock::now();

    std::chrono::duration<double> elapsed = t1 - t0;
    double seconds = elapsed.count();

    // Compute a simple checksum to avoid the compiler optimizing everything away
    long double checksum = 0.0L;
    for (std::size_t i = 0; i < N * N; ++i) checksum += C[i];

    // Approx FLOPs for dense matrix multiplication: 2 * N^3
    long double flops = 2.0L * static_cast<long double>(N) * N * N;
    long double gflops = (flops / seconds) / 1e9L;

    std::cout << "Done.\n";
    std::cout << "Time: " << seconds << " s\n";
    std::cout << "Estimated GFLOPS: " << gflops << "\n";
    std::cout << "Checksum (sum of all C elements): " << checksum << "\n";
    std::cout << "Note: actual achievable GFLOPS depends on CPU, memory bandwidth, and compiler flags.\n";

    return 0;
}
