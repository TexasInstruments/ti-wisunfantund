#include "CfgParser.hpp"
#include <cstdio>
#include <iostream>
#include <cstring>
#include <algorithm>

#include "ws_config.h"

#define TRACE_GROUP "cfgp"

CfgParser::CfgParser() {
    iniFile = nullptr;
}

CfgParser::~CfgParser() {
    if (iniFile) {
        iniFile.reset();
    }
}

template <typename T>
std::shared_ptr<T> CfgParser::getTypedSection(const std::string& name) const {
    static_assert(std::is_base_of<IniSection, T>::value, "getTypedSection() can only be called with a subclass of IniSection");
    if (!iniFile) {
        return nullptr;
    }
    
    auto section = iniFile->getSection(name);
    if (!section) {
        return nullptr;
    }
    
    return std::dynamic_pointer_cast<T>(section);
}

bool CfgParser::parse(int argc, char** argv) {
    if (argc < 2) {
        tr_err("No configuration file provided!");
        return false;
    }
    
    // Create a new IniFile Object and parse the config file
    iniFile = std::make_unique<IniFile>(argv[1]);
    
    // Register section handlers
    auto uartSection = std::make_shared<UartSection>("uart-cfg");
    auto spiSection = std::make_shared<SpiSection>("spi-cfg");
    uartSection->setSpiAlternative(spiSection);
    iniFile->registerSection("uart-cfg", uartSection);
    iniFile->registerSection("spi-cfg", spiSection);
    iniFile->registerSection("ncp-cfg", std::make_shared<NcpSection>("ncp-cfg"));
    iniFile->registerSection("dhcp-cfg", std::make_shared<DhcpSection>("dhcp-cfg"));
    iniFile->registerSection("radius-cfg", std::make_shared<RadiusSection>("radius-cfg"));
    
    // Parse the INI file
    if (!iniFile->parse()) {
        return false;
    }

    // Command line GPIO options (after the cfg file) override the file
    return applyCommandLine(argc, argv, spiSection);
}

bool CfgParser::applyCommandLine(int argc, char** argv, const std::shared_ptr<SpiSection>& spi) {
    static const char* const kOptions[] = {
        "int-chip", "int-line", "int-gpio", "int-bias", "reset-chip", "reset-line", "reset-gpio",
        "devname", "speed"
    };
    bool any = false;

    for (int i = 2; i < argc; i++) {
        std::string arg = argv[i];
        std::string key;
        std::string value;
        bool known = false;

        if (arg == "-h" || arg == "--help") {
            printCommandLineHelp();
            return false;
        }
        if (arg.compare(0, 2, "--") != 0) {
            tr_err("Unexpected argument '%s' (options start with --, see --help)", arg.c_str());
            return false;
        }
        key = arg.substr(2);
        const size_t equals = key.find('=');
        if (equals != std::string::npos) {
            value = key.substr(equals + 1);
            key = key.substr(0, equals);
        } else if (i + 1 < argc) {
            value = argv[++i];
        } else {
            tr_err("Option --%s needs a value", key.c_str());
            return false;
        }
        for (const char* option : kOptions) {
            if (key == option) {
                known = true;
            }
        }
        if (!known) {
            tr_err("Unknown option --%s (see --help)", key.c_str());
            return false;
        }
        spi->overrideGpio(key.c_str(), value);
        any = true;
    }
    if (any && !spi->validate()) {
        tr_err("Command line options rejected: see the messages above");
        return false;
    }
    return true;
}

void CfgParser::printCommandLineHelp() {
    printf("usage: wisun-rcp-host-{br|rn} <cfg-file> [options]\n"
           "  GPIO options override the [spi-cfg] section of the cfg file:\n"
           "  --int-chip <chip>    INT chip: gpiochipN, /dev/gpiochipN or label (for example 600000.gpio)\n"
           "  --int-line <n>       INT line offset within that chip\n"
           "  --int-gpio <n>       INT global GPIO number (BeagleBone Black numbering, chip = n / 32)\n"
           "  --int-bias <mode>    as-is | pull-up | pull-down | disabled\n"
           "  --reset-chip <chip>  optional RESET chip\n"
           "  --reset-line <n>     optional RESET line offset\n"
           "  --reset-gpio <n>     optional RESET global GPIO number\n"
           "  --devname <path>     spidev node, for example /dev/spidev1.0\n"
           "  --speed <hz>         SPI clock, 4000000 maximum\n"
           "  Options accept --name value or --name=value. int-chip/int-line win over int-gpio.\n");
}

void CfgParser::applySettings(struct uart_cfg **u_cfg_ptr, uint16_t *ncp_socket_port, struct spi_cfg **spi_cfg_ptr) {
    auto spiSection = getTypedSection<SpiSection>("spi-cfg");
    bool useSpi = false;
    if (spi_cfg_ptr != nullptr && spiSection && spiSection->isConfigured()) {
        // the RCP is reached over the TRX SPI link; the UART is not used
        *spi_cfg_ptr = spiSection->getConfig();
        useSpi = true;
    }

    auto uartSection = getTypedSection<UartSection>("uart-cfg");
    if (uartSection && !useSpi) {
        // change the uart pointer to point at the newly parsed config
        const struct uart_cfg* config = uartSection->getConfig();
        *u_cfg_ptr = const_cast<struct uart_cfg*>(config);
    }

    auto ncpSection = getTypedSection<NcpSection>("ncp-cfg");
    if (ncpSection) {
        // set the socket port to the provided value
        *ncp_socket_port = ncpSection->getSocketPort();
    }
}

void CfgParser::applyBrSettings(struct uart_cfg **u_cfg_ptr, ti_br_config_t *ti_br_config, uint16_t *ncp_socket_port, struct spi_cfg **spi_cfg_ptr) {
    applySettings(u_cfg_ptr, ncp_socket_port, spi_cfg_ptr);

    auto dhcpSection = getTypedSection<DhcpSection>("dhcp-cfg");
    if (dhcpSection) {
        // update the relevant settings in ti_br_config
        ti_br_config->use_external_dhcp_server = dhcpSection->getExternalServerEnabled();

        const in6_addr& dhcp_ipv6_addr = dhcpSection->getExternalServerAddress();
        std::copy(std::begin(dhcp_ipv6_addr.s6_addr), std::end(dhcp_ipv6_addr.s6_addr), ti_br_config->external_dhcp_server_addr);
    }

    auto radiusSection = getTypedSection<RadiusSection>("radius-cfg");
    if (radiusSection) {
        // update the relevant settings in ti_br_config
        ti_br_config->use_external_radius_server = radiusSection->getExternalServerEnabled();
        
        const in6_addr& radius_ipv6_addr = radiusSection->getExternalServerAddress();
        std::copy(std::begin(radius_ipv6_addr.s6_addr), std::end(radius_ipv6_addr.s6_addr), ti_br_config->external_radius_server_addr);
        
        const std::string& radius_shared_secret = radiusSection->getSharedSecret();
        std::copy(std::begin(radius_shared_secret), std::end(radius_shared_secret), ti_br_config->external_radius_server_shared_secret);
        ti_br_config->external_radius_server_shared_secret_length = radius_shared_secret.length();
    }
}