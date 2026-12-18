/******************************************************************************
 @file ti_wisunfan_config.h

 @brief TI Wi-SUN FAN configuration parameters for Border Router
 applications

 *****************************************************************************/
#ifndef TI_WISUNFAN_CONFIG_H
#define TI_WISUNFAN_CONFIG_H

/******************************************************************************
 Includes
 *****************************************************************************/
#include "ti_wisunfan_features.h"

#ifdef __cplusplus
extern "C"
{
#endif

/* PAN ID, channel plan, PHY, channel masks, network name and TX power (FSK default or
   SUN OFDM option 1 MCS6 with -DWISUN_OFDM_O1_MCS6) */
#include "ti_wisunfan_ofdm.h"

#define CONFIG_WISUN_DEVICE_TYPE             MESH_DEVICE_TYPE_WISUN_BORDER_ROUTER


/*! Setting to get ccaType */
#define CONFIG_CCA_THRESHOLD                 -83

/* Setting to get customPhy */
#define CONFIG_CUSTOM_PHY               false

/* Setting for regulatory domain */
#define CONFIG_REG_DOMAIN               0x01

/*!
 Channel mask used when CONFIG_FH_ENABLE is true.
 Represents the list of channels on which the device can hop.
 The actual sequence used shall be based on DH1CF function.
 It is represented as a bit string with LSB representing Ch0.
 e.g., 0x01 0x10 represents Ch0 and Ch12 are included.
 */
#define CONFIG_UNICAST_CHANNEL_MASK       CONFIG_ALL_CHANNELS_MASK

/*!
 List of channels to target asynchronous frames when CONFIG_FH_ENABLE = true.
 It is represented as a bit string with LSB representing Ch0
 e.g., 0x01 0x10 represents Ch0 and Ch12 are included
 It should cover all channels that could be used by a target device in its
 hopping sequence. Channels marked beyond number of channels supported by
 PHY Config will be excluded by stack. To avoid interference on a channel,
 it should be removed from Async Mask and excluded from the FH channel mask.
 */
#define CONFIG_ASYNC_CHANNEL_MASK         CONFIG_ALL_CHANNELS_MASK
/*!
 List of channels to target asynchronous frames when CONFIG_FH_ENABLE = true.
 It is represented as a bit string with LSB representing Ch0
 e.g., 0x01 0x10 represents Ch0 and Ch12 are included
 It should cover all channels that could be used by a target device in its
 hopping sequence. Channels marked beyond number of channels supported by
 PHY Config will be excluded by stack. To avoid interference on a channel,
 it should be removed from Async Mask and excluded from the FH channel mask.
 */
#define CONFIG_BROADCAST_CHANNEL_MASK     CONFIG_ALL_CHANNELS_MASK


/*!
 Channel mask used when CONFIG_FH_ENABLE is true.
 Represents the list of channels on which the device can hop, as defined by
 the regulatory domain and operating mode. Does not change based on configured
 unicast, broadcast, or async channel masks.
 The actual sequence used shall be based on DH1CF function.
 It is represented as a bit string with LSB representing Ch0.
 e.g., 0x01 0x10 represents Ch0 and Ch12 are included.
 */
#define CONFIG_REGULATION_CHANNEL_MASK    CONFIG_ALL_CHANNELS_MASK


/*! Setting for FH application broadcast msg generation interval in ms */
#define CONFIG_BROADCAST_INTERVAL           1020


/*! Setting for FH application broadcast dwell time in ms */
#ifndef CONFIG_BROADCAST_DWELL_TIME
#define CONFIG_BROADCAST_DWELL_TIME         255
#endif


/*! Setting for FH application unicast msg generation interval in ms */
#ifndef CONFIG_UNICAST_DWELL_TIME
#define CONFIG_UNICAST_DWELL_TIME        255
#endif


/*! Setting to enable frequency hopping mode */
#define CONFIG_FH_ENABLE                true

/*! Setting for interval in ms between tracking message intervals */
#define CONFIG_CHANNEL_FUNCTION             2


#define CONFIG_UNICAST_FIXED_CHANNEL_NUM     0
#define CONFIG_BROADCAST_FIXED_CHANNEL_NUM   0


/*! Setting for network security key*/
#define CONFIG_KEY_TABLE_DEFAULT_KEY           { , \
                                           }

#ifdef __cplusplus
}
#endif

#endif /* TI_WISUNFAN_CONFIG_H */
