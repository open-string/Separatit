# SubRoFormer streaming engine — the SubRoFormer S' streaming music-source-separation runtime, vendored from
# research/ggml_subroformer (dsp.cpp + net.cpp + the C ABI wrapper srf_stream.cpp, on a patched
# ggml copy whose Metal backend carries the SRF custom ops).
#
# Builds the srf_stream static library that scripts/build.sh links into Seperatit.
# The app build bundles the S' model from models/.
cmake_minimum_required(VERSION 3.21)
project(sonicanvas_sprime LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

set(GGML_DIR "${CMAKE_CURRENT_SOURCE_DIR}/ggml_custom" CACHE PATH "ggml sources" FORCE)
option(SRF_USE_METAL "Build the Apple Metal backend" ${APPLE})
set(GGML_METAL ${SRF_USE_METAL} CACHE BOOL "" FORCE)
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

add_library(srf_stream STATIC src/srf_stream.cpp)
target_include_directories(srf_stream PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(srf_stream PUBLIC srf_net srf_dsp)
