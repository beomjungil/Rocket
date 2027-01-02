const picker = document.querySelector("#lang");
const { regions, copy } = catalog;
const codes = Object.keys(regions);
function resolveLocale(preferences) {
  for (const preference of preferences) {
    let tag;
    try {
      tag = new Intl.Locale(preference.replaceAll("_", "-"));
    } catch {
      continue;
    }
    const { baseName, language, region } = tag;
    if (Object.hasOwn(regions, baseName)) return baseName;
    if (language === "zh") {
      if (tag.maximize().script === "Hant")
        return ["HK", "MO"].includes(region) ? "zh-HK" : "zh-TW";
      return "zh-CN";
    }
    if (language === "pt")
      return !region || region === "BR" ? "pt-BR" : "pt-PT";
    if (language === "es" && region && region !== "ES" && region !== "GQ")
      return "es-419";
    if (language === "nb" || language === "nn") return "no";
    if (Object.hasOwn(regions, language)) return language;
  }
  return "en";
}

const options = codes.map((code) => {
  const name = new Intl.DisplayNames([code], { type: "language" }).of(code);
  const option = new Option(name, code);
  option.lang = code;
  option.dir = "auto";
  return option;
});
picker.add(new Option("Automatic", "auto"));
for (const option of options.sort((a, b) => a.text.localeCompare(b.text)))
  picker.add(option);
function renderLanguage() {
  const code =
    picker.value === "auto"
      ? resolveLocale(
          navigator.languages?.length
            ? navigator.languages
            : [navigator.language],
        )
      : picker.value;
  const region = regions[code],
    rtl = ["he", "ar"].includes(code);
  const t = { ...copy[region.base], ...region };
  const path = (...parts) => parts.join(rtl ? " ← " : " → ");
  t.viewPath = path("⁦⌘,⁩", t.settings, t.general, t.view);
  t.updatePath = path(t.settings, "Rocket", t.updates);
  t.requirements =
    code === "ko"
      ? "macOS 26 이상 · Apple Silicon"
      : "macOS 26+ · Apple silicon";
  t.report += " ↗";
  document.documentElement.lang = code;
  document.documentElement.dir = rtl ? "rtl" : "ltr";
  document.title = "Rocket — " + t.headline;
  const description = [t.free, t.grid, t.panel, t.requirements].join(" ");
  document.querySelector('[name="description"]').content = description;
  document.querySelector('[property="og:title"]').content = document.title;
  document.querySelector('[property="og:description"]').content = description;
  for (const el of document.querySelectorAll("[data-i18n]"))
    el.textContent = t[el.dataset.i18n];
  for (const video of document.querySelectorAll("video"))
    video.setAttribute("aria-label", t[video.getAttribute("aria-describedby")]);
  document.querySelector(".down").setAttribute("aria-label", t.demo);
  picker.options[0].text =
    t.auto + " · " + picker.querySelector('[value="' + code + '"]').text;
  picker.setAttribute("aria-label", t.language);
  picker.parentElement.title = picker.options[picker.selectedIndex].text;
  document.querySelector("#code").textContent = code
    .split("-")[0]
    .toUpperCase();
}
try {
  const saved = localStorage.getItem("rocket-lang");
  if (Object.hasOwn(regions, saved)) picker.value = saved;
} catch {}
picker.onchange = () => {
  try {
    if (picker.value === "auto") localStorage.removeItem("rocket-lang");
    else localStorage.setItem("rocket-lang", picker.value);
  } catch {}
  renderLanguage();
};
window.addEventListener("languagechange", () => {
  if (picker.value === "auto") renderLanguage();
});
renderLanguage();
