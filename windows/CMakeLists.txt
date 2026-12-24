cmake_minimum_required(VERSION 3.16)
set(CMAKE_POLICY_VERSION_MINIMUM 3.5)
project(ToobAmpWin VERSION 1.4.87 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()
set(CMAKE_CXX_FLAGS_RELEASE "-O2 -DNDEBUG")
set(CMAKE_C_FLAGS_RELEASE "-O2 -DNDEBUG")

set(TOOB_ROOT ${CMAKE_CURRENT_SOURCE_DIR}/..)
set(TOOB_SRC ${TOOB_ROOT}/src)
set(TOOB_MODULES ${TOOB_ROOT}/modules)
set(NA_DEPS ${TOOB_MODULES}/NeuralAudio/deps)

set(CMAKE_PROJECT_VERSION_PATCH ${PROJECT_VERSION_PATCH})

add_compile_definitions(
    WIN32 NOMINMAX _USE_MATH_DEFINES FLAC__NO_DLL
    NAM_SAMPLE_FLOAT=1 NAM_ENABLE_A2_FAST DISABLE_DENORMALS
)

set(Boost_USE_STATIC_LIBS ON)
find_package(Boost REQUIRED COMPONENTS iostreams)
find_package(PkgConfig REQUIRED)
pkg_check_modules(FLACPP REQUIRED flac++ flac ogg)
pkg_check_modules(LV2 REQUIRED IMPORTED_TARGET lv2)

# Submodule calls source_group() with an old signature that CMake 4 rejects; it only affects IDE grouping.
function(source_group)
endfunction()

set(BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(LIBSAMPLERATE_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LIBSAMPLERATE_INSTALL OFF CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
add_subdirectory(${TOOB_MODULES}/libsamplerate ${CMAKE_BINARY_DIR}/libsamplerate EXCLUDE_FROM_ALL)
add_subdirectory(${TOOB_MODULES}/NeuralAudio/NeuralAudio ${CMAKE_BINARY_DIR}/NeuralAudio EXCLUDE_FROM_ALL)

include(${CMAKE_CURRENT_SOURCE_DIR}/sources.cmake)

add_library(ToobAmp SHARED
    ${TOOB_WIN_SOURCES}
    ${TOOB_MODULES}/lv2cairo/src/lv2_plugin/Lv2Plugin.cpp
    $<TARGET_OBJECTS:NeuralAudio>
)
set_target_properties(ToobAmp PROPERTIES PREFIX "" OUTPUT_NAME "ToobAmp")

target_include_directories(ToobAmp PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/generated
    ${TOOB_SRC}
    ${TOOB_MODULES}
    ${TOOB_MODULES}/lv2cairo/src/lv2_plugin/include
    ${TOOB_MODULES}/lv2cairo/src/lv2c/include
    ${TOOB_MODULES}/NeuralAudio
    ${TOOB_MODULES}/libsamplerate/include
    ${TOOB_MODULES}/minimp3
    ${NA_DEPS}/RTNeural
    ${NA_DEPS}/math_approx
    ${NA_DEPS}/NeuralAmpModelerCore
    ${NA_DEPS}/RTNeural-NAM
)
target_include_directories(ToobAmp SYSTEM PRIVATE
    ${NA_DEPS}/NeuralAmpModelerCore/Dependencies/eigen
    ${NA_DEPS}/RTNeural/modules/Eigen
    ${NA_DEPS}/RTNeural/modules/json
    ${NA_DEPS}/RTNeural-NAM/wavenet
    ${NA_DEPS}/NeuralAmpModelerCore/Dependencies/nlohmann
)
target_compile_options(ToobAmp PRIVATE -Wno-attributes -fpermissive)

target_link_libraries(ToobAmp PRIVATE
    RTNeural math_approx samplerate
    Boost::iostreams
    PkgConfig::LV2
    -Wl,-Bstatic -lFLAC++ -lFLAC -logg -lz -Wl,-Bdynamic
)
target_include_directories(ToobAmp SYSTEM PRIVATE ${FLACPP_INCLUDE_DIRS})
target_link_directories(ToobAmp PRIVATE ${FLACPP_LIBRARY_DIRS})
target_link_options(ToobAmp PRIVATE -static -static-libgcc -static-libstdc++)

# Bundle: ToobAmp.lv2 with ttl, modgui, models, resources and the DLL.
set(BUNDLE ${CMAKE_BINARY_DIR}/ToobAmp.lv2)
file(MAKE_DIRECTORY ${BUNDLE})
file(GLOB TTL_INS ${TOOB_SRC}/ToobAmp.lv2/ttl.in/*.ttl.in)
foreach(f ${TTL_INS})
    get_filename_component(n ${f} NAME)
    string(REGEX REPLACE "\\.in$" "" out ${n})
    configure_file(${f} ${BUNDLE}/${out})
endforeach()
file(READ ${BUNDLE}/manifest.ttl MANIFEST)
string(REPLACE "ToobAmp.so" "ToobAmp.dll" MANIFEST "${MANIFEST}")
file(WRITE ${BUNDLE}/manifest.ttl "${MANIFEST}")

add_custom_command(TARGET ToobAmp POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy $<TARGET_FILE:ToobAmp> ${BUNDLE}/ToobAmp.dll
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${TOOB_SRC}/ToobAmp.lv2/ttl ${BUNDLE}
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${TOOB_SRC}/ToobAmp.lv2/modgui ${BUNDLE}/modgui
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${TOOB_SRC}/ToobAmp.lv2/models ${BUNDLE}/models
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${TOOB_SRC}/resources ${BUNDLE}/resources
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${TOOB_ROOT}/impulseFiles/reverb ${BUNDLE}/impulseFiles/reverb
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${TOOB_ROOT}/impulseFiles/CabIR ${BUNDLE}/impulseFiles/CabIR
    COMMAND ${CMAKE_COMMAND} -E copy ${TOOB_ROOT}/MPL-2.0.md ${BUNDLE}
)
