# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
cmake_minimum_required(VERSION 3.15)
project(kissat C)
file(GLOB sources "src/*.c")
list(REMOVE_ITEM sources "${CMAKE_CURRENT_SOURCE_DIR}/src/resources.c")
add_executable(kissat ${sources} windows.c)
target_compile_options(kissat PRIVATE /std:c11 /FIcompat.h)
target_compile_definitions(kissat PRIVATE SAFE QUIET _CRT_SECURE_NO_WARNINGS)
target_include_directories(kissat PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/msvc")
target_link_options(kissat PRIVATE /STACK:16777216)
