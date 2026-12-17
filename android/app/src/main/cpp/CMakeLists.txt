cmake_minimum_required(VERSION 3.18.1)
project(peercenter_sip LANGUAGES C)

set(THIRD_PARTY_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party")
set(ABI_LIB_DIR "${THIRD_PARTY_DIR}/${ANDROID_ABI}/lib")

include_directories(
    "${THIRD_PARTY_DIR}/include"
    "${THIRD_PARTY_DIR}/include/re"
)

add_library(baresip STATIC IMPORTED)
set_target_properties(baresip PROPERTIES IMPORTED_LOCATION "${ABI_LIB_DIR}/libbaresip.a")

add_library(re STATIC IMPORTED)
set_target_properties(re PROPERTIES IMPORTED_LOCATION "${ABI_LIB_DIR}/libre.a")

add_library(opus STATIC IMPORTED)
set_target_properties(opus PROPERTIES IMPORTED_LOCATION "${ABI_LIB_DIR}/libopus.a")

add_library(ssl STATIC IMPORTED)
set_target_properties(ssl PROPERTIES IMPORTED_LOCATION "${ABI_LIB_DIR}/libssl.a")

add_library(crypto STATIC IMPORTED)
set_target_properties(crypto PROPERTIES IMPORTED_LOCATION "${ABI_LIB_DIR}/libcrypto.a")

add_library(peercenter_sip SHARED baresip_jni.c)

target_link_options(peercenter_sip PRIVATE "-Wl,-Bsymbolic")

target_link_libraries(peercenter_sip
    baresip
    re
    opus
    ssl
    crypto
    OpenSLES
    android
    log
    z
    m
    dl
)
