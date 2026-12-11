cmake_minimum_required(VERSION 3.25)
project(cohear_visual_studio LANGUAGES CXX)

if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/third_party/cohear/CMakeLists.txt")
  message(FATAL_ERROR "cohear source missing. Run scripts/fetch-cohear.ps1 or scripts/fetch-cohear.sh first.")
endif()

set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
add_subdirectory(third_party/cohear)
