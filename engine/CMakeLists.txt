# SubRoFormer streaming engine — the SubRoFormer S' streaming music-source-separation runtime, vendored from
# research/ggml_subroformer (dsp.cpp + net.cpp + the C ABI wrapper srf_stream.cpp, on a patched
# ggml copy whose CPU and Metal backends carry the SRF custom ops).
#
# Builds the srf_stream static library that scripts/build.sh links into Separatit.
# The app build bundles the S' model from models/.
cmake_minimum_required(VERSION 3.21)
project(separatit_engine LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

set(GGML_DIR "${CMAKE_CURRENT_SOURCE_DIR}/ggml_custom" CACHE PATH "ggml sources" FORCE)
option(SRF_USE_METAL "Build the Apple Metal backend" ${APPLE})
# Vulkan runs the network on discrete GPUs (the Windows build).  The SRF fused ops have no Vulkan kernels, so net.cpp
# composes them from standard ggml ops there.  Building it needs the Vulkan SDK (headers, loader, glslc).
option(SRF_USE_VULKAN "Build the Vulkan backend" OFF)
option(SRF_BUILD_TOOLS "Build srf_compare, the backend comparison tool (engine/tools)" OFF)
set(GGML_METAL ${SRF_USE_METAL} CACHE BOOL "" FORCE)
set(GGML_VULKAN ${SRF_USE_VULKAN} CACHE BOOL "" FORCE)
set(GGML_METAL_EMBED_LIBRARY ${SRF_USE_METAL} CACHE BOOL "" FORCE)
set(GGML_ACCELERATE ${APPLE} CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)               # no libomp dependency in the app bundle
set(GGML_BACKEND_DL OFF CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(GGML_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(GGML_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(GGML_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
add_subdirectory(${GGML_DIR} ${CMAKE_CURRENT_BINARY_DIR}/ggml EXCLUDE_FROM_ALL)

add_library(srf_dsp STATIC src/dsp.cpp)
target_include_directories(srf_dsp PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src)

add_library(srf_net STATIC src/net.cpp)
target_include_directories(srf_net PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(srf_net PUBLIC ggml)
if(SRF_USE_METAL)
  target_compile_definitions(srf_net PUBLIC SRF_HAVE_METAL)
endif()
if(SRF_USE_VULKAN)
  target_compile_definitions(srf_net PUBLIC SRF_HAVE_VULKAN)
endif()

add_library(srf_band STATIC src/band/band_stream.cpp src/band/band_net.cpp)
target_include_directories(srf_band PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_SOURCE_DIR}/src/band)
if(APPLE)
  target_link_libraries(srf_band PUBLIC "-framework Accelerate")   # cblas gemm + vvexpf
endif()

# plain SCNet Sechet engine (macOS Lightweight tier): vendored from scnet_port's
# scnet_scratch.cpp; Accelerate-only for now (vDSP FFT) — Apple builds only,
# Windows keeps srf_stream_open_band for the Lightweight tier.
if(APPLE)
  add_library(srf_scnet STATIC src/scnet/scnet_net.cpp src/scnet/scnet_stream.cpp)
  target_include_directories(srf_scnet PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_SOURCE_DIR}/src/scnet)
  target_link_libraries(srf_scnet PUBLIC "-framework Accelerate")   # cblas_sgemm + vDSP
endif()

add_library(srf_stream STATIC src/srf_stream.cpp)
target_include_directories(srf_stream PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(srf_stream PUBLIC srf_net srf_dsp srf_band)
if(APPLE)
  target_link_libraries(srf_stream PUBLIC srf_scnet)
  target_compile_definitions(srf_stream PUBLIC SRF_HAVE_SCNET)
endif()

if(SRF_BUILD_TOOLS)
  add_executable(srf_compare tools/srf_compare.cpp)
  target_link_libraries(srf_compare PRIVATE srf_stream)
  add_executable(band_abi_check tools/band_abi_check.cpp)
  target_link_libraries(band_abi_check PRIVATE srf_stream)
  if(APPLE)
    add_executable(scnet_abi_check tools/scnet_abi_check.cpp)
    target_link_libraries(scnet_abi_check PRIVATE srf_stream)
  endif()
endif()
