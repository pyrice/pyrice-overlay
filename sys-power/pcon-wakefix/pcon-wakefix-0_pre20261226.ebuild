# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit linux-mod-r1 systemd

DESCRIPTION="Display wake workaround for DisplayPort-to-HDMI converters (PCON)"
HOMEPAGE="https://github.com/pyrice/pyrice-overlay"
# Sources are carried in files/: upstream is a private repository that portage
# cannot fetch from. Snapshot of its commit cde8344.
S="${WORKDIR}/${P}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64"
IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND="sys-apps/kmod[tools]"

# drm_dp_dpcd_read() is built into drm_display_helper only with the DP helper.
CONFIG_CHECK="DRM_DISPLAY_HELPER DRM_DISPLAY_DP_HELPER"

src_unpack() {
	mkdir "${S}" || die
	cp "${FILESDIR}"/{Makefile,pcon_read.c,wakefix.sh,pcon-wakefix.service,test_wakefix.sh} \
		"${S}"/ || die
	chmod +x "${S}"/{wakefix,test_wakefix}.sh || die
}

src_compile() {
	local modlist=( pcon_read=misc )
	local modargs=( KDIR="${KV_OUT_DIR}" )

	linux-mod-r1_src_compile
}

src_test() {
	bash ./test_wakefix.sh || die "wakefix.sh tests failed"
}

src_install() {
	linux-mod-r1_src_install

	exeinto /usr/libexec
	newexe wakefix.sh pcon-wakefix
	systemd_dounit pcon-wakefix.service
}

pkg_postinst() {
	linux-mod-r1_pkg_postinst

	elog "The service is not enabled automatically. To enable and start it:"
	elog "  systemctl enable --now pcon-wakefix.service"
	elog "It reads the converter registers until the first screen blank and wake"
	elog "after boot have passed, then stops. It exits with status 3 if no"
	elog "DisplayPort-to-HDMI converter is found."
	elog "After a kernel upgrade run: emerge @module-rebuild"
}
