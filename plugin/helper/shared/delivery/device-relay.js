// Each Bollard device names the relay authorized for its app. Older Heeler
// registrations keep their existing host-wide route. Never fall back for an
// invalid explicit route: a device token belongs only at its chosen relay.
export function deviceRelay(entry) {
  if (!Object.hasOwn(entry, "relay_url")) return {};
  try {
    const url = new URL(entry.relay_url);
    if (url.username || url.password || url.search || url.hash) return null;
    if (url.protocol !== "https:" &&
        !(url.protocol === "http:" && ["127.0.0.1", "[::1]", "localhost"].includes(url.hostname))) return null;
    return { relayUrl: url.href.replace(/\/+$/, "") };
  } catch {
    return null;
  }
}
