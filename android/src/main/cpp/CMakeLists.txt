cmake_minimum_required(VERSION 3.22)
project(auststudy LANGUAGES C)

find_program(CARGO cargo REQUIRED)
if(ANDROID_ABI STREQUAL "arm64-v8a")
    set(RUST_TARGET aarch64-linux-android)
elseif(ANDROID_ABI STREQUAL "armeabi-v7a")
    set(RUST_TARGET armv7-linux-androideabi)
elseif(ANDROID_ABI STREQUAL "x86_64")
    set(RUST_TARGET x86_64-linux-android)
else()
    message(FATAL_ERROR "Unsupported Android ABI: ${ANDROID_ABI}")
endif()

get_filename_component(ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../../.." ABSOLUTE)
set(RUST_SOURCE "${ROOT}/product/entry/src/main/cpp/rust")
set(RUST_BUILD "${CMAKE_CURRENT_BINARY_DIR}/cargo")
set(RUST_LIBRARY "${RUST_BUILD}/${RUST_TARGET}/release/libaust_study.a")
add_custom_command(
    OUTPUT "${RUST_LIBRARY}"
    COMMAND "${CARGO}" build --locked --offline --release --target "${RUST_TARGET}"
            --manifest-path "${RUST_SOURCE}/Cargo.toml" --target-dir "${RUST_BUILD}"
    DEPENDS "${RUST_SOURCE}/Cargo.toml" "${RUST_SOURCE}/Cargo.lock" "${RUST_SOURCE}/src/lib.rs"
    VERBATIM
)
add_custom_target(study_rust DEPENDS "${RUST_LIBRARY}")
add_library(auststudy SHARED study_jni.c)
add_dependencies(auststudy study_rust)
target_include_directories(auststudy PRIVATE "${ROOT}/ios/Config")
target_link_libraries(auststudy PRIVATE "${RUST_LIBRARY}" log dl m)
target_link_options(auststudy PRIVATE "-Wl,--exclude-libs,ALL" "-Wl,-z,max-page-size=16384")
