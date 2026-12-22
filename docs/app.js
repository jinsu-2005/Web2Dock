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

  // 2. Interactive Control Handle 2.0 Sandbox
  const handle = document.getElementById("demoHandle");
  const handleIcon = document.getElementById("demoHandleIcon");
  const shieldBadge = document.getElementById("demoShieldBadge");
  const drawer = document.getElementById("demoDrawer");
  const closeDrawer = document.getElementById("closeDemoDrawer");
  const statusEl = document.getElementById("demoStatus");

  const state = {
    shape: "pill",
    effect: "glass",
    anchor: "top",
    panelColor: "#0A1628",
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
    handle.className = `demo-handle shape-${state.shape} effect-${state.effect} anchor-${state.anchor}`;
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
      statusEl.textContent = state.open
        ? "Expanded panel active. Tap close to hide."
        : "Tap the handle to expand the panel";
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
        if (autoOpen === false) state.open = false;
      }
      renderSandbox();
    });
  }

  bindChips("shapeChips", "shape", false);
  bindChips("effectChips", "effect", false);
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

  // 3. Copy Catalog JSON snippet
  const copyBtn = document.getElementById("copySchemaBtn");
  const snippet = document.getElementById("catalogSnippet");
  copyBtn?.addEventListener("click", async () => {
    if (!snippet) return;
    try {
      await navigator.clipboard.writeText(snippet.textContent || "");
      const span = copyBtn.querySelector("span");
      if (span) {
        span.textContent = "Copied";
        setTimeout(() => {
          span.textContent = "Copy";
        }, 1600);
      }
    } catch {
      // Clipboard API unavailable
    }
  });

  // 4. Lightweight IntersectionObserver scroll reveal (zero scroll listeners)
  const reveals = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add("visible");
            io.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.12 }
    );
    reveals.forEach((el) => io.observe(el));
  } else {
    reveals.forEach((el) => el.classList.add("visible"));
  }
})();
