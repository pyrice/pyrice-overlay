// SPDX-License-Identifier: GPL-2.0
/*
 * Read-only dump of the registers of a DP-to-HDMI converter (PCON).
 * Logs one snapshot to the kernel log at load time. Never writes DPCD.
 * Loading fails with -ENODEV unless the given i2c bus is a DP AUX channel
 * with an HDMI converter behind it.
 */
#include <drm/display/drm_dp_helper.h>
#include <linux/i2c.h>
#include <linux/module.h>

static int bus = -1;
module_param(bus, int, 0444);
MODULE_PARM_DESC(bus, "i2c bus number of the DP AUX channel");

static char *tag = "-";
module_param(tag, charp, 0444);
MODULE_PARM_DESC(tag, "label printed with the snapshot");

static const struct {
	unsigned int offset;
	unsigned int len;
} ranges[] = {
	{ 0x0000, 16 },	/* receiver caps */
	{ 0x0080, 16 },	/* downstream port caps */
	{ 0x0100, 8 },	/* link configuration */
	{ 0x0200, 6 },	/* link status */
	{ 0x0600, 1 },	/* power state */
	{ 0x3036, 6 },	/* FRL status, lane errors, HDMI TX link status */
	{ 0x3050, 3 },	/* protocol converter control */
	{ 0x305a, 2 },	/* HDMI link configuration */
};

static bool has_hdmi_converter(struct drm_dp_aux *aux)
{
	u8 present, type;

	if (drm_dp_dpcd_read(aux, DP_DOWNSTREAMPORT_PRESENT, &present, 1) != 1 ||
	    !(present & DP_DWN_STRM_PORT_PRESENT) ||
	    !(present & DP_DETAILED_CAP_INFO_AVAILABLE))
		return false;

	return drm_dp_dpcd_read(aux, DP_DOWNSTREAM_PORT_0, &type, 1) == 1 &&
	       (type & DP_DS_PORT_TYPE_MASK) == DP_DS_PORT_TYPE_HDMI;
}

static void dump(struct drm_dp_aux *aux)
{
	u8 buf[16];
	ssize_t ret;
	int i;

	for (i = 0; i < ARRAY_SIZE(ranges); i++) {
		ret = drm_dp_dpcd_read(aux, ranges[i].offset, buf, ranges[i].len);
		if (ret == ranges[i].len)
			pr_info("pcon_read[%s]: %04x: %*ph\n", tag,
				ranges[i].offset, (int)ret, buf);
		else
			pr_info("pcon_read[%s]: %04x: read failed (%zd)\n",
				tag, ranges[i].offset, ret);
	}
}

static int __init pcon_read_init(void)
{
	struct i2c_adapter *adapter;
	struct drm_dp_aux *aux;
	int ret = -ENODEV;

	adapter = i2c_get_adapter(bus);
	if (!adapter)
		return ret;

	/*
	 * drm_dp_aux_register() points algo_data at the aux channel that
	 * embeds the adapter. Any other adapter fails this comparison.
	 */
	aux = container_of(adapter, struct drm_dp_aux, ddc);
	if (adapter->algo_data == aux && has_hdmi_converter(aux)) {
		dump(aux);
		ret = 0;
	}

	i2c_put_adapter(adapter);
	return ret;
}

static void __exit pcon_read_exit(void)
{
}

module_init(pcon_read_init);
module_exit(pcon_read_exit);
MODULE_DESCRIPTION("Read-only PCON DPCD snapshot");
MODULE_LICENSE("GPL");
