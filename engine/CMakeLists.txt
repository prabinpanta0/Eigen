cmake_minimum_required(VERSION 3.20)
project(eigen_engine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

add_library(matcalc SHARED src/matcalc.cpp)
target_include_directories(matcalc PUBLIC include)
target_compile_options(matcalc PRIVATE -Wall -Wextra)
# Export the C API symbols (dllexport on Windows/MSVC, see matcalc.h).
target_compile_definitions(matcalc PRIVATE EIGEN_BUILDING_ENGINE)

include(GNUInstallDirs)
install(TARGETS matcalc
  LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
  ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES include/matcalc.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})

include(CTest)
if(BUILD_TESTING)
  add_executable(eigen_cpp_tests tests/matcalc_test.cpp)
  target_link_libraries(eigen_cpp_tests PRIVATE matcalc)
  add_test(
    NAME vectors
    COMMAND eigen_cpp_tests ${CMAKE_CURRENT_SOURCE_DIR}/../tests/vectors.txt)
endif()
