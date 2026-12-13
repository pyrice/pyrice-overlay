# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit desktop xdg

DESCRIPTION="Free rhythm game for guitar, drum and keyboard controllers"
HOMEPAGE="https://clonehero.net/"
SRC_URI="
	https://github.com/clonehero-game/releases/releases/download/v${PV}-final/Linux.x86_64-Standalone.tar
		-> ${P}-linux-x86_64.tar
"
S="${WORKDIR}/${P}"

LICENSE="CloneHero-EULA"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

# Unity dlopen()s the graphics, windowing, input and audio libraries at run
# time, so they do not show up as NEEDED entries; the list comes from the
# SONAME strings in UnityPlayer.so.  gtk+:3 and alsa-lib are real NEEDED
# entries of the bundled libNativeFilePicker.so and libRtMidi.so.  The bundled
# BASS plays through ALSA only; the launcher points it at the PipeWire ALSA
# plugin (libasound_module_pcm_pipewire.so, from USE=pipewire-alsa).
RDEPEND="
	dev-libs/wayland
	media-libs/alsa-lib
	media-libs/libpulse
	media-libs/vulkan-loader
	media-video/pipewire[pipewire-alsa]
	sys-apps/dbus
	virtual/libudev
	virtual/opengl
	x11-libs/gtk+:3
	x11-libs/libX11
	x11-libs/libXScrnSaver
	x11-libs/libXcursor
	x11-libs/libXext
	x11-libs/libXi
	x11-libs/libXinerama
	x11-libs/libXrandr
	x11-libs/libXxf86vm
	x11-libs/libxkbcommon
"

DIR="/opt/${PN}"
# Prebuilt Unity player, IL2CPP assembly and bundled BASS/RtMidi/Discord
# plugins; none of them can be rebuilt or relinked here.
QA_PREBUILT="${DIR#/}/*"

src_unpack() {
	default
	# The archive's top-level directory is "Linux - Standalone".
	mv "${WORKDIR}/Linux - Standalone" "${S}" || die
}

src_install() {
	dodir "${DIR}"
	# About 1.2 GB of assets: move instead of copying them a second time.
	mv "${S}"/* "${ED}${DIR}/" || die
	fperms 0755 "${DIR}/clonehero"

	# The launcher cds into ${DIR}, generates a per-user PipeWire ALSA config
	# and runs the game with ALSA_CONFIG_PATH set (see the script header).
	newbin "${FILESDIR}"/clonehero-launcher ${PN}
	# Unity's generic player icon is the only icon the archive carries.
	newicon -s 128 "${ED}${DIR}"/clonehero_Data/Resources/UnityPlayer.png ${PN}.png
	make_desktop_entry ${PN} "Clone Hero" ${PN} "Game;ArcadeGame;"
}
