const lang = document.querySelector("#lang");
const labels = document.querySelectorAll("[data-ko]");
for (const label of labels) label.dataset.en = label.textContent;
function language(ko) {
  const code = ko ? "ko" : "en";
  document.documentElement.lang = code;
  document.title = ko
    ? "Rocket — Mac용 앱 런처"
    : "Rocket — App launcher for Mac";
  lang.textContent = ko ? "English" : "한국어";
  lang.setAttribute("aria-label", lang.textContent);
  for (const label of labels) label.textContent = label.dataset[code];
  document
    .querySelectorAll("video")
    .forEach((video, i) =>
      video.setAttribute("aria-label", modes[i].textContent),
    );
}
const modes = document.querySelectorAll(".modes button");
const demos = document.querySelectorAll("article");
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
let choice = navigator.language.startsWith("ko");
try {
  choice = (
    localStorage.getItem("rocket-lang") ?? navigator.language
  ).startsWith("ko");
} catch {}
language(choice);
lang.onclick = () => {
  language(document.documentElement.lang !== "ko");
  try {
    localStorage.setItem("rocket-lang", document.documentElement.lang);
  } catch {}
};
function select(index) {
  demos.forEach((demo, i) => {
    demo.hidden = i !== index;
    modes[i].setAttribute("aria-pressed", String(!demo.hidden));
    const video = demo.querySelector("video");
    if (demo.hidden) video.pause();
    else if (!reduced.matches) video.play().catch(() => {});
  });
}
modes.forEach((button, i) => (button.onclick = () => select(i)));
document
  .querySelectorAll('a[href="#demo"]')
  .forEach((a) => (a.onclick = () => select(0)));
const visibility = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    if (!isIntersecting && target.currentTime > 0) target.pause();
  }
});
document
  .querySelectorAll("video")
  .forEach((video) => visibility.observe(video));

fetch("/sponsors.json")
  .then((response) => (response.ok ? response.json() : null))
  .then((status) => {
    if (status?.available === true)
      document
        .querySelectorAll(".sponsor")
        .forEach((link) => (link.hidden = false));
  })
  .catch(() => {});

// Paint a deterministic twilight landscape once per viewport size.
const canvas = document.querySelector("canvas");
function draw() {
  const w = canvas.clientWidth,
    h = canvas.clientHeight;
  const scale = Math.min(devicePixelRatio, 2, 3200 / w);
  canvas.width = Math.round(w * scale);
  canvas.height = Math.round(h * scale);
  const c = canvas.getContext("2d");
  c.scale(scale, scale);
  let seed = 81;
  const rand = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const sky = c.createLinearGradient(0, 0, 0, h);
  for (const [at, color] of [
    [0, "#030b1d"],
    [0.3, "#0d2452"],
    [0.56, "#214788"],
    [0.7, "#506dc4"],
    [0.79, "#cb93b6"],
    [0.86, "#ffb678"],
    [1, "#ffded1"],
  ])
    sky.addColorStop(at, color);
  c.fillStyle = sky;
  c.fillRect(0, 0, w, h);
  function light(x, y, r, color) {
    const g = c.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, color);
    g.addColorStop(1, "transparent");
    c.fillStyle = g;
    c.fillRect(x - r, y - r, 2 * r, 2 * r);
  }
  light(w * 0.8, h * 0.45, w * 0.47, "#1a81fa44");
  light(w * 0.23, h * 0.84, w * 0.37, "#ff986b60");
  for (let i = 0; i < (w * h) / 1250; i++) {
    const x = rand() * w,
      y = rand() * h * 0.78,
      r = rand() ** 5 * 1.16 + 0.22;
    c.globalAlpha = (0.32 + rand() * 0.67) * (1 - y / h);
    if (r > 1.2) light(x, y, 7, "#bedcffa0");
    c.fillStyle = "#fff";
    c.beginPath();
    c.arc(x, y, r, 0, 7);
    c.fill();
  }
  c.globalAlpha = 1;
  const ridges = [
    [
      "#846995",
      "#d48f9f",
      [0.65, 0.7, 0.75, 0.78, 0.81, 0.8, 0.77, 0.75, 0.72, 0.7, 0.68],
    ],
    [
      "#524c87",
      "#996c9a",
      [0.66, 0.71, 0.74, 0.79, 0.8, 0.825, 0.8, 0.78, 0.74, 0.695, 0.66],
    ],
    [
      "#313768",
      "#65558b",
      [0.68, 0.735, 0.78, 0.82, 0.84, 0.83, 0.806, 0.795, 0.75, 0.72, 0.69],
    ],
    [
      "#182553",
      "#423769",
      [0.73, 0.75, 0.813, 0.84, 0.855, 0.85, 0.825, 0.81, 0.785, 0.75, 0.745],
    ],
    [
      "#101b3d",
      "#232450",
      [0.77, 0.816, 0.84, 0.86, 0.87, 0.86, 0.85, 0.828, 0.81, 0.795, 0.77],
    ],
    [
      "#090f28",
      "#101935",
      [0.805, 0.84, 0.864, 0.88, 0.884, 0.88, 0.87, 0.85, 0.84, 0.817, 0.79],
    ],
    [
      "#060b17",
      "#060b17",
      [
        0.84, 0.868, 0.895, 0.907, 0.925, 0.916, 0.89, 0.88, 0.865, 0.855,
        0.829,
      ],
    ],
  ];
  ridges.forEach(([top, bottom, points], layer) => {
    const g = c.createLinearGradient(0, h * 0.69, 0, h * 0.915);
    g.addColorStop(0, top);
    g.addColorStop(1, bottom);
    c.fillStyle = g;
    c.beginPath();
    c.moveTo(0, h);
    const waves = Array.from({ length: 10 }, (_, i) => [
      rand() * 6,
      2 ** i * 19 + rand() * 10,
      0.012 * 0.61 ** i,
    ]);
    for (let x = 0; x <= w; x++) {
      const u = (x / w) * 10,
        k = Math.min(9, Math.floor(u)),
        t = u - k;
      const noise = waves.reduce(
        (v, [phase, f, a]) => v + Math.sin((f * x) / w + phase) * a,
        0,
      );
      const y =
        points[k] * (1 - t) + points[k + 1] * t + noise * (1 - layer * 0.06);
      c.lineTo(x, h * y);
    }
    c.lineTo(w, h);
    c.fill();
  });
}
new ResizeObserver(draw).observe(canvas);
