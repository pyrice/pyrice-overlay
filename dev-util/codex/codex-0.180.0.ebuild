# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# The toolchain upstream pins in codex-rs/rust-toolchain.toml; older releases
# are untested (dependencies alone require 1.95).
RUST_MIN_VER="1.99.1"

inherit cargo check-reqs shell-completion toolchain-funcs

# Version of the v8 crate pinned in codex-rs/Cargo.toml. Upstream publishes the
# matching sandbox-enabled static library; its checksums are listed in
# third_party/v8/rusty_v8_*_release_manifests.sha256 of the release.
RUSTY_V8_V="152.2.0"
RUSTY_V8_PROFILE="ptrcomp_sandbox_release"
RUSTY_V8_TRIPLE="x86_64-unknown-linux-gnu"
RUSTY_V8_URI="https://github.com/openai/codex/releases/download/rusty-v8-v${RUSTY_V8_V}"
RUSTY_V8_LIB="rusty_v8-${RUSTY_V8_V}-${RUSTY_V8_PROFILE}-${RUSTY_V8_TRIPLE}.a.gz"
RUSTY_V8_BINDING="rusty_v8-${RUSTY_V8_V}-${RUSTY_V8_PROFILE}-${RUSTY_V8_TRIPLE}.rs"

DESCRIPTION="OpenAI Codex CLI, a coding agent that runs in the terminal"
HOMEPAGE="https://github.com/openai/codex"
SRC_URI="
	https://github.com/openai/codex/archive/refs/tags/rust-v${PV}.tar.gz -> ${P}.tar.gz
	https://localhost/distfiles/${P}-vendor.tar.xz
	${RUSTY_V8_URI}/librusty_v8_${RUSTY_V8_PROFILE}_${RUSTY_V8_TRIPLE}.a.gz -> ${RUSTY_V8_LIB}
	${RUSTY_V8_URI}/src_binding_${RUSTY_V8_PROFILE}_${RUSTY_V8_TRIPLE}.rs -> ${RUSTY_V8_BINDING}
"
S="${WORKDIR}/${PN}-rust-v${PV}/codex-rs"

LICENSE="Apache-2.0"
# Crates linked into the binaries, and the prebuilt V8 library
LICENSE+="
	0BSD Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD BSD-2 BZIP2 CC0-1.0
	CDLA-Permissive-2.0 ISC MIT MPL-2.0 Unicode-3.0 ZLIB
"
SLOT="0"
KEYWORDS="-* ~amd64"
# The test suite needs network access and upstream's voice runtime fixtures
RESTRICT="test"

DEPEND="dev-libs/openssl:="
RDEPEND="${DEPEND}
	>=sys-apps/bubblewrap-0.11.2
	sys-apps/ripgrep
"
BDEPEND="virtual/pkgconfig"

QA_FLAGS_IGNORED="usr/lib/${PN}/bin/.*"

CHECKREQS_MEMORY="15G"
CHECKREQS_DISK_BUILD="20G"

pkg_pretend() {
	check-reqs_pkg_pretend
}

pkg_setup() {
	check-reqs_pkg_setup
	rust_pkg_setup
}

src_unpack() {
	# The V8 files are consumed from DISTDIR by the v8 build script.
	unpack "${P}.tar.gz" "${P}-vendor.tar.xz"

	# Outside ${S}: codex-rs declares a workspace of its own.
	ECARGO_VENDOR="${WORKDIR}/vendor"
	cargo_gen_config
}

src_prepare() {
	default

	grep -q "^v8 = \"=${RUSTY_V8_V}\"$" Cargo.toml \
		|| die "RUSTY_V8_V does not match the v8 crate pinned in Cargo.toml"

	# Point every git dependency at the vendored copy, as listed in Cargo.lock.
	local source url rev
	while read -r source; do
		url=${source%%\?*}
		rev=${source##*\?rev=}
		cat >> "${ECARGO_HOME}/config.toml" <<-EOF || die

			[source."git+${source}"]
			git = "${url}"
			rev = "${rev}"
			replace-with = "gentoo"
		EOF
	done < <(sed -n 's/^source = "git+\([^#"]*\)#.*/\1/p' Cargo.lock | sort -u)
}

src_configure() {
	cargo_src_configure --bin codex --bin codex-code-mode-host

	if tc-is-lto; then
		export CARGO_PROFILE_RELEASE_LTO=thin
	else
		export CARGO_PROFILE_RELEASE_LTO=false
	fi
	# Upstream keeps line tables for its own symbol archives.
	export CARGO_PROFILE_RELEASE_DEBUG=false
}

src_compile() {
	# codex-core trait resolution overflows rustc's default 8 MiB stack
	export RUST_MIN_STACK=16777216

	export RUSTY_V8_ARCHIVE="${DISTDIR}/${RUSTY_V8_LIB}"
	export RUSTY_V8_SRC_BINDING_PATH="${DISTDIR}/${RUSTY_V8_BINDING}"
	cargo_src_compile

	local shell
	for shell in bash zsh fish; do
		"$(cargo_target_dir)"/codex completion "${shell}" > "${T}/codex.${shell}" \
			|| die "failed to generate ${shell} completion"
	done
}

src_install() {
	local pkgdir="/usr/lib/${PN}"

	exeinto "${pkgdir}"/bin
	doexe "$(cargo_target_dir)"/codex "$(cargo_target_dir)"/codex-code-mode-host

	# Upstream's package layout. The app-server daemon installs the CLI from it
	# and refuses a package that lacks codex-path/rg or codex-resources/bwrap.
	cat > "${T}"/codex-package.json <<-EOF || die
		{
		  "layoutVersion": 1,
		  "version": "${PV}",
		  "target": "${RUSTY_V8_TRIPLE}",
		  "variant": "codex",
		  "entrypoint": "bin/codex",
		  "resourcesDir": "codex-resources",
		  "pathDir": "codex-path"
		}
	EOF
	insinto "${pkgdir}"
	doins "${T}"/codex-package.json

	# Both resolve to the system programs instead of bundled copies.
	printf '#!/bin/sh\nexec %s/usr/bin/rg "$@"\n' "${EPREFIX}" > "${T}"/rg || die
	printf '#!/bin/sh\nexec %s/usr/bin/bwrap "$@"\n' "${EPREFIX}" > "${T}"/bwrap || die
	exeinto "${pkgdir}"/codex-path
	doexe "${T}"/rg
	exeinto "${pkgdir}"/codex-resources
	doexe "${T}"/bwrap

	dosym ../lib/"${PN}"/bin/codex /usr/bin/codex
	dosym ../lib/"${PN}"/bin/codex-code-mode-host /usr/bin/codex-code-mode-host

	newbashcomp "${T}"/codex.bash codex
	newzshcomp "${T}"/codex.zsh _codex
	newfishcomp "${T}"/codex.fish codex.fish

	einstalldocs
}
