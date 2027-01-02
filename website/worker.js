// GitHub redirects unpublished Sponsors pages to the developer profile.
// Only expose a direct link when the listing itself responds successfully.
export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (url.pathname !== "/sponsors.json" || request.method !== "GET") {
      return new Response("Not found", { status: 404 });
    }
    const source = url.searchParams.get("source");
    if (
      [
        "chatgpt",
        "perplexity",
        "claude",
        "gemini",
        "copilot",
        "bing",
        "duckduckgo",
        "naver",
        "yahoo",
        "google",
      ].includes(source)
    ) {
      console.log({ event: "rocket_referral", source });
    }
    const key = new URL("/sponsors.json", url.origin).href;
    const cached = await caches.default.match(key);
    if (cached) return cached;

    let available = false;
    try {
      const response = await fetch("https://github.com/sponsors/beomjungil", {
        method: "HEAD",
        redirect: "manual",
        signal: AbortSignal.timeout(4000),
        headers: {
          "User-Agent": "Rocket-Website/1.0 (+https://tryrocket.app)",
        },
      });
      available = response.status === 200;
    } catch {
      return Response.json({ available });
    }
    const result = Response.json(
      { available },
      {
        headers: { "Cache-Control": "public, max-age=600" },
      },
    );
    ctx.waitUntil(caches.default.put(key, result.clone()));
    return result;
  },
};
