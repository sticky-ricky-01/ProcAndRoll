// ==UserScript==
// @name         Proc & Roll — KoL chat
// @namespace    proc-and-roll.local
// @version      1.0.0
// @description  Type /proc to rotate name proclamations after confirmed KoL chat lines.
// @match        https://*.kingdomofloathing.com/mchat.php*
// @match        https://*.kingdomofloathing.com/lchat.php*
// @match        http://127.0.0.1/mchat.php*
// @match        http://127.0.0.1/lchat.php*
// @match        http://localhost/mchat.php*
// @match        http://localhost/lchat.php*
// @grant        none
// @sandbox      raw
// @inject-into  page
// @run-at       document-end
// ==/UserScript==

(function installProcAndRoll(bookmark) {
  "use strict";
  const here = location;
  const site = here.protocol === "https:" && /(^|\.)kingdomofloathing\.com$/i.test(here.hostname);
  const relay = ["localhost", "127.0.0.1"].includes(here.hostname) && /^https?:$/.test(here.protocol);
  const missing = () => { if (bookmark) alert("Open KoL and enter browser chat first. Then click Proc & Roll."); };
  if (!site && !relay) return missing();

  let w;
  // A bookmark runs in the top window. A userscript runs inside the chat frame.
  for (const frame of [window, window.frames.chatpane, ...Array.from(window.frames)]) {
    try {
      if (frame && frame.location.origin === here.origin && /^\/[ml]chat\.php$/.test(frame.location.pathname)) {
        w = frame;
        break;
      }
    } catch { /* Skip unrelated frames. */ }
  }
  if (!w) return missing();
  const doc = w.document;
  const key = Symbol.for("proc-and-roll.chat.v1");
  if (typeof doc[key] === "function") {
    if (bookmark) doc[key]("toggle");
    return;
  }
  const graf = () => doc.querySelector('input[name="graf"], textarea[name="graf"], #graf');
  if (!graf()) return missing();
  const request = w.fetch.bind(w);
  const sheet = here.origin + "/charsheet.php";
  const player = () => String(w.playerid || doc.querySelector('input[name="playerid"]')?.value || "");
  const token = () => w.pwdhash || doc.querySelector('input[name="pwd"]')?.value;
  let enabled = false, mode = "auto", epoch = 0, owner = "", catalog = null, busy = false;
  let waiting = 0, lastPost = 0, sawChat = false, lastId = 0n;
  let banner, fade;

  function note(message, warn = false) {
    if (!banner?.isConnected) {
      banner = doc.createElement("div");
      banner.setAttribute("role", "status");
      banner.id = "proc-and-roll-note";
      banner.style.cssText = "position:fixed;top:30px;left:6px;right:6px;z-index:2147483647;" +
        "box-sizing:border-box;padding:8px 10px;border:1px solid #161616;border-radius:5px;" +
        "font:13px/1.35 system-ui,sans-serif;text-align:left;color:white;pointer-events:none;" +
        "overflow-wrap:anywhere;box-shadow:0 2px 8px #0003";
      doc.body.appendChild(banner);
    }
    banner.style.background = warn ? "#912b21" : "#153e39";
    banner.textContent = "Proc & Roll · " + message;
    w.clearTimeout(fade);
    fade = w.setTimeout(() => banner.remove(), warn ? 9500 : 4500);
  }

  // Parse in an inert template. Never render markup from the sheet or from chat.
  function readSheet(html) {
    const box = doc.createElement("template");
    box.innerHTML = html;
    const root = box.content, rows = [], seen = new Set();
    for (const input of root.querySelectorAll('input[name="whichcgi"]')) {
      const id = input.value;
      if (input.type !== "radio" || !/^(0|[1-9]\d*)$/.test(id) ||
          input.id !== "ncgi" + id || seen.has(id)) throw Error("Unexpected proclamation list.");
      seen.add(id);
      const labels = root.querySelectorAll('label[for="ncgi' + id + '"]');
      const small = labels.length === 1 && labels[0].querySelector("small");
      const plain = small && /^none$/i.test(small.textContent.trim());
      const name = plain ? "None" : small && small.querySelector("b")?.textContent.trim();
      if (!name) throw Error("Cannot identify a proclamation.");
      rows.push({ id, plain, name, active: input.hasAttribute("checked") });
    }
    const selected = rows.filter(row => row.active);
    if (selected.length !== 1) throw Error("Cannot confirm the selection. Check the cog on your character sheet.");
    return { rows, current: selected[0] };
  }

  function choices(list) {
    const decorated = list.rows.filter(row => !row.plain);
    return mode === "on" || (mode === "auto" && decorated.length < 2) ? list.rows : decorated;
  }

  function checkSession() {
    if (w.procAndRollActive) throw Error("Mafia rotation is loaded. Run proc off in gCLI and reload chat first.");
    if (!/^[1-9]\d*$/.test(owner) || owner !== player() || !token()) {
      throw Error("Cannot identify this KoL session. Reopen chat and try again.");
    }
  }

  async function loadSheet(target) {
    checkSession();
    const options = { mode: "same-origin", credentials: "same-origin", redirect: "error", cache: "no-store" };
    if (target) {
      options.method = "POST";
      options.body = new URLSearchParams({ action: "namecgi", whichcgi: target.id, pwd: token() });
    }
    const abort = new AbortController();
    const timer = w.setTimeout(() => abort.abort(), 12000);
    let html;
    try {
      const response = await request(sheet, { ...options, signal: abort.signal });
      if (!response.ok) throw Error();
      html = await response.text();
    } catch {
      throw Error(target ? "Switch unconfirmed. Check your sheet before restarting." : "Cannot load your character sheet.");
    } finally { w.clearTimeout(timer); }
    checkSession();
    const result = readSheet(html);
    if (target && result.current.id !== target.id) throw Error("KoL kept " + result.current.name + ". No retry sent.");
    return result;
  }

  function status() {
    const count = catalog ? choices(catalog).length : 0;
    note((enabled ? "ON" : "OFF") + (busy ? " · working" : "") +
      (catalog ? " · " + catalog.current.name + " · " + count + " choices" : "") +
      " · plain " + mode + " · /proc help");
  }
  function stop() {
    enabled = false;
    waiting = 0;
    catalog = null;
    epoch++;
  }
  function failed(error) {
    stop();
    note("OFF · " + error.message, true);
  }
  function needCycle(list) {
    const cycle = choices(list);
    if (cycle.length < 2) throw Error("Need two choices. With one proclamation, try /proc plain on.");
    return cycle;
  }

  // Never retry a write. A failed confirmation clears both the queue and cursor.
  async function drain(manual = false) {
    if (busy) return;
    busy = true;
    const run = epoch;
    try {
      if (manual) catalog = await loadSheet();
      while (run === epoch && (manual || (enabled && waiting))) {
        if (!manual) waiting--;
        const list = needCycle(catalog);
        const next = list[(list.findIndex(row => row.active) + 1) % list.length];
        const pause = 650 - (Date.now() - lastPost);
        if (pause > 0) await new Promise(resolve => w.setTimeout(resolve, pause));
        if (run !== epoch) break;
        lastPost = Date.now();
        const result = await loadSheet(next);
        if (run !== epoch) break;
        catalog = result;
        if (manual) note("Selected " + result.current.name + " · rotation " + (enabled ? "on" : "off"));
        manual = false;
      }
    } catch (error) {
      if (run === epoch) failed(error);
    } finally { busy = false; }
  }

  function queueTurn() {
    if (!enabled) return;
    if (waiting >= 10) return failed(Error("Too many queued lines. Use /proc on to resync."));
    waiting++;
    void drain();
  }

  async function command(arg) {
    if (arg === "toggle" || !arg) arg = enabled ? "off" : "on";
    if (arg === "off") {
      stop();
      return note("OFF · queue cleared" + (busy ? " · a request already sent may finish" : ""));
    }
    if (arg === "status") return status();
    if (arg === "help") return note("/proc on or off · /proc next · /proc status · /proc plain on, off or auto");
    if (busy) return note("A request is in progress. Try again in a moment.");
    if (/^plain (on|off|auto)$/.test(arg)) {
      mode = arg.split(" ")[1];
      if (enabled && choices(catalog).length < 2) return failed(Error("Too few choices. Try /proc plain auto."));
      return status();
    }
    if (!["on", "next"].includes(arg)) return note("Unknown command. Type /proc help.");
    if (enabled && owner !== player()) return failed(Error("Player changed. Reopen chat."));
    owner = player();
    if (arg === "next") return drain(true);
    stop();
    busy = true;
    const run = epoch;
    note("Reading your proclamation list…");
    try {
      const result = await loadSheet();
      if (run !== epoch) return;
      needCycle(result);
      catalog = result;
      enabled = true;
      busy = false;
      status();
    } catch (error) {
      if (run === epoch) failed(error);
    } finally { busy = false; }
  }

  function localCommand(event) {
    const input = graf();
    if (!input || event.isComposing) return;
    if (event.type === "keydown" && (event.key !== "Enter" || event.target !== input)) return;
    if (event.type === "submit" && event.target !== input.form) return;
    if (event.type === "click") {
      const button = event.target.closest?.('input[type="submit"],input[type="button"],button');
      if (!button || !input.form || button.form !== input.form) return;
    }
    const match = /^\/proc(?:\s+([\s\S]*))?$/i.exec(input.value.trim());
    if (!match) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    input.value = "";
    input.focus();
    void command((match[1] || "").toLowerCase().replace(/\s+/g, " "));
  }

  // Only consider a confirmed sender. Display text and outgoing messages are not needed.
  function classic(html) {
    for (const line of html.split(/<br\s*\/?>/i)) {
      const link = /<a\b([^>]*)>/i.exec(line);
      if (!link) continue;
      const before = line.slice(0, link.index);
      const label = before.replace(/<\/?(?:b|i|font|span)\b[^>]*>/gi, "").trim();
      const id = /\shref\s*=\s*["']?\/?showplayer\.php\?who=(\d+)(?=["'\s&]|$)/i.exec(link[1]);
      if (/^\[[a-z][\w-]*\]$/i.test(label) && /<b\b/i.test(before) && id?.[1] === owner) queueTurn();
    }
  }

  function chatURL(raw) {
    if (!raw) return;
    const url = new URL(raw, w.location.href);
    if (url.origin === here.origin && /^\/(submitnewchat|newchatmessages)\.php$/.test(url.pathname)) return url;
  }

  function observe(url, data, run) {
    const submit = url.pathname === "/submitnewchat.php";
    const history = !submit && (!sawChat || url.searchParams.get("lasttime") === "0");
    sawChat = true;
    if (typeof data === "string") {
      if (!data.trimStart().startsWith("{")) {
        if (enabled && run === epoch && submit && w.location.pathname === "/lchat.php") classic(data);
        return;
      }
      data = JSON.parse(data);
    }
    if (!Array.isArray(data?.msgs)) return;
    const items = data.msgs.filter(m => m?.type === "public" && /^[1-9]\d{0,19}$/.test(m.mid) &&
      /^\/?[a-z][\w-]*$/i.test(m.channel || "") && /^[01]$/.test(m.format ?? 0) &&
      String(m.who?.id) === player()).sort((a, b) => BigInt(a.mid) < BigInt(b.mid) ? -1 : 1);
    for (const line of items) {
      const id = BigInt(line.mid);
      if (id <= lastId) continue;
      lastId = id;
      if (enabled && run === epoch && !history && !Number(line.notnew)) queueTurn();
    }
  }

  // Observe KoL's existing responses. No extra polls, no chat sends and no message log.
  const nativeSend = w.XMLHttpRequest.prototype.send;
  w.XMLHttpRequest.prototype.send = function (...args) {
    const run = enabled ? epoch : -1;
    this.addEventListener("loadend", () => {
      try {
        const url = chatURL(this.responseURL);
        if (url && this.status === 200) observe(url, this.response, run);
      } catch { /* Leave malformed chat responses alone. */ }
    }, { once: true });
    return nativeSend.apply(this, args);
  };
  w.fetch = function (...args) {
    const pending = request(...args);
    const run = enabled ? epoch : -1;
    pending.then(response => {
      const url = chatURL(response.url);
      if (url && response.ok) return response.clone().text().then(body => observe(url, body, run));
    }).catch(() => {});
    return pending;
  };
  for (const type of ["keydown", "submit", "click"]) w.addEventListener(type, localCommand, true);
  doc[key] = command;
  if (bookmark) void command("on");
  else note("Ready · type /proc on to start");
})(false);
