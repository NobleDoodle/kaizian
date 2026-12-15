# Shared rules of the packages debs/harvest.sh fills (kaizian-core, -desktop, -themes, -plugins,
# -snapshots, -boot-limine, -wallpapers-<theme>). Each recipe's debian/rules sets P (the package)
# and includes this. debs/build.sh links the package's staging root as stage/ and sets
# KAIZIAN_HARVEST (the harvest's folder: units.list, desktop-depends, wallpaper-depends) and
# KAIZIAN_TREE (the desktop tree).
D := debian/$(P)
# The tree's environment variable (<NAME>_PATH, after the tree's folder name), for the tree's
# own scripts that maintainer scripts run.
TREEVAR := $(shell basename "$(KAIZIAN_TREE)" | tr a-z A-Z)_PATH

%:
	dh $@

override_dh_auto_configure override_dh_auto_build override_dh_auto_test override_dh_auto_clean:

override_dh_auto_install:
	test -d stage/ || { echo "rules: no stage/ (run through debs/build.sh system)" >&2; exit 1; }
	mkdir -p $(D)
	cp -a stage/. $(D)/

# The image's files as the image has them: modes (sudo rules 0440, the tree's scripts),
# binaries unstripped, nothing compressed or normalized.
override_dh_fixperms override_dh_strip override_dh_dwz override_dh_shlibdeps override_dh_compress override_dh_strip_nondeterminism override_dh_makeshlibs:

# Maintainer scripts: @TREE@ is the desktop tree, @TREEVAR@ its environment variable;
# #KAIZIAN_UNITS# / #KAIZIAN_UNITS_UNDO# become the systemctl calls for the units the image's
# steps enabled or masked (units.list); #KAIZIAN_DIVERT#, #KAIZIAN_DIVERT_PUT# and
# #KAIZIAN_DIVERT_UNDO# divert other packages' files the image replaces (diverts.list), put
# the image's version in place from /usr/share/kaizian/diverted, and undo both.
override_dh_installdeb:
	set -e; for s in postinst postrm preinst prerm; do \
		[ -f debian/$$s.in ] || continue; \
		awk -v p="$(P)" -v mode="$$s" -F'\t' ' \
			FILENAME ~ /units\.list$$/ { if ($$1 == p) { split($$2, w, " "); \
				g = (w[1] == "--global") ? "--global " : ""; verb = g ? w[2] : w[1]; unit = g ? w[3] : w[2]; \
				undo = (verb == "mask") ? "unmask" : "disable"; \
				do_[++n] = "    systemctl " g verb " " unit " >/dev/null 2>&1 || true"; \
				un[n] = "    systemctl " g undo " " unit " >/dev/null 2>&1 || true" } next } \
			/^#KAIZIAN_UNITS#$$/ { for (i = 1; i <= n; i++) print do_[i]; next } \
			FILENAME ~ /diverts\.list$$/ { if ($$1 == p) { \
				dv[++m] = "    dpkg-divert --package " p " --add --rename --divert " $$2 ".distrib " $$2 " >/dev/null 2>&1"; \
				put[m] = "    cp -p /usr/share/kaizian/diverted" $$2 " " $$2; \
				ud[m] = "    rm -f " $$2 "; dpkg-divert --package " p " --remove --rename --divert " $$2 ".distrib " $$2 " >/dev/null" } next } \
			/^#KAIZIAN_UNITS_UNDO#$$/ { for (i = 1; i <= n; i++) print un[i]; next } \
			/^#KAIZIAN_DIVERT#$$/ { for (i = 1; i <= m; i++) print dv[i]; next } \
			/^#KAIZIAN_DIVERT_UNDO#$$/ { for (i = 1; i <= m; i++) print ud[i]; next } \
			/^#KAIZIAN_DIVERT_PUT#$$/ { for (i = 1; i <= m; i++) print put[i]; next } \
			{ gsub(/@TREE@/, tree); gsub(/@TREEVAR@/, treevar); print }' tree="$(KAIZIAN_TREE)" treevar="$(TREEVAR)" \
			$(KAIZIAN_HARVEST)/units.list $(KAIZIAN_HARVEST)/diverts.list debian/$$s.in > debian/$(P).$$s; \
	done
	dh_installdeb

# xz uses a few hundred MB per thread; with every core it outgrows the build's 2 GB cap on
# kaizian-themes (310 MB, before its wallpapers moved out) and dies, taking dpkg-deb with it (SIGPIPE).
override_dh_builddeb:
	dh_builddeb -- --threads-max=2

override_dh_gencontrol:
	dh_gencontrol -- \
		"-Vkaizian:GitCommit=$(KAIZIAN_GIT_COMMIT)" \
		"-Vkaizian:BuildBranch=$(KAIZIAN_GIT_BRANCH)" \
		"-Vkaizian:DesktopDepends=$$(cat $(KAIZIAN_HARVEST)/desktop-depends)" \
		"-Vkaizian:StepDepends=$$(cat $(KAIZIAN_HARVEST)/step-depends)" \
		"-Vkaizian:Wallpapers=$$(cat $(KAIZIAN_HARVEST)/wallpaper-depends)"
