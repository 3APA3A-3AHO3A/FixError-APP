cmake_minimum_required(VERSION 3.22)
project(fxlaunch C)

# Запуск ядра отдельным процессом с передачей дескриптора TUN.
add_library(fxlaunch SHARED launcher.c)
target_compile_options(fxlaunch PRIVATE -Wall -Wextra -Werror)
target_link_libraries(fxlaunch log)
