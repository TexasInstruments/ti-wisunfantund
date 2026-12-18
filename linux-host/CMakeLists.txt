cmake_minimum_required(VERSION 3.15)
include(CMakeDependentOption)

project(wisun-rcp-host VERSION 1.0
                  DESCRIPTION "TI Wi-SUN FAN Border Router"
                  LANGUAGES C CXX)

# Where the Wi-SUN stack sources come from. Two layouts are supported:
#
#   1. WISUN_NANOSTACK_ROOT (BeagleBone Black and PocketBeagle 2 builds): the ti-wisun-nanostack
#      repository, used directly in its own layout (nanostack/, frameworks/, mbedtls/, source/ti/).
#      The boards/*/scripts/build_*.py scripts pass the git submodule third_party/ti-wisun-nanostack.
#   2. WISUN_SDK_ROOT (cc13xx and Docker builds, unchanged): a TI SDK style tree, by default
#      src/lprf-dallas-wisunfan, laid out as source/third_party/... and source/ti/...
#
# CMakeSources.cmake and the lists below name every file as <src/lprf-dallas-wisunfan>/source/...
# (the SDK layout). The rewrite rules further down map that prefix to the chosen tree, so the file
# lists are the same for both layouts and no symbolic links are needed.
set(WISUN_NANOSTACK_ROOT "" CACHE PATH "ti-wisun-nanostack checkout used directly (BBB / PB2); empty = use WISUN_SDK_ROOT")
if(WISUN_NANOSTACK_ROOT)
    get_filename_component(WISUN_NANOSTACK_ROOT "${WISUN_NANOSTACK_ROOT}" ABSOLUTE)
    if(NOT EXISTS "${WISUN_NANOSTACK_ROOT}/source/ti/ti_wisunfan/rcp/rcp_host.c")
        message(FATAL_ERROR "WISUN_NANOSTACK_ROOT=${WISUN_NANOSTACK_ROOT} has no source/ti/ti_wisunfan/rcp/rcp_host.c. "
                            "The ti-wisun-nanostack submodule is not checked out: run "
                            "'git submodule update --init third_party/ti-wisun-nanostack'")
    endif()
    # Every SDK file is read through the rewrite rules, so the SDK variable points at the same tree
    set(WISUN_SDK_ROOT "${WISUN_NANOSTACK_ROOT}" CACHE PATH "Matching Wi-SUN SDK source root" FORCE)
else()
    # Preserve the bundled SDK default while allowing out-of-tree cross builds.
    set(WISUN_SDK_ROOT "${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan" CACHE PATH "Matching Wi-SUN SDK source root")
    get_filename_component(WISUN_SDK_ROOT "${WISUN_SDK_ROOT}" ABSOLUTE)
    if(NOT EXISTS "${WISUN_SDK_ROOT}/source/ti/ti_wisunfan/rcp/rcp_host.c")
        message(FATAL_ERROR "Missing Wi-SUN SDK sources; set WISUN_SDK_ROOT to a matching SDK")
    endif()
endif()
set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(THREADS_PREFER_PTHREAD_FLAG ON)
find_package(Threads REQUIRED)
include(CMakeSources.cmake)

# Add your source files here
set(SOURCES
    # RCP Code
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/rcp/rcp_host.c
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/rcp/rcp_mcps_sap.c
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/rcp/rcp_mlme.c
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/rcp/rcp_queue.c

    # INI Parser C++ files
    ${PROJECT_SOURCE_DIR}/src/ini_parser/IniFile.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/IniSection.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/UartSection.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/SpiSection.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/NcpSection.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/DhcpSection.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/RadiusSection.cpp
    ${PROJECT_SOURCE_DIR}/src/ini_parser/CfgParser.cpp

    # NV Code
    ${PROJECT_SOURCE_DIR}/src/nv/nv_linux.c

    # Gateway Common Code
    ${PROJECT_SOURCE_DIR}/src/gateway_common/linux/linux_specific.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/linux/linux_uart.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/linux/linux_spi.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/linux/gpio_line.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/linux/linux_ftdi_io.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/debug_helpers.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/fatal.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/fifo.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/hexline.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/ini_file.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/log.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/log_ini.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/mutex.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/rand_data.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_common.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_file.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_mem.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_socket_client.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_socket_ini.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_socket_private.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_socket_server.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/stream_uart_ini.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/mpsse_spi.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/trx_spi_log.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/trx_spi_core.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/trx_spi_link.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/threads.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/timer.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/timer_cb.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/ti_semaphore.c
    ${PROJECT_SOURCE_DIR}/src/gateway_common/src/unix_fdrw.c
    
    # MT related code
    # api folder
    ${PROJECT_SOURCE_DIR}/src/mt_interface/api/src/api_mac.c
    ${PROJECT_SOURCE_DIR}/src/mt_interface/api/src/mt_msg_dbg_core.c
    ${PROJECT_SOURCE_DIR}/src/mt_interface/api/src/mt_msg_dbg_load.c
    ${PROJECT_SOURCE_DIR}/src/mt_interface/api/src/mt_msg_ini.c
    ${PROJECT_SOURCE_DIR}/src/mt_interface/api/src/mt_msg.c    
)

set(ti_wisunfan_nanostack_include_dirs
    # Generic
    ${PROJECT_SOURCE_DIR}/src/platform_layer_port/mbednanostack2linux/nanostack/nanostack-hal-mbed-cmsis-rtos
    ${PROJECT_SOURCE_DIR}/src/platform_layer_port/mbednanostack2linux/platform
    ${PROJECT_SOURCE_DIR}/src/platform_layer_port/mbedtls2linux/platform
    ${PROJECT_SOURCE_DIR}/src/platform_layer_port/mbedtls2linux/mbedtls/mbed-crypto

    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/NWK_INTERFACE/Include
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/wisunfan_mac/high_level
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/6LoWPAN/ws
    ${PROJECT_SOURCE_DIR}/src/ini_parser

    # NV Code
    ${PROJECT_SOURCE_DIR}/src
    ${PROJECT_SOURCE_DIR}/src/nv
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source

    # RCP Code
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/rcp
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/wisunfan_mac/services/saddr
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/wisunfan_mac/hal/platform/

    # Gateway Common Code
    ${PROJECT_SOURCE_DIR}/src/gateway_common/inc
    # MT related code
    ${PROJECT_SOURCE_DIR}/src/mt_interface/api/inc
    
    # NCP Interface
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/core/
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/include/
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/include/openthread
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/config
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/ncp
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/core/common
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/lib/spinel/
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/examples/ncp_ftd
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/core/utils
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/examples/platforms
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/examples/ncp_ftd/platform
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/src/core/thread
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/ncp_interface/examples/ncp_ftd/platform/nv
    
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/ti/ti_wisunfan/apps/common/include
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/CCM_lib/mbedOS
    
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/mbed-client-randlib
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/mbed-client-randlib/mbed-client-randlib
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/mbed-client-randlib/mbed-client-randlib/platform
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/mbed-coap
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/mbed-coap/source/include
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/mbed-trace
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/nanostack-libservice
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/nanostack-libservice/mbed-client-libservice
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks/nanostack-libservice/mbed-client-libservice/platform
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/coap-service/coap-service
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/coap-service/source/include
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/mbed-mesh-api
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/mbed-mesh-api/mbed-mesh-api
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/mbed-mesh-api/source
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/mbed-mesh-api/source/include
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/nanostack-hal-mbed-cmsis-rtos
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack-eventloop
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack-eventloop/nanostack-event-loop
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack-eventloop/nanostack-event-loop/platform
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack-eventloop/source
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack-eventloop/source
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/6LowPAN
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/6LoWPAN/MAC
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/6LoWPAN/Thread
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Common_Protocols
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Core/include
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/DHCPv6_client
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/libDHCPv6
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/libNET/src
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Security/PANA
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/fnv_hash
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/hmac
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/load_balance
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/mdns
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/mdns/fnet
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/mdns/fnet/fnet_stack
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/mdns/fnet/fnet_stack/services/mdns
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/mdns/fnet/fnet_stack/services/serial
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/mdns/fnet/fnet_stack/stack
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/pan_blacklist
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/utils
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/source/Service_Libs/whiteboard
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/ti_wisunfan/mbedtls
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/ti_wisunfan/mbedtls/inc
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/ti_wisunfan/mbedtls/platform/COMPONENT_PSA_SRV_IMPL
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/ti_wisunfan/mbedtls/platform/COMPONENT_PSA_SRV_IMPL/COMPONENT_NSPE
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/ti_wisunfan/mbedtls/platform/inc
    
    ${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack/sal-stack-nanostack/nanostack
)

# Override SDK roots without changing the existing source/include manifests.
foreach(list_name SOURCES SOURCES_COMMON_NANOSTACK ti_wisunfan_nanostack_include_dirs)
    set(resolved_paths "")
    foreach(path IN LISTS ${list_name})
        if(WISUN_NANOSTACK_ROOT)
            # SDK layout -> ti-wisun-nanostack layout. The build uses exactly these four path families,
            # and the first three sit one level higher in ti-wisun-nanostack than in a TI SDK.
            string(REPLACE "${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/nanostack"
                           "${WISUN_NANOSTACK_ROOT}/nanostack" path "${path}")
            string(REPLACE "${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/mbed/frameworks"
                           "${WISUN_NANOSTACK_ROOT}/frameworks" path "${path}")
            string(REPLACE "${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan/source/third_party/ti_wisunfan/mbedtls"
                           "${WISUN_NANOSTACK_ROOT}/mbedtls" path "${path}")
            # source/ti/... is the same in both layouts
            string(REPLACE "${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan" "${WISUN_NANOSTACK_ROOT}" path "${path}")
        else()
            string(REPLACE "${PROJECT_SOURCE_DIR}/src/lprf-dallas-wisunfan" "${WISUN_SDK_ROOT}" path "${path}")
        endif()
        list(APPEND resolved_paths "${path}")
    endforeach()
    set(${list_name} "${resolved_paths}")
endforeach()

# SUN OFDM option 1 MCS6 (Wi-SUN PhyModeId 0x26, 2400 kbit/s, NA channel plan 5).
#
# OFDM support is part of the SDK sources (WISUN_SDK_ROOT): the rcp/ host code sends the OFDM
# PHY_INIT, and the NCP has the vendor property SPINEL_PROP_VENDOR_PHY_PROFILE with the profile
# table in apps/common/include/phy_profile.h. The PHY is switched at run time with
#     wfanctl set NCP:PhyProfile ofdm-o1-mcs6     (and "fsk" to go back)
# before the interface is brought up. Needs the layered CC1407 RCP image (artifacts/rcp_trx.bin);
# ti-wisun-nanostack (source/ti/) and in the lprf-dallas-wisunfan branch feat/ofdm-phy-profile.
#
# WISUN_OFDM_O1_MCS6 only chooses the profile the host boots with (OFF = FSK, ON = OFDM), for
# setups that cannot send wfanctl commands before the network starts.
option(WISUN_OFDM_O1_MCS6 "Boot the host with the SUN OFDM option 1 MCS6 profile instead of FSK" OFF)
if (WISUN_OFDM_O1_MCS6)
    add_compile_definitions(WISUN_OFDM_O1_MCS6)
endif()

# Fail at configure time, not with a confusing compile error, when the SDK lacks the OFDM changes.
if(NOT EXISTS "${WISUN_SDK_ROOT}/source/ti/ti_wisunfan/apps/common/include/phy_profile.h")
    message(FATAL_ERROR "WISUN_SDK_ROOT=${WISUN_SDK_ROOT} has no apps/common/include/phy_profile.h: "
                        "use an SDK with the OFDM / PHY profile changes (ti-wisun-nanostack or "
                        "lprf-dallas-wisunfan feat/ofdm-phy-profile)")
endif()
file(STRINGS "${WISUN_SDK_ROOT}/source/ti/ti_wisunfan/rcp/rcp_types.h" OFDM_PHY_INIT_FIELD REGEX "ofdm_option")
if(NOT OFDM_PHY_INIT_FIELD)
    message(FATAL_ERROR "WISUN_SDK_ROOT=${WISUN_SDK_ROOT}: rcp_types.h has no ofdm_option in PHY_INIT; "
                        "use an SDK with the OFDM changes")
endif()

# Settings shared by the border router and the router node (ti_wisunfan_ofdm.h)
include_directories(${PROJECT_SOURCE_DIR}/apps/common)

# Add debug flag
add_compile_options(-g -fdiagnostics-color=always)

# FT232H (USB) SPI backend: needs libftdi1-dev. ON by default if the library is found;
# without it "backend = ftdi" reports a clear error at runtime and everything else works.
option(ENABLE_FTDI_SPI "Build the FT232H (libftdi1) SPI backend" ON)
set(FTDI_LIBS "")
if (ENABLE_FTDI_SPI)
    find_package(PkgConfig QUIET)
    if (PkgConfig_FOUND)
        pkg_check_modules(LIBFTDI1 QUIET libftdi1)
    endif()
    if (LIBFTDI1_FOUND)
        message(STATUS "FT232H SPI backend enabled (libftdi1 ${LIBFTDI1_VERSION})")
        add_compile_definitions(ENABLE_FTDI_SPI)
        include_directories(${LIBFTDI1_INCLUDE_DIRS})
        link_directories(${LIBFTDI1_LIBRARY_DIRS})
        set(FTDI_LIBS ${LIBFTDI1_LIBRARIES})
    else()
        message(STATUS "libftdi1 not found: FT232H SPI backend disabled (apt install libftdi1-dev)")
    endif()
endif()

# libgpiod: 1.x (BeagleBone Black) or 2.x (PocketBeagle 2 and current Debian). The API is
# detected by compiling and linking a probe with the target compiler, which also works when
# cross compiling. GPIOD_PREFIX points at a staged cross-built libgpiod (include/ and lib/).
set(GPIOD_PREFIX "" CACHE PATH "Optional prefix holding the target libgpiod (include/gpiod.h, lib/libgpiod.a)")
include(CheckCSourceCompiles)
if (GPIOD_PREFIX)
    include_directories(${GPIOD_PREFIX}/include)
    link_directories(${GPIOD_PREFIX}/lib)
    set(CMAKE_REQUIRED_INCLUDES ${GPIOD_PREFIX}/include)
    set(CMAKE_REQUIRED_LINK_OPTIONS -L${GPIOD_PREFIX}/lib)
endif()
set(CMAKE_REQUIRED_LIBRARIES gpiod)
check_c_source_compiles("#include <gpiod.h>
int main(void) { return gpiod_api_version() != 0; }" GPIOD_API_V2)
check_c_source_compiles("#include <gpiod.h>
int main(void) { return gpiod_chip_open_by_name(\"gpiochip0\") != 0; }" GPIOD_API_V1)
unset(CMAKE_REQUIRED_LIBRARIES)
unset(CMAKE_REQUIRED_INCLUDES)
unset(CMAKE_REQUIRED_LINK_OPTIONS)
if (GPIOD_API_V2)
    message(STATUS "libgpiod 2.x API")
    add_compile_definitions(GPIOD_API_V2)
elseif (GPIOD_API_V1)
    message(STATUS "libgpiod 1.x API")
else()
    message(FATAL_ERROR "libgpiod not found for the target compiler. Install it, or pass -DGPIOD_PREFIX=<prefix>")
endif()
set(GPIOD_LIBRARY gpiod)

# Add optimization flags
# add_compile_options(-O3 -march=native)

# Use Ninja as the default generator
set(CMAKE_GENERATOR "Ninja" CACHE INTERNAL "Default generator")

# Enable LTO
# set(CMAKE_INTERPROCEDURAL_OPTIMIZATION TRUE)

# Set the output directory for any executables
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

# Add subdirectories for BR and RN applications
add_subdirectory(apps/border_router_nanostack_tirf)
add_subdirectory(apps/router_node_nanostack_tirf)