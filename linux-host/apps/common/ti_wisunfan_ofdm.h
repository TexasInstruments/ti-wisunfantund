/******************************************************************************

 Group: WCS LPC
 Target Device: Linux

 SUN OFDM option 1, MCS6 settings shared by the border router and the router
 node. Both roles must use identical values or they cannot join each other.

 *****************************************************************************/

#ifndef ti_wisunfan_ofdm__include
#define ti_wisunfan_ofdm__include

/*
 * Boot defaults of the application. cmake -DWISUN_OFDM_O1_MCS6=ON boots with SUN OFDM option 1,
 * MCS6 (Wi-SUN PhyModeId 0x26, 2400 kbit/s, NA channel plan 5: 903.2 MHz + n x 1200 kHz, 21
 * channels); otherwise the host boots with FSK. Either way the PHY can be switched before the
 * interface comes up with: wfanctl set NCP:PhyProfile ofdm-o1-mcs6 | fsk (see phy_profile.c,
 * which must hold the same values as this file). OFDM needs the layered CC1407 RCP image
 * (artifacts/rcp_trx.bin); No other OFDM option or MCS
 * is supported.
 */
#ifdef WISUN_OFDM_O1_MCS6

/*! Setting for PAN ID */
#define CONFIG_PAN_ID                   0x0FD6

/*! Setting for channel spacing */
#define CONFIG_CHANNEL_SPACING          1200

/*! Setting for total number of channels */
#define CONFIG_TOTAL_CHANNELS           21

/*! Setting to get channel 0 center frequency in MHz */
#define CONFIG_CENTER_FREQ              903.2

/*! Wi-SUN PhyModeId: OFDM option 1, MCS6 */
#define CONFIG_PHY_ID                   38

/*! Not used to pick the PHY for OFDM (PhyModeId and plan ID do that) */
#define CONFIG_OP_MODE_ID               OPERATING_MODE_1b
#define CONFIG_OP_MODE_CLASS            0

/*! Channel plan from regulatory domain + ChanPlanId (config_chan_plan = 2) */
#define CONFIG_CHAN_PLAN                2
#define CONFIG_CHAN_PLAN_ID             5

/*! Channels 0..20: every channel of the plan, the same as phy_profile.h uses */
#define CONFIG_ALL_CHANNELS_MASK        { 0xFF,0xFF,0x1F,0x00,0x00,0x00, \
                                          0x00,0x00,0x00,0x00,0x00,0x00, \
                                          0x00,0x00,0x00,0x00,0x00 }

#define CONFIG_NETNAME                  "Wi-SUN OFDM"

/*! OFDM output power in dBm (the OFDM PA table starts at -29 dBm) */
#define CONFIG_TRANSMIT_POWER           -20

#else /* WISUN_OFDM_O1_MCS6 */

/*! Setting for PAN ID */
#define CONFIG_PAN_ID                   0xABCD

/*! Setting for channel spacing */
#define CONFIG_CHANNEL_SPACING          200

/*! Setting for total number of channels */
#define CONFIG_TOTAL_CHANNELS           129

/*! Setting to get channel 0 center frequency in MHz */
#define CONFIG_CENTER_FREQ              902.2

/*! Setting to get phyModeID */
#define CONFIG_PHY_ID                   2

/*! Setting for operating mode selection */
#define CONFIG_OP_MODE_ID               OPERATING_MODE_1b
#define CONFIG_OP_MODE_CLASS            1

/*! Channel plan from regulatory domain + operating class */
#define CONFIG_CHAN_PLAN                0
#define CONFIG_CHAN_PLAN_ID             255

/*! Channels 0..128 */
#define CONFIG_ALL_CHANNELS_MASK        { 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF, \
                                          0xFF,0xFF,0xFF,0xFF,0xFF,0xFF, \
                                          0xFF,0xFF,0xFF,0xFF,0x01 }

#define CONFIG_NETNAME                  "Wi-SUN Network"

#define CONFIG_TRANSMIT_POWER           0

#endif /* WISUN_OFDM_O1_MCS6 */

#endif /* ti_wisunfan_ofdm__include */
