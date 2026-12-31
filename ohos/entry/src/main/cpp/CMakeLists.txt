cmake_minimum_required(VERSION 3.16)
project(bilimpv LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_SKIP_RPATH TRUE)

if(NOT OHOS_ARCH STREQUAL "arm64-v8a")
  message(FATAL_ERROR "The pinned OHOS libmpv release supports arm64-v8a only")
endif()

add_library(mpv SHARED IMPORTED)
set_target_properties(mpv PROPERTIES IMPORTED_LOCATION
  "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/${OHOS_ARCH}/libmpv.so")

add_library(mpv_dependencies SHARED IMPORTED)
set_target_properties(mpv_dependencies PROPERTIES IMPORTED_LOCATION
  "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/${OHOS_ARCH}/libdep.so"
  IMPORTED_SONAME "libdep.so")
set_target_properties(mpv PROPERTIES IMPORTED_SONAME "libmpv.so"
  IMPORTED_LINK_DEPENDENT_LIBRARIES mpv_dependencies)
foreach(player_library IN ITEMS libmpv.so libdep.so)
  if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/${OHOS_ARCH}/${player_library}")
    message(FATAL_ERROR "Missing reviewed player dependency: ${player_library}")
  endif()
endforeach()

add_library(bilimpv SHARED bilimpv.cpp mpv_session.cpp player_codec_capability.cpp)
target_include_directories(bilimpv PRIVATE third_party/mpv/include)
target_compile_options(bilimpv PRIVATE
  -Wall -Wextra -Werror -Wno-unused-command-line-argument
  -fvisibility=hidden -fvisibility-inlines-hidden
  $<$<NOT:$<CONFIG:Debug>>:-O2>
  $<$<NOT:$<CONFIG:Debug>>:-ffunction-sections>
  $<$<NOT:$<CONFIG:Debug>>:-fdata-sections>)
target_link_libraries(bilimpv PRIVATE mpv libace_napi.z.so libnative_display_manager.so
  libnative_window.so libhilog_ndk.z.so libnative_media_codecbase.so)

# Resolve the carrier at link time; do not embed a development-machine RPATH.
target_link_options(bilimpv PRIVATE
  "-Wl,-rpath-link,${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/${OHOS_ARCH}"
  $<$<NOT:$<CONFIG:Debug>>:-Wl,--gc-sections>
  $<$<NOT:$<CONFIG:Debug>>:-Wl,--as-needed>)

# Local DASH muxing uses the system AVCodec Kit, independently of the player.
add_library(biliavmux SHARED bili_avmux.cpp)
target_compile_options(biliavmux PRIVATE
  -Wall -Wextra -Werror -Wno-unused-command-line-argument
  -fvisibility=hidden -fvisibility-inlines-hidden
  $<$<NOT:$<CONFIG:Debug>>:-O2>
  $<$<NOT:$<CONFIG:Debug>>:-ffunction-sections>
  $<$<NOT:$<CONFIG:Debug>>:-fdata-sections>)
target_link_libraries(biliavmux PRIVATE libace_napi.z.so libnative_media_avsource.so libnative_media_avdemuxer.so libnative_media_avmuxer.so libnative_media_core.so libnative_media_codecbase.so)
target_link_options(biliavmux PRIVATE
  $<$<NOT:$<CONFIG:Debug>>:-Wl,--gc-sections>
  $<$<NOT:$<CONFIG:Debug>>:-Wl,--as-needed>)
