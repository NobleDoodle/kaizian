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
      desc: "Evergreen backdrop paired with maroon, rose, and seafoam."
    },
    "flexoki-light": {
      name: "Flexoki Light",
      cmd: "Flexoki Light",
      img: "assets/previews/flexoki-light.webp",
      desc: "Warm paper light theme — proving Theme Sync handles daylight palettes just as cleanly."
    },
    nord: {
      name: "Nord",
      cmd: "Nord",
      img: "assets/previews/nord.webp",
      desc: "Arctic polar night with frost blues and aurora accents, from the Nord palette."
    }
  };

  const LAYOUTS = {
    title: "System Layouts",
    desc: "Switch desktop ergonomics instantaneously without editing config files — plus tiling/floating defaults and floating vs. pinned bar styles.",
    bullets: [
      "8 one-click bar, dock, and taskbar geometries via kaizian-layout",
      "Preserves your pinned apps across preset switches",
      "Pair any preset with Tiling or Floating defaults and Compact, Medium, or Large bar icons"
    ],
    note: "Available in Welcome, Settings > System Layout, and `kaizian-layout`.",
    // The cards draw where the bar and dock go; the picture below them is the selected
    // layout on a real Kaizian desktop, in the theme the page previews:
    // assets/layouts/<theme>/<layout>.webp.
    options: [
      { id: "kaizian", name: "Kaizian", badge: "Default", wire: ["bar:top"], note: "Floating top bar, no dock.", cmd: "kaizian-layout apply kaizian" },
      { id: "macos", name: "macOS", badge: "Preset", wire: ["bar:top", "dock:bottom"], note: "Top bar + bottom floating dock.", cmd: "kaizian-layout apply macos" },
      { id: "win11", name: "Windows 11", badge: "Preset", wire: ["bar:bottom", "apps:center"], note: "Centered bottom taskbar.", cmd: "kaizian-layout apply win11" },
      { id: "ubuntu", name: "Ubuntu", badge: "Preset", wire: ["bar:top", "dock:left"], note: "Top bar + left edge dock.", cmd: "kaizian-layout apply ubuntu" },
      { id: "elementary", name: "elementary", badge: "Preset", wire: ["bar:top", "dock:bottom"], note: "Minimal top bar + dock.", cmd: "kaizian-layout apply elementary" },
      { id: "chromeos", name: "ChromeOS", badge: "Preset", wire: ["bar:bottom", "launcher:left", "apps:center"], note: "Bottom shelf bar.", cmd: "kaizian-layout apply chromeos" },
      { id: "compact", name: "Compact Island", badge: "Preset", wire: ["island:bottom"], note: "One centered island at the bottom.", cmd: "kaizian-layout apply compact" },
      { id: "cinnamon", name: "Cinnamon", badge: "Preset", wire: ["bar:bottom", "apps:left"], note: "Classic full bottom bar.", cmd: "kaizian-layout apply cinnamon" }
    ]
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
    media: {
      title: "Media & Images",
      desc: "mpv plays music and video and imv opens pictures out of the box; pick another and every file of that kind follows.",
      bullets: [
        "Sets the default app for audio, video and image files (xdg-mime)",
        "Ferricone, VLC and GIMP install on demand when you pick them",
        "Ferricone follows your theme live through Theme Sync"
      ],
      note: "Available in Welcome, Settings > Default Apps, and Setup > Defaults.",
      options: [
        { id: "mpv", name: "mpv", badge: "Default Player", note: "Plays almost anything. Included.", cmd: "kaizian default media mpv" },
        { id: "ferricone", name: "Ferricone", badge: "Player", note: "Modern VLC redux, live theme sync.", cmd: "kaizian default media ferricone" },
        { id: "vlc", name: "VLC", badge: "Player", note: "The classic, with every option.", cmd: "kaizian default media vlc" },
        { id: "imv", name: "imv", badge: "Default Viewer", note: "Keyboard-driven. Included.", cmd: "kaizian default image imv" },
        { id: "gimp", name: "GIMP", badge: "Image app", note: "Opens pictures ready to edit.", cmd: "kaizian default image gimp" }
      ]
    },
    windows: {
      title: "Windows",
      desc: "Tiling by default, or floating windows like a classic desktop, or niri-style scrolling columns. Title bar buttons come in four looks, in either corner.",
      bullets: [
        "Window mode reaches every workspace at once, or set one workspace apart in Settings > Workspaces",
        "Snap zones: Super and the arrows, or drag a window to a screen edge, for halves and quarters",
        "Title bar buttons in Kaizian's style, macOS-style circles in your theme's tones or the classic colors, or GNOME's"
      ],
      note: "Available in Welcome, Settings > System Layout, and Settings > Windows.",
      options: [
        { id: "tiling", name: "Tiling", badge: "Default", note: "Windows share the screen, no overlap.", cmd: "kaizian-layout window-mode dwindle --all" },
        { id: "floating", name: "Floating", badge: "Window mode", note: "Windows open where you put them.", cmd: "kaizian-layout window-mode floating --all" },
        { id: "scrolling", name: "Scrolling", badge: "Window mode", note: "Columns that scroll sideways.", cmd: "kaizian-layout window-mode scrolling --all" },
        { id: "btn-kaizian", name: "Kaizian buttons", badge: "Default", note: "Kaizian's own title bar buttons.", cmd: "kaizian-layout titlebar style kaizian" },
        { id: "btn-circles", name: "Circles", badge: "Buttons", note: "macOS-style, in your theme's tones.", cmd: "kaizian-layout titlebar style circles && kaizian-layout titlebar colors theme" },
        { id: "btn-classic", name: "Classic circles", badge: "Buttons", note: "Red, yellow and green.", cmd: "kaizian-layout titlebar style circles && kaizian-layout titlebar colors classic" },
        { id: "btn-gnome", name: "GNOME buttons", badge: "Buttons", note: "GNOME's look.", cmd: "kaizian-layout titlebar style gnome" },
        { id: "btn-left", name: "Buttons on the left", badge: "Corner", note: "Right is the default.", cmd: "kaizian-layout titlebar corner left" }
      ]
    },
    icons: {
      title: "Icons",
      desc: "Reversal's colorful, rounded icons by default, in the color nearest your theme's accent. Switch sets and the dock, the app menu and your folders follow.",
      bullets: [
        "Folders take their color from your theme: its accent, its window border, its sidebar highlight, or Yaru's own",
        "Apps a set has no icon for get a matching rounded cover",
        "Every theme change redraws the icons in its colors"
      ],
      note: "Available in Settings > Appearance > Icons.",
      options: [
        { id: "reversal", name: "Reversal", badge: "Default", note: "Colorful and rounded, in your accent's color.", cmd: "kaizian-theme-sync icons set reversal && kaizian-theme-sync icons apply" },
        { id: "whitesur", name: "WhiteSur", badge: "Icon set", note: "macOS-style.", cmd: "kaizian-theme-sync icons set whitesur && kaizian-theme-sync icons apply" },
        { id: "yaru", name: "Yaru", badge: "Icon set", note: "Ubuntu's icons.", cmd: "kaizian-theme-sync icons set yaru && kaizian-theme-sync icons apply" },
        { id: "adwaita", name: "Adwaita", badge: "Icon set", note: "GNOME's own; every app keeps its icon.", cmd: "kaizian-theme-sync icons set adwaita && kaizian-theme-sync icons apply" }
      ]
    },
    network: {
      title: "Network",
      desc: "DNS comes from your network until you pick a provider, and Tailscale joins your computers and phone in one private network when you want it.",
      bullets: [
        "Pick Cloudflare, Google or AliDNS, or your own servers, for the whole system",
        "Tailscale installs only when you choose it, and signs you in through your browser",
        "Reach this computer from anywhere, and send files to it"
      ],
      note: "DNS in Settings > Network; Tailscale in Welcome, or Install > Service in the menu.",
      options: [
        { id: "dhcp", name: "From your network", badge: "Default", note: "Whatever the router hands out.", cmd: "kaizian dns DHCP" },
        { id: "cloudflare", name: "Cloudflare", badge: "DNS", note: "1.1.1.1, and its IPv6 servers.", cmd: "kaizian dns Cloudflare" },
        { id: "google", name: "Google", badge: "DNS", note: "8.8.8.8, and its IPv6 servers.", cmd: "kaizian dns Google" },
        { id: "custom", name: "Custom", badge: "DNS", note: "Servers of your own.", cmd: "kaizian dns Custom" },
        { id: "no-tailscale", name: "No Tailscale", badge: "Default", note: "Nothing installed.", cmd: "kaizian setup tailscale none" },
        { id: "tailscale", name: "Tailscale", badge: "Service", note: "Install it and sign in. Free for personal use.", cmd: "kaizian setup tailscale tailscale" }
      ]
    },
    ai: {
      title: "AI & Dictation",
      desc: "Run coding agents when you want them, turn AI completely off when you don't, and keep 100% local offline speech-to-text separate.",
      bullets: [
        "No AI hides the Agents bar widget, shortcuts, launchers, and Install > AI without uninstalling anything",
        "15 coding agents install on demand via mise or digest-verified GitHub releases",
        "Dictation (Voxtype / Hex) is off until you pick it, then runs 100% locally offline — voice never leaves your machine"
      ],
      note: "Toggle AI any time in Welcome or Settings > Default Apps.",
      options: [
        { id: "none", name: "No AI", badge: "Switch", note: "Takes AI cleanly off the desktop.", cmd: "kaizian ai off" },
        { id: "claude", name: "Claude Code", badge: "Agent", note: "Anthropic's coding agent.", cmd: "kaizian ai use claude" },
        { id: "codex", name: "Codex", badge: "Agent", note: "OpenAI's CLI coding agent.", cmd: "kaizian ai use codex" },
        { id: "agy", name: "Gemini", badge: "Agent", note: "Google Antigravity CLI.", cmd: "kaizian ai use agy" },
        { id: "opencode", name: "OpenCode", badge: "Agent", note: "Open-source agent for any model.", cmd: "kaizian ai use opencode" },
        { id: "grok", name: "Grok", badge: "Agent", note: "xAI's coding agent.", cmd: "kaizian ai use grok" },
        { id: "copilot", name: "Copilot", badge: "Agent", note: "GitHub's CLI agent.", cmd: "kaizian ai use copilot" },
        { id: "crush", name: "Crush", badge: "Agent", note: "Charm's terminal agent.", cmd: "kaizian ai use crush" },
        { id: "cursor-agent", name: "Cursor", badge: "Agent", note: "Cursor's terminal agent.", cmd: "kaizian ai use cursor-agent" },
        { id: "amp", name: "Amp", badge: "Agent", note: "Sourcegraph's agent.", cmd: "kaizian ai use amp" },
        { id: "kimi", name: "Kimi", badge: "Agent", note: "Moonshot AI's agent.", cmd: "kaizian ai use kimi" },
        { id: "qwen", name: "Qwen Code", badge: "Agent", note: "Alibaba's coding agent.", cmd: "kaizian ai use qwen" },
        { id: "kilo", name: "Kilo", badge: "Agent", note: "Open-source coding agent.", cmd: "kaizian ai use kilo" },
        { id: "devin", name: "Devin", badge: "Agent", note: "Cognition's agent.", cmd: "kaizian ai use devin" },
        { id: "pi", name: "Pi", badge: "Agent", note: "A small, open agent.", cmd: "kaizian ai use pi" },
        { id: "openclaw", name: "OpenClaw", badge: "Agent", note: "A personal assistant.", cmd: "kaizian ai use openclaw" },
        { id: "no-dictation", name: "No dictation", badge: "Default", note: "Nothing runs in the background, no keys bound.", cmd: "kaizian default dictation off" },
        { id: "voxtype", name: "Voxtype", badge: "Dictation", note: "Included, off until you pick it. Super+Ctrl.", cmd: "kaizian default dictation voxtype" },
        { id: "hex", name: "Hex", badge: "Dictation", note: "100% local offline dictation (Linux beta).", cmd: "kaizian default dictation hex" }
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
    // The layout pictures are of the theme being previewed.
    if (document.getElementById("layout-strip")) renderLayouts();
  }

  let currentTab = "files";
  let selectedByTab = {
    files: "nautilus",
    shell: "fish",
    browser: "brave-origin",
    editor: "plain",
    ai: "none"
  };

  function themeName() {
    return (THEMES[document.documentElement.dataset.theme] || THEMES.kaizian).name;
  }

  function layoutShot(layout) {
    const theme = THEMES[document.documentElement.dataset.theme] ? document.documentElement.dataset.theme : "kaizian";
    return `assets/layouts/${theme}/${layout}.webp`;
  }

  // The defaults' cards and the inspector beside them. ids names the elements: options,
  // title, desc, list, cmd and note.
  function renderPanel(ids, spec, selectedId, pick) {
    const optionsWrap = document.getElementById(ids.options);
    optionsWrap.innerHTML = "";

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
      btn.addEventListener("click", () => pick(opt.id));
      optionsWrap.appendChild(btn);
    });

    const chosen = spec.options.find((o) => o.id === selectedId) || spec.options[0];
    document.getElementById(ids.title).textContent = `${spec.title} — ${chosen.name}`;
    document.getElementById(ids.desc).textContent = spec.desc;
    document.getElementById(ids.cmd).textContent = chosen.cmd;
    document.getElementById(ids.note).textContent = spec.note;

    const list = document.getElementById(ids.list);
    list.innerHTML = "";
    spec.bullets.forEach((line) => {
      const li = document.createElement("li");
      li.textContent = line;
      list.appendChild(li);
    });
  }

  function renderChoiceTab(tabKey) {
    const spec = CHOICES[tabKey];
    if (!spec) return;
    currentTab = tabKey;
    document.querySelectorAll("[data-tab]").forEach((btn) => {
      btn.classList.toggle("is-active", btn.dataset.tab === tabKey);
    });
    renderPanel({ options: "choice-options", title: "inspector-title", desc: "inspector-desc",
                  list: "inspector-list", cmd: "inspector-cmd", note: "inspector-note" },
                spec, selectedByTab[tabKey] || spec.options[0].id,
                (id) => { selectedByTab[tabKey] = id; renderChoiceTab(tabKey); });
  }

  // System Layouts, a section of its own: a carousel of the layouts' pictures, in the theme
  // the page previews, with arrows, the keys and a swipe, and a strip of the drawn cards to
  // pick from. The picture, its caption and the strip fit one screen.
  let selectedLayout = 0;
  function wireFor(opt) {
    const wire = document.createElement("div");
    wire.className = "layout-wire";
    opt.wire.forEach((part) => {
      const [kind, pos] = part.split(":");
      const el = document.createElement("span");
      el.className = `wire-${kind} ${pos}`;
      wire.appendChild(el);
    });
    return wire;
  }
  function showLayout(index) {
    const opts = LAYOUTS.options;
    selectedLayout = (index + opts.length) % opts.length;
    const opt = opts[selectedLayout];
    const shot = document.getElementById("layout-shot");
    shot.src = layoutShot(opt.id);
    shot.alt = `The ${opt.name} layout on a Kaizian desktop, in the ${themeName()} theme`;
    document.getElementById("layout-name").textContent = opt.name;
    document.getElementById("layout-note").textContent = opt.note;
    document.getElementById("layout-cmd").textContent = opt.cmd;
    document.getElementById("layout-count").textContent = `${selectedLayout + 1} / ${opts.length}`;
    document.querySelectorAll("#layout-strip .layout-chip").forEach((chip, i) => {
      chip.classList.toggle("is-selected", i === selectedLayout);
      chip.setAttribute("aria-selected", i === selectedLayout ? "true" : "false");
    });
    // The neighbors' pictures, so the arrows turn without a wait.
    [-1, 1].forEach((d) => { new Image().src = layoutShot(opts[(selectedLayout + d + opts.length) % opts.length].id); });
  }
  function renderLayouts() {
    const strip = document.getElementById("layout-strip");
    if (!strip.children.length) {
      LAYOUTS.options.forEach((opt, i) => {
        const chip = document.createElement("button");
        chip.type = "button";
        chip.className = "layout-chip";
        chip.setAttribute("role", "tab");
        chip.appendChild(wireFor(opt));
        const nm = document.createElement("span");
        nm.className = "layout-chip-name";
        nm.textContent = opt.name;
        chip.appendChild(nm);
        chip.addEventListener("click", () => showLayout(i));
        strip.appendChild(chip);
      });
      const carousel = document.getElementById("layout-carousel");
      document.getElementById("layout-prev").addEventListener("click", () => showLayout(selectedLayout - 1));
      document.getElementById("layout-next").addEventListener("click", () => showLayout(selectedLayout + 1));
      carousel.addEventListener("keydown", (e) => {
        if (e.key === "ArrowLeft") { showLayout(selectedLayout - 1); e.preventDefault(); }
        if (e.key === "ArrowRight") { showLayout(selectedLayout + 1); e.preventDefault(); }
      });
      let startX = null;
      const stage = carousel.querySelector(".layout-stage");
      stage.addEventListener("touchstart", (e) => { startX = e.touches[0].clientX; }, { passive: true });
      stage.addEventListener("touchend", (e) => {
        if (startX === null) return;
        const dx = e.changedTouches[0].clientX - startX;
        startX = null;
        if (Math.abs(dx) > 40) showLayout(selectedLayout + (dx < 0 ? 1 : -1));
      });
    }
    showLayout(selectedLayout);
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
  renderLayouts();
})();
