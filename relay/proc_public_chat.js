// Only loaded in the relay chat frame. Let KoL send and render its own chat.
(() => {
  "use strict";

  const script = document.currentScript;
  const { player, pwd, skip } = script.dataset;
  script.remove();
  if (!player || !pwd || !window.fetch || window.procAndRollActive) return;
  window.procAndRollActive = true;

  const handled = new Set(skip.split(" "));
  const request = window.fetch.bind(window);
  let queue = Promise.resolve();
  let lastMid = 0;
  let started = false;

  function rotate(channel, mid) {
    channel = String(channel || "").replace(/^\//, "").toLowerCase();
    if (!/^[a-z][a-z0-9_-]*$/.test(channel) || handled.has(channel)) return;
    if (mid !== "classic") {
      if (!Number.isSafeInteger(mid) || mid <= lastMid) return;
      lastMid = mid;
    }

    // Only metadata goes back to this KoLmafia session. Keep turns in order
    // even when KoL returns several lines in a single response.
    queue = queue.then(() => request("/proc_public.ash", {
      method: "POST",
      mode: "same-origin",
      redirect: "error",
      body: new URLSearchParams({ player, pwd, channel, mid }),
    })).catch(() => {}); // Never replay an uncertain turn.
  }

  function tabbed(data, initial) {
    if (!Array.isArray(data?.msgs)) return;
    const own = data.msgs.filter(line => line?.type === "public"
      && String(line.who?.id) === player && /^[01]$/.test(line.format ?? 0)
      && /^[1-9]\d*$/.test(line.mid) && Number.isSafeInteger(Number(line.mid)));
    // Leave the original response and its display order untouched.
    for (const line of own.sort((a, b) => a.mid - b.mid)) {
      const mid = Number(line.mid);
      if (initial || Number(line.notnew)) lastMid = Math.max(lastMid, mid);
      else rotate(line.channel, mid);
    }
  }

  function classic(html) {
    // Only the sender link immediately after a channel tag is authoritative.
    // Never render a chat line or follow a link from it.
    for (const line of html.split(/<br\s*\/?>/i)) {
      const anchor = line.match(/<a\b([^>]*)>/i);
      if (!anchor) continue;
      const prefix = line.slice(0, anchor.index).replace(/<\/?(?:b|i|font|span)\b[^>]*>/gi, "").trim();
      const channel = prefix.match(/^\[([a-z][\w-]*)\]$/i);
      const who = anchor[1].match(/\shref\s*=\s*["']?\/?showplayer\.php\?who=(\d+)(?=["'\s&]|$)/i);
      if (channel && who?.[1] === player && /<b\b/i.test(line.slice(0, anchor.index))) {
        rotate(channel[1], "classic");
      }
    }
  }

  function observe(url, value) {
    const submit = url.pathname === "/submitnewchat.php";
    // The first poll can include history from before the chat pane opened.
    const initial = !submit && (!started || url.searchParams.get("lasttime") === "0");
    started = true;
    if (typeof value === "string") {
      if (!value.trimStart().startsWith("{")) {
        if (submit && location.pathname === "/lchat.php") classic(value);
        return;
      }
      value = JSON.parse(value);
    }
    tabbed(value, initial);
  }

  function chatURL(raw) {
    if (!raw) return;
    const url = new URL(raw, location.href);
    if (url.origin === location.origin && /^\/(submitnewchat|newchatmessages)\.php$/.test(url.pathname)) {
      return url;
    }
  }

  // Read completed responses only. No extra polls, no access to outgoing
  // form fields and no changes to either transport's return value.
  const send = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = function (...args) {
    this.addEventListener("loadend", () => {
      try {
        const url = chatURL(this.responseURL);
        if (url && this.status === 200) observe(url, this.response);
      } catch { /* An unreadable response must leave chat alone. */ }
    }, { once: true });
    return send.apply(this, args);
  };

  window.fetch = function (...args) {
    const pending = request(...args);
    pending.then(response => {
      const url = chatURL(response.url);
      if (url && response.ok) return response.clone().text().then(text => observe(url, text));
    }).catch(() => {});
    return pending;
  };
})();
