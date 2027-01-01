cmake_minimum_required(VERSION 3.16)
project(auststudy LANGUAGES CXX)

find_program(CARGO cargo REQUIRED)
if(OHOS_ARCH STREQUAL "arm64-v8a")
    set(RUST_TARGET aarch64-unknown-linux-ohos)
elseif(OHOS_ARCH STREQUAL "x86_64")
    set(RUST_TARGET x86_64-unknown-linux-ohos)
else()
    message(FATAL_ERROR "Unsupported HarmonyOS ABI: ${OHOS_ARCH}")
endif()

set(RUST_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/rust")
set(RUST_BUILD "${CMAKE_CURRENT_BINARY_DIR}/cargo")
set(RUST_LIBRARY "${RUST_BUILD}/${RUST_TARGET}/release/libaust_study.a")
add_custom_command(
    OUTPUT "${RUST_LIBRARY}"
    COMMAND "${CARGO}" build --release --offline --locked
            --manifest-path "${RUST_SOURCE}/Cargo.toml"
            --target-dir "${RUST_BUILD}" --target "${RUST_TARGET}"
    DEPENDS rust/Cargo.toml rust/Cargo.lock rust/src/lib.rs
    VERBATIM
)
add_custom_target(study_rust DEPENDS "${RUST_LIBRARY}")
add_library(auststudy SHARED study_napi.cpp)
add_dependencies(auststudy study_rust)
target_link_libraries(auststudy PRIVATE "${RUST_LIBRARY}" libace_napi.z.so)
target_link_options(auststudy PRIVATE "-Wl,--exclude-libs,ALL")
