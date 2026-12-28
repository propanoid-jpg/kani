# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
target_include_directories(cadical PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
target_compile_options(cadical PRIVATE "/FI${CMAKE_CURRENT_SOURCE_DIR}/compat.h" /permissive-)
target_compile_definitions(cadical PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN _CRT_SECURE_NO_WARNINGS NUNLOCKED)
set_property(TARGET cadical PROPERTY C_STANDARD 11)
target_link_libraries(cadical Psapi)
