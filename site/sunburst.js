// Interactive disk map of a sample home folder. Sizes are in GB.
(() => {
  const data = {
    name: "Home", children: [
      { name: "Library", children: [
        { name: "Developer", children: [
          { name: "Xcode", children: [
            { name: "DerivedData", size: 38 }, { name: "iOS DeviceSupport", size: 24 }, { name: "Archives", size: 6 } ] },
          { name: "CoreSimulator", children: [ { name: "Devices", size: 31 }, { name: "Caches", size: 4 } ] } ] },
        { name: "Caches", children: [
          { name: "Homebrew", size: 9 }, { name: "Google", size: 6 }, { name: "Yarn", size: 5 }, { name: "Other caches", size: 7 } ] },
        { name: "Containers", children: [ { name: "Docker", size: 48 }, { name: "Other apps", size: 9 } ] },
        { name: "Application Support", children: [ { name: "Slack", size: 4 }, { name: "Code", size: 3 }, { name: "Other", size: 8 } ] } ] },
      { name: "Code", children: [
        { name: "storefront", children: [ { name: "node_modules", size: 14 }, { name: ".next", size: 6 }, { name: "src", size: 1 } ] },
        { name: "mobile-app", children: [ { name: "build", size: 12 }, { name: "Pods", size: 7 }, { name: "ios", size: 2 } ] },
        { name: "dashboard", children: [ { name: "node_modules", size: 9 }, { name: "dist", size: 2 } ] },
        { name: "experiments", children: [ { name: "models", size: 22 }, { name: "datasets", size: 11 } ] } ] },
      { name: "Movies", children: [ { name: "Screen recordings", size: 28 }, { name: "Edits", size: 15 } ] },
      { name: "Downloads", children: [ { name: "Installers (.dmg)", size: 14 }, { name: "Archives (.zip)", size: 9 }, { name: "Other", size: 5 } ] },
      { name: "Pictures", children: [ { name: "Photos Library", size: 16 } ] },
      { name: "Documents", children: [ { name: "Projects", size: 6 }, { name: "Scans", size: 2 } ] },
    ],
  };

  const palette = ["#FF375F", "#0A84FF", "#00B8C9", "#B956E8", "#FF375F", "#0A84FF", "#00B8C9"];
  const HUB = 84, RING = 64, GAP = 4, DEPTH = 3;

  // Sum sizes and link parents.
  (function total(node, parent) {
    node.parent = parent;
    if (node.children) node.size = node.children.reduce((s, c) => s + total(c, node), 0);
    node.children?.sort((a, b) => b.size - a.size);
    return node.size;
  })(data, null);

  const svg = document.getElementById("sunburst");
  const hubName = document.querySelector(".hub-name");
  const hubSize = document.querySelector(".hub-size");
  const upButton = document.querySelector(".hub-up");
  const ns = "http://www.w3.org/2000/svg";
  let focus = data;

  const fmt = (gb) => gb >= 1 ? `${Math.round(gb)} GB` : `${Math.round(gb * 1000)} MB`;

  function shade(hex, depth) {
    // Lighten deeper rings toward the paper colour.
    const n = parseInt(hex.slice(1), 16), t = depth * 0.2;
    const mix = (c, p) => Math.round(c + (p - c) * t);
    const r = mix(n >> 16, 0xEE), g = mix((n >> 8) & 255, 0xF0), b = mix(n & 255, 0xF7);
    return `rgb(${r},${g},${b})`;
  }

  function arc(r0, r1, a0, a1) {
    const large = a1 - a0 > Math.PI ? 1 : 0;
    const p = (r, a) => `${(r * Math.sin(a)).toFixed(2)} ${(-r * Math.cos(a)).toFixed(2)}`;
    if (a1 - a0 >= 2 * Math.PI - 1e-6) a1 = a0 + 2 * Math.PI - 1e-4;
    return `M${p(r1, a0)} A${r1} ${r1} 0 ${large} 1 ${p(r1, a1)} L${p(r0, a1)} A${r0} ${r0} 0 ${large} 0 ${p(r0, a0)} Z`;
  }

  function showHub(node) {
    hubName.textContent = node.name;
    hubSize.textContent = fmt(node.size);
  }

  function render() {
    svg.querySelectorAll("g.ring").forEach((g) => g.remove());
    const rings = Array.from({ length: DEPTH }, () => {
      const g = document.createElementNS(ns, "g");
      g.setAttribute("class", "ring");
      svg.appendChild(g);
      return g;
    });

    (function layout(node, depth, start, colour) {
      let angle = start;
      node.children?.forEach((child, i) => {
        const span = (child.size / focus.size) * 2 * Math.PI;
        const base = depth === 0 ? palette[i % palette.length] : colour;
        if (span > 0.012) {
          const r0 = HUB + depth * (RING + GAP);
          const path = document.createElementNS(ns, "path");
          path.setAttribute("d", arc(r0, r0 + RING, angle, angle + span));
          path.setAttribute("fill", shade(base, depth));
          const opens = !!child.children;
          path.classList.toggle("leaf", !opens);
          if (opens) {
            path.setAttribute("tabindex", "0");
            path.setAttribute("role", "button");
          }
          path.setAttribute("aria-label", `${child.name}, ${fmt(child.size)}`);
          const enter = () => { svg.classList.add("hovering"); path.classList.add("active"); showHub(child); };
          const leave = () => { svg.classList.remove("hovering"); path.classList.remove("active"); showHub(focus); };
          path.addEventListener("pointerenter", enter);
          path.addEventListener("pointerleave", leave);
          path.addEventListener("focus", enter);
          path.addEventListener("blur", leave);
          if (opens) {
            const open = () => { focus = child; render(); };
            path.addEventListener("click", open);
            path.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); open(); } });
          }
          rings[depth].appendChild(path);
          if (depth + 1 < DEPTH) layout(child, depth + 1, angle, base);
        }
        angle += span;
      });
    })(focus, 0, 0, null);

    svg.classList.remove("hovering");
    showHub(focus);
    upButton.hidden = !focus.parent;
  }

  upButton.addEventListener("click", () => { if (focus.parent) { focus = focus.parent; render(); } });
  render();

  // Copy buttons
  document.querySelectorAll(".command").forEach((box) => {
    const button = box.querySelector(".copy");
    button.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(box.dataset.copy);
        button.textContent = "Copied";
        button.classList.add("done");
        setTimeout(() => { button.textContent = "Copy"; button.classList.remove("done"); }, 1800);
      } catch {
        button.textContent = "Select and copy";
      }
    });
  });
})();
