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
})();
