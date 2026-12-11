cmake_minimum_required(VERSION 3.10)
project(ozark-modulesd CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt5 COMPONENTS Core DBus Network SerialPort REQUIRED)

add_executable(ozark-modulesd main.cpp modules.cpp finder.cpp espota.cpp)
target_compile_options(ozark-modulesd PRIVATE -Wall -Wextra)
target_link_libraries(ozark-modulesd Qt5::Core Qt5::DBus Qt5::Network Qt5::SerialPort)

include(GNUInstallDirs)
install(TARGETS ozark-modulesd DESTINATION ${CMAKE_INSTALL_BINDIR})
