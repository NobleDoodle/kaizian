PREFIX ?= /usr
DESTDIR ?=

BIN     = $(DESTDIR)$(PREFIX)/bin
LIB     = $(DESTDIR)$(PREFIX)/lib/kaizian-theme-sync
SHARE   = $(DESTDIR)$(PREFIX)/share/kaizian-theme-sync
UNITS   = $(DESTDIR)$(PREFIX)/lib/systemd/user
DOC     = $(DESTDIR)$(PREFIX)/share/doc/kaizian-theme-sync
LICENSES= $(DESTDIR)$(PREFIX)/share/licenses/kaizian-theme-sync

.PHONY: install check

# The Python helpers. Each is installed as a module, theme_sync_state.py and so
# on, compiled to bytecode here, and started through packaging/launcher.py under
# its own name, so a start loads that bytecode instead of compiling the source
# again. checked-hash: the bytecode is used only while it
# matches the source beside it, whatever the files' times.
HELPERS = theme-sync-state theme-sync-dark-reader theme-sync-palette theme-sync-icons

install:
	install -Dm755 bin/kaizian-theme-sync              $(BIN)/kaizian-theme-sync
	for helper in $(HELPERS); do \
	  module=$$(printf '%s' "$$helper" | tr - _); \
	  install -Dm644 "lib/$$helper" "$(LIB)/$$module.py" || exit 1; \
	  sed "s/@MODULE@/$$module/g" packaging/launcher.py > "$(LIB)/$$helper" || exit 1; \
	  chmod 755 "$(LIB)/$$helper"; \
	done
	install -Dm644 lib/safe_io.py              $(LIB)/safe_io.py
	/usr/bin/python3 -I -m compileall -q --invalidation-mode checked-hash \
	  -d $(PREFIX)/lib/kaizian-theme-sync $(LIB)
	install -Dm755 lib/sync-gtk-theme          $(LIB)/sync-gtk-theme
	install -Dm644 lib/common.sh               $(LIB)/common.sh
	install -Dm644 share/pear-theme.css.template $(SHARE)/pear-theme.css.template
	install -Dm644 share/vesktop-theme.css.template $(SHARE)/vesktop-theme.css.template
	install -Dm644 VERSION                     $(SHARE)/VERSION
	install -Dm755 share/hooks/kaizian-theme-sync      $(SHARE)/hooks/kaizian-theme-sync
	install -Dm644 share/hooks/kaizian-theme-sync.sha256 $(SHARE)/hooks/kaizian-theme-sync.sha256
	install -Dm644 packaging/systemd/kaizian-theme-sync.service $(UNITS)/kaizian-theme-sync.service
	install -Dm644 README.md                   $(DOC)/README.md
	install -Dm644 LICENSE                     $(LICENSES)/LICENSE

check:
	bash -n bin/kaizian-theme-sync lib/sync-gtk-theme lib/common.sh share/hooks/kaizian-theme-sync
	/usr/bin/python3 -I -c "import ast;[ast.parse(open(f).read()) for f in ['lib/theme-sync-state','lib/theme-sync-dark-reader','lib/theme-sync-palette','lib/theme-sync-icons','lib/safe_io.py','packaging/launcher.py']]"
