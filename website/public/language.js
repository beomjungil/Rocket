const picker = document.querySelector("#lang");
const regions = Object.fromEntries(codes.map((code) => [code, true]));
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
picker.add(new Option(picker.dataset.auto, "auto"));
for (const option of options.sort((a, b) => a.text.localeCompare(b.text)))
  picker.add(option);

const current = document.documentElement.lang;
const root = location.pathname === "/";
function preferred() {
  return resolveLocale(
    navigator.languages?.length ? navigator.languages : [navigator.language],
  );
}
function navigate(code, replace = false) {
  if (code === current && (!root || !replace)) return;
  const dest = "/" + code + "/" + location.search + location.hash;
  if (replace) location.replace(dest);
  else location.assign(dest);
}

// Only send a known provider name. Never send the referring URL or a search query.
function referralSource() {
  if (
    !document.referrer ||
    navigator.globalPrivacyControl ||
    navigator.doNotTrack === "1"
  )
    return "";
  const host = new URL(document.referrer).hostname;
  const providers = {
    "chatgpt.com": "chatgpt",
    "chat.openai.com": "chatgpt",
    "perplexity.ai": "perplexity",
    "claude.ai": "claude",
    "gemini.google.com": "gemini",
    "copilot.microsoft.com": "copilot",
    "bing.com": "bing",
    "duckduckgo.com": "duckduckgo",
    "naver.com": "naver",
    "search.yahoo.com": "yahoo",
  };
  if (/^(www\.)?google\.(com|[a-z]{2}|(?:com|co)\.[a-z]{2})$/.test(host))
    return "google";
  for (const [domain, name] of Object.entries(providers))
    if (host === domain || host.endsWith("." + domain)) return name;
  return "";
}

let saved;
try {
  saved = localStorage.getItem("rocket-lang");
} catch {}
const explicit = codes.includes(saved);
let referral = referralSource();
if (root) {
  const target = explicit ? saved : preferred();
  if (target !== "en" || explicit) {
    try {
      if (referral) sessionStorage.setItem("rocket-source", referral);
    } catch {}
    referral = "";
    navigate(target, true);
  }
} else {
  try {
    referral ||= sessionStorage.getItem("rocket-source") || "";
    sessionStorage.removeItem("rocket-source");
  } catch {}
}
picker.value = !explicit && current === preferred() ? "auto" : current;
picker.options[0].text +=
  " · " + picker.querySelector('[value="' + preferred() + '"]').text;
picker.parentElement.title = picker.options[picker.selectedIndex].text;
picker.onchange = () => {
  const automatic = picker.value === "auto";
  try {
    if (automatic) localStorage.removeItem("rocket-lang");
    else localStorage.setItem("rocket-lang", picker.value);
  } catch {}
  picker.parentElement.title = picker.options[picker.selectedIndex].text;
  navigate(automatic ? preferred() : picker.value);
};
window.addEventListener("languagechange", () => {
  if (picker.value === "auto") navigate(preferred(), true);
});
