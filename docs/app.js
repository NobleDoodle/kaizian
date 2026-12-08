(() => {
  const THEMES = {
    kaizian: {
      name: "Kaizian",
      cmd: "Kaizian",
      img: "assets/previews/kaizian.webp",
      desc: "Default neon katakana palette (deep night purple, violet, magenta, cyan, amber) captured on a real sandboxed Kaizian desktop."
    },
    verdant: {
      name: "Verdant",
      cmd: "Verdant",
      img: "assets/previews/verdant.webp",
      desc: "Deep forest slate with sage, mint, and moss accents — part of Kaizian's four original themes."
    },
    scotch: {
      name: "Scotch",
      cmd: "Scotch",
      img: "assets/previews/scotch.webp",
      desc: "Warm highland peat, copper, parchment, and muted lichen."
    },
    joyful: {
      name: "Joyful",
      cmd: "Joyful",
      img: "assets/previews/joyful.webp",
      desc: "Evergreen backdrop paired with warm amber, rose, and seafoam."
    },
    "tokyo-night": {
      name: "Tokyo Night",
      cmd: "Tokyo Night",
      img: "assets/previews/tokyo-night.webp",
      desc: "Classic cool indigo and electric blue, synced across GTK, terminals, and file manager."
    },
    "flexoki-light": {
      name: "Flexoki Light",
      cmd: "Flexoki Light",
      img: "assets/previews/flexoki-light.webp",
      desc: "Warm paper light theme — proving Theme Sync handles daylight palettes just as cleanly."
    }
  };

  const CHOICES = {
    files: {
      title: "File Manager",
      desc: "Pick the file manager that opens folders, answers Show in folder, draws file dialogs, and launches on Super+Shift+F.",
      bullets: [
        "Sets inode/directory default and Super+Shift+F / Super+Alt+Shift+F",
        "Updates org.freedesktop.FileManager1 (with a lightweight D-Bus service for Yazi)",
        "Configures xdg-desktop-portal FileChooser (flea;gtk, strata;gtk, or gtk) and swaps the dock pin",
        "Nautilus is the preinstalled default; swap anytime without breaking launchers or portals"
      ],
      note: "Missing choices install automatically when selected in Welcome, Settings, or via CLI.",
      options: [
        { id: "nautilus", name: "Nautilus", badge: "Default", note: "GNOME Files. Preinstalled and themed.", cmd: "kaizian default files nautilus" },
        { id: "flea", name: "Flea", badge: "Installable", note: "Fast, keyboard-first, with its own file dialog.", cmd: "kaizian default files flea" },
        { id: "dolphin", name: "Dolphin", badge: "Installable", note: "KDE's full-featured file manager.", cmd: "kaizian default files dolphin" },
        { id: "strata", name: "Strata", badge: "Installable", note: "Columns, previews, and its own file dialog.", cmd: "kaizian default files strata" },
        { id: "yazi", name: "Yazi", badge: "Installable", note: "Terminal file manager with a Kaizian FileManager1 helper.", cmd: "kaizian default files yazi" }
      ]
    },
    layouts: {
      title: "System Layouts",
      desc: "Switch desktop ergonomics instantaneously without editing config files — plus tiling/floating defaults and floating vs. pinned bar styles.",
      bullets: [
        "8 one-click bar, dock, and taskbar geometries via kaizian-layout",
        "Preserves your pinned apps across preset switches",
        "Pair any preset with Tiling or Floating defaults and Compact, Medium, or Large bar icons"
      ],
      note: "Available in Welcome, Settings > System Layout, and `kaizian-layout`.",
      options: [
        { id: "kaizian", name: "Kaizian", badge: "Default", wire: ["bar:top"], note: "Floating top bar, no dock.", cmd: "kaizian-layout apply kaizian" },
        { id: "macos", name: "macOS", badge: "Preset", wire: ["bar:top", "dock:bottom"], note: "Top bar + bottom floating dock.", cmd: "kaizian-layout apply macos" },
        { id: "win11", name: "Windows 11", badge: "Preset", wire: ["bar:bottom"], note: "Centered bottom taskbar.", cmd: "kaizian-layout apply win11" },
        { id: "ubuntu", name: "Ubuntu", badge: "Preset", wire: ["bar:top", "dock:left"], note: "Top bar + left edge dock.", cmd: "kaizian-layout apply ubuntu" },
        { id: "elementary", name: "elementary", badge: "Preset", wire: ["bar:top", "dock:bottom"], note: "Minimal top bar + dock.", cmd: "kaizian-layout apply elementary" },
        { id: "chromeos", name: "ChromeOS", badge: "Preset", wire: ["bar:bottom"], note: "Bottom shelf bar.", cmd: "kaizian-layout apply chromeos" },
        { id: "compact", name: "Compact Island", badge: "Preset", wire: ["bar:island"], note: "Centered floating island.", cmd: "kaizian-layout apply compact" },
        { id: "cinnamon", name: "Cinnamon", badge: "Preset", wire: ["bar:bottom"], note: "Classic full bottom bar.", cmd: "kaizian-layout apply cinnamon" }
      ]
    },
    shell: {
      title: "Shell & Terminal",
      desc: "Fish is the default shell and Ghostty is the default terminal. Every shell ships with Kaizian's prompt, mise, starship, zoxide, and fzf.",
      bullets: [
        "Updates your login shell (`chsh`) and running Hyprland $SHELL immediately",
        "Preserves your own lines in ~/.zshrc or fish conf.d when adding Kaizian setup",
        "Routes Super+Return and TUI launchers through xdg-terminal-exec"
      ],
      note: "Pick your shell and terminal independently in Welcome or from the CLI.",
      options: [
        { id: "fish", name: "Fish", badge: "Default Shell", note: "Autosuggestions + Kaizian fish setup.", cmd: "kaizian default shell fish" },
        { id: "zsh", name: "Zsh", badge: "Shell", note: "Bash-compatible with rich completion.", cmd: "kaizian default shell zsh" },
        { id: "bash", name: "Bash", badge: "Shell", note: "Classic POSIX/bash environment.", cmd: "kaizian default shell bash" },
        { id: "ghostty", name: "Ghostty", badge: "Default Term", note: "Fast native GPU terminal.", cmd: "kaizian default terminal ghostty" },
        { id: "foot", name: "Foot", badge: "Terminal", note: "Lightweight Wayland-native terminal.", cmd: "kaizian default terminal foot" },
        { id: "alacritty", name: "Alacritty", badge: "Terminal", note: "Minimal GPU-accelerated terminal.", cmd: "kaizian default terminal alacritty" },
        { id: "kitty", name: "Kitty", badge: "Terminal", note: "GPU terminal with tabs and images.", cmd: "kaizian default terminal kitty" }
      ]
    },
    browser: {
      title: "Browser",
      desc: "Brave Origin ships preinstalled without bloat. Pick any of 9 browsers — Kaizian installs vendor apt repos with pinned key fingerprints.",
      bullets: [
        "Chromium-based browsers automatically honor ~/.config/<browser>-flags.conf",
        "Welcome offers to remove Brave Origin cleanly if you switch to another browser",
        "Theme Sync styles Chromium, Chrome, Brave, Vivaldi, Firefox, Zen, and more"
      ],
      note: "Updates default-web-browser via xdg-settings and mimeapps.list.",
      options: [
        { id: "brave-origin", name: "Brave Origin", badge: "Default", note: "Brave without Rewards, Wallet, or Leo.", cmd: "kaizian default browser brave-origin" },
        { id: "chromium", name: "Chromium", badge: "Installable", note: "Open-source base of Chrome.", cmd: "kaizian default browser chromium" },
        { id: "firefox", name: "Firefox", badge: "Installable", note: "From Mozilla's official apt repository.", cmd: "kaizian default browser firefox" },
        { id: "zen", name: "Zen", badge: "Installable", note: "Calm Firefox build with vertical tabs.", cmd: "kaizian default browser zen" },
        { id: "vivaldi", name: "Vivaldi", badge: "Installable", note: "Deeply customizable power browser.", cmd: "kaizian default browser vivaldi" },
        { id: "brave", name: "Brave", badge: "Installable", note: "Full Brave release.", cmd: "kaizian default browser brave" },
        { id: "chrome", name: "Chrome", badge: "Installable", note: "Google Chrome from vendor repo.", cmd: "kaizian default browser chrome" },
        { id: "edge", name: "Edge", badge: "Installable", note: "Microsoft Edge from vendor repo.", cmd: "kaizian default browser edge" },
        { id: "ladybird", name: "Ladybird", badge: "Alpha", note: "Independent browser engine.", cmd: "kaizian default browser ladybird" }
      ]
    },
    editor: {
      title: "Editor",
      desc: "Plain handles text and config files by default; switch to your favorite terminal or GUI editor and every text handler follows.",
      bullets: [
        "Updates $EDITOR, Super+Shift+N, and text/plain MIME associations",
        "Helix and Sublime Text install from digest/GPG-verified releases",
        "Supports GUI editors and terminal editors seamlessly"
      ],
      note: "Available in Welcome, Settings > Default Apps, and Setup > Defaults.",
      options: [
        { id: "plain", name: "Plain", badge: "Default", note: "Clean, fast Qt editor for config files.", cmd: "kaizian default editor plain" },
        { id: "nvim", name: "Neovim", badge: "Terminal", note: "Hyperextensible Vim-based editor.", cmd: "kaizian default editor nvim" },
        { id: "vim", name: "Vim", badge: "Terminal", note: "Classic modal editor.", cmd: "kaizian default editor vim" },
        { id: "helix", name: "Helix", badge: "Installable", note: "Post-modern modal editor out of the box.", cmd: "kaizian default editor helix" },
        { id: "emacs", name: "Emacs", badge: "Installable", note: "With Kaizian's Emacs setup.", cmd: "kaizian default editor emacs" },
        { id: "code", name: "VS Code", badge: "Installable", note: "From Microsoft's signed apt repo.", cmd: "kaizian default editor code" },
        { id: "cursor", name: "Cursor", badge: "Installable", note: "AI-centric code editor.", cmd: "kaizian default editor cursor" },
        { id: "zed", name: "Zed", badge: "Installable", note: "High-performance collaborative editor.", cmd: "kaizian default editor zed" },
        { id: "sublime_text", name: "Sublime Text", badge: "Installable", note: "Fast native text editor.", cmd: "kaizian default editor sublime_text" }
      ]
    },
    ai: {
      title: "AI & Dictation",
      desc: "Run coding agents when you want them, turn AI completely off when you don't, and keep 100% local offline speech-to-text separate.",
      bullets: [
        "No AI hides the Agents bar widget, shortcuts, launchers, and Install > AI without uninstalling anything",
        "15 coding agents install on demand via mise or digest-verified GitHub releases",
        "Dictation (Voxtype / Hex) runs 100% locally offline — voice never leaves your machine"
      ],
      note: "Toggle AI any time in Welcome or Settings > Default Apps.",
      options: [
        { id: "none", name: "No AI", badge: "Switch", note: "Takes AI cleanly off the desktop.", cmd: "kaizian ai off" },
        { id: "claude", name: "Claude Code", badge: "Agent", note: "Anthropic's coding agent.", cmd: "kaizian ai use claude" },
        { id: "codex", name: "Codex", badge: "Agent", note: "OpenAI's CLI coding agent.", cmd: "kaizian ai use codex" },
        { id: "agy", name: "Gemini", badge: "Agent", note: "Google Antigravity CLI.", cmd: "kaizian ai use agy" },
        { id: "opencode", name: "OpenCode", badge: "Agent", note: "Open-source agent for any model.", cmd: "kaizian ai use opencode" },
        { id: "voxtype", name: "Voxtype", badge: "Default Dictation", note: "100% local offline dictation (Super+Ctrl).", cmd: "kaizian default dictation voxtype" },
        { id: "hex", name: "Hex", badge: "Dictation", note: "100% local offline dictation (Linux beta).", cmd: "kaizian default dictation hex" },
        { id: "no-dictation", name: "No dictation", badge: "Switch", note: "Masks background service and keys.", cmd: "kaizian default dictation off" }
      ]
    }
  };

  function applyTheme(slug) {
    const theme = THEMES[slug] || THEMES.kaizian;
    document.documentElement.dataset.theme = slug;
    const img = document.getElementById("hero-preview-img");
    const nameEl = document.getElementById("active-theme-name");
    const descEl = document.getElementById("active-theme-desc");
    const cmdEl = document.getElementById("active-theme-cmd");
    if (img) {
      img.src = theme.img;
      img.alt = `Real Kaizian desktop screenshot in the ${theme.name} theme`;
    }
    if (nameEl) nameEl.textContent = theme.name;
    if (descEl) descEl.textContent = theme.desc;
    if (cmdEl) cmdEl.textContent = theme.cmd;

    document.querySelectorAll("[data-theme-pick]").forEach((el) => {
      el.classList.toggle("is-active", el.dataset.themePick === slug);
    });
  }

  let currentTab = "files";
  let selectedByTab = {
    files: "nautilus",
    layouts: "kaizian",
    shell: "fish",
    browser: "brave-origin",
    editor: "plain",
    ai: "none"
  };

  function renderChoiceTab(tabKey) {
    currentTab = tabKey;
    const spec = CHOICES[tabKey];
    if (!spec) return;

    document.querySelectorAll("[data-tab]").forEach((btn) => {
      btn.classList.toggle("is-active", btn.dataset.tab === tabKey);
    });

    const optionsWrap = document.getElementById("choice-options");
    optionsWrap.innerHTML = "";
    const selectedId = selectedByTab[tabKey] || spec.options[0].id;

    spec.options.forEach((opt) => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "option-card" + (opt.id === selectedId ? " is-selected" : "");

      if (opt.wire) {
        const wire = document.createElement("div");
        wire.className = "layout-wire";
        opt.wire.forEach((part) => {
          const [kind, pos] = part.split(":");
          const el = document.createElement("span");
          el.className = `wire-${kind} ${pos}`;
          wire.appendChild(el);
        });
        btn.appendChild(wire);
      }

      const top = document.createElement("div");
      top.className = "option-top";
      const nm = document.createElement("span");
      nm.className = "option-name";
      nm.textContent = opt.name;
      const badge = document.createElement("span");
      badge.className = "option-badge";
      badge.textContent = opt.badge;
      top.append(nm, badge);

      const note = document.createElement("span");
      note.className = "option-note";
      note.textContent = opt.note;

      btn.append(top, note);
      btn.addEventListener("click", () => {
        selectedByTab[tabKey] = opt.id;
        renderChoiceTab(tabKey);
      });
      optionsWrap.appendChild(btn);
    });

    const chosen = spec.options.find((o) => o.id === selectedId) || spec.options[0];
    document.getElementById("inspector-title").textContent = `${spec.title} — ${chosen.name}`;
    document.getElementById("inspector-desc").textContent = spec.desc;
    document.getElementById("inspector-cmd").textContent = chosen.cmd;
    document.getElementById("inspector-note").textContent = spec.note;

    const list = document.getElementById("inspector-list");
    list.innerHTML = "";
    spec.bullets.forEach((line) => {
      const li = document.createElement("li");
      li.textContent = line;
      list.appendChild(li);
    });
  }

  document.querySelectorAll("[data-theme-pick]").forEach((btn) => {
    btn.addEventListener("click", () => applyTheme(btn.dataset.themePick));
  });

  document.querySelectorAll("[data-tab]").forEach((btn) => {
    btn.addEventListener("click", () => renderChoiceTab(btn.dataset.tab));
  });

  document.querySelectorAll("[data-copy-target]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const target = document.getElementById(btn.dataset.copyTarget);
      if (!target) return;
      try {
        await navigator.clipboard.writeText(target.textContent.trim());
        const prev = btn.textContent;
        btn.textContent = "Copied";
        setTimeout(() => { btn.textContent = prev; }, 1400);
      } catch {
        btn.textContent = "Select & Ctrl+C";
      }
    });
  });

  applyTheme("kaizian");
  renderChoiceTab("files");
})();
