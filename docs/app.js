(() => {
  // 1. Dual-mode Light / Dark theme (respects system preference + manual toggle)
  const root = document.documentElement;
  const themeToggle = document.getElementById("themeToggle");
  const themeIcon = document.getElementById("themeIcon");
  const savedTheme = localStorage.getItem("web2dock_site_theme");
  const systemDark = window.matchMedia("(prefers-color-scheme: dark)").matches;

  function applyTheme(theme) {
    root.setAttribute("data-theme", theme);
    if (themeIcon) {
      themeIcon.className = theme === "dark" ? "ph-bold ph-sun" : "ph-bold ph-moon";
    }
  }

  applyTheme(savedTheme || (systemDark ? "dark" : "light"));

  themeToggle?.addEventListener("click", () => {
    const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
    localStorage.setItem("web2dock_site_theme", next);
    applyTheme(next);
  });

  // 2. Seamless One-Tap Add Catalog Feed to Web2Dock Android App
  const urlInput = document.getElementById("catalogUrlInput");
  const openInAppBtn = document.getElementById("openInAppBtn");
  const statusNote = document.getElementById("quickAddStatus");

  openInAppBtn?.addEventListener("click", () => {
    const raw = (urlInput?.value || "").trim();
    const target = raw || "https://github.com/jinsu-2005/web2dock-catalog/blob/main/catalog.json";
    if (!/^https?:\/\//i.test(target)) {
      if (statusNote) statusNote.textContent = "Enter a valid https:// catalog JSON URL.";
      return;
    }
    const deepLink = `web2dock://catalog?url=${encodeURIComponent(target)}`;
    if (statusNote) statusNote.textContent = "Opening Web2Dock to preview and add this catalog...";
    window.location.href = deepLink;
  });

  // 3. Interactive Control Handle 2.0 Sandbox
  const handle = document.getElementById("demoHandle");
  const handleIcon = document.getElementById("demoHandleIcon");
  const shieldBadge = document.getElementById("demoShieldBadge");
  const drawer = document.getElementById("demoDrawer");
  const closeDrawer = document.getElementById("closeDemoDrawer");
  const statusEl = document.getElementById("demoStatus");

  const state = {
    shape: "pill",
    anchor: "top",
    panelColor: "#000000",
    open: false,
  };

  function iconForAnchor(anchor, shape) {
    if (shape === "ring") return "";
    if (shape === "orb") return "ph-bold ph-squares-four";
    if (anchor === "bottom") return "ph-bold ph-caret-up";
    if (anchor === "left") return "ph-bold ph-caret-right";
    if (anchor === "right") return "ph-bold ph-caret-left";
    return "ph-bold ph-caret-down";
  }

  function renderSandbox() {
    if (!handle || !drawer) return;
    handle.className = `demo-handle shape-${state.shape} effect-glass anchor-${state.anchor}`;
    const iconClass = iconForAnchor(state.anchor, state.shape);
    if (handleIcon) {
      handleIcon.className = iconClass;
      handleIcon.hidden = !iconClass;
    }
    if (shieldBadge) {
      shieldBadge.hidden = state.shape !== "capsule";
    }
    drawer.style.background = state.panelColor;
    drawer.classList.toggle("dock-bottom", state.anchor === "bottom");
    drawer.classList.toggle("open", state.open);
    drawer.setAttribute("aria-hidden", String(!state.open));
    handle.style.opacity = state.open ? "0" : "1";
    handle.style.pointerEvents = state.open ? "none" : "auto";
    if (statusEl) {
      statusEl.textContent = state.open ? "Tap arrow to close" : "Tap the handle to expand";
    }
  }

  function bindChips(containerId, key, autoOpen) {
    const group = document.getElementById(containerId);
    if (!group) return;
    group.addEventListener("click", (e) => {
      const btn = e.target.closest("button.chip");
      if (!btn) return;
      group.querySelectorAll("button.chip").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      const val = btn.dataset[key];
      if (!val) return;
      if (key === "panel") {
        state.panelColor = val;
        state.open = true;
      } else {
        state[key] = val;
        if (!autoOpen) state.open = false;
      }
      renderSandbox();
    });
  }

  bindChips("shapeChips", "shape", false);
  bindChips("anchorChips", "anchor", false);
  bindChips("panelColorChips", "panel", true);

  handle?.addEventListener("click", () => {
    state.open = true;
    renderSandbox();
  });

  closeDrawer?.addEventListener("click", () => {
    state.open = false;
    renderSandbox();
  });

  renderSandbox();
})();
