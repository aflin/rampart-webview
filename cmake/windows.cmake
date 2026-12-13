# windows.cmake -- native Windows build of rampart-webview (llvm-mingw: clang
# with the UCRT), matching rampart's own Windows build.
#
# Included by CMakeLists.txt.  From a shell with llvm-mingw, CMake and Ninja
# on PATH, and a rampart built for Windows:
#
#   cmake -S . -B build-win -G Ninja -DCMAKE_BUILD_TYPE=Release -DRP_PATH=C:/src/rampart/build-win
#   cmake --build build-win
#   cmake --install build-win        # into RP_PATH's modules directory
#
# The webview library uses WebView2 here; its CMake fetches Microsoft's
# WebView2 SDK package (headers) from nuget.org at configure time, and
# webview::compat_mingw supplies the EventToken.h that MinGW lacks.  The
# WebView2 runtime itself ships with Windows 10/11.
#
# A DLL cannot leave rampart's API unresolved for the loader to find in the
# executable, so the module links rampart.exe's import library.
#
# RP_PATH is rampart's process.installPath: an install prefix, or the
# build-win directory of a rampart build tree (then the headers come from
# its source tree).

if(NOT RP_PATH)
  find_program(RAMPART_EXECUTABLE rampart)
  if(NOT RAMPART_EXECUTABLE)
    message(FATAL_ERROR "rampart not found in PATH (or pass -DRP_PATH=<rampart install prefix or build-win directory>)")
  endif()
  execute_process(
    COMMAND ${RAMPART_EXECUTABLE} -c "console.log(process.installPath)"
    RESULT_VARIABLE _res OUTPUT_VARIABLE RP_PATH ERROR_VARIABLE _err
    OUTPUT_STRIP_TRAILING_WHITESPACE)
  if(NOT _res EQUAL 0)
    message(FATAL_ERROR "rampart get installPath failed: ${_err}")
  endif()
endif()
file(TO_CMAKE_PATH "${RP_PATH}" RP_PATH)

function(wv_win_find OUTVAR WHAT)
  set(found "")
  foreach(cand ${ARGN})
    if(EXISTS "${cand}")
      get_filename_component(found "${cand}" ABSOLUTE)
      break()
    endif()
  endforeach()
  if(NOT found)
    list(JOIN ARGN "\n  " _c)
    message(FATAL_ERROR "rampart-webview: ${WHAT} not found; looked for:\n  ${_c}")
  endif()
  set(${OUTVAR} "${found}" PARENT_SCOPE)
endfunction()

wv_win_find(_rp_h "rampart.h"
  "${RP_PATH}/include/rampart.h"
  "${RP_PATH}/../src/include/rampart.h")
get_filename_component(_rp_inc "${_rp_h}" DIRECTORY)
set(RAMPART_INCLUDE "${_rp_inc}" CACHE PATH "Rampart include directory" FORCE)

wv_win_find(RP_IMPLIB "rampart's import library (librampart.dll.a)"
  "${RP_PATH}/librampart.dll.a"
  "${RP_PATH}/lib/librampart.dll.a"
  "${RP_PATH}/bin/librampart.dll.a")

# install beside rampart's other modules
set(RAMPART_MODULES_PATH "${RP_PATH}/modules")

message(STATUS "rampart-webview (Windows): headers ${RAMPART_INCLUDE}, "
               "import library ${RP_IMPLIB}, modules ${RAMPART_MODULES_PATH}")

wv_win_find(_rp_compat_h "rampart's compat layer (rp_compat.h)"
  "${RP_PATH}/include/compat/rp_compat.h"
  "${RP_PATH}/../src/compat/win/include/rp_compat.h")
get_filename_component(RP_COMPAT_INC "${_rp_compat_h}" DIRECTORY)

# wv_win_module(<target>): what the module DLL needs on Windows -- rampart.h
# expects the compat layer (sys/queue.h and the POSIX names), force-included
# into the C source as for rampart's own modules; the C++ webview library is
# left alone
function(wv_win_module target)
  target_compile_definitions(${target} PRIVATE _WIN32_WINNT=0x0A00)
  target_include_directories(${target} BEFORE PRIVATE ${RP_COMPAT_INC})
  target_compile_options(${target} PRIVATE
    "$<$<COMPILE_LANGUAGE:C>:SHELL:-include \"${RP_COMPAT_INC}/rp_compat.h\">")
  target_link_libraries(${target} PRIVATE "${RP_IMPLIB}")
  # the toolchain runtime (libc++, libunwind) is linked in, not shipped as
  # DLLs; pthread functions come from rampart.exe through RP_IMPLIB
  target_link_options(${target} PRIVATE -static)
endfunction()
