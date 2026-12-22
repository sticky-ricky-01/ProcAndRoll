// Exercise the installed relay script with synthetic browser responses.
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const source = readFileSync(join(__dirname, "../relay/proc_public_chat.js"), "utf8");
const submit = "/submitnewchat.php";
const poll = "/newchatmessages.php?lasttime=8";
const skip = "clan hobopolis slimetube dread hauntedhouse talkie";
const tick = () => new Promise(resolve => setImmediate(resolve));
function message(mid, channel, fields = {}) {
  return { type: "public", format: "0", who: { id: "123" }, mid, channel, msg: "example", ...fields };
}

function browser(chat = "mchat", onPost = () => {}) {
  const location = new URL("http://localhost/" + chat + ".php");
  const posts = [];
  class XHR extends EventTarget {
    send() {
      this.dispatchEvent(new Event("loadend"));
    }
  }
  const window = {
    fetch(url, options) {
      if (url === "/proc_public.ash") {
        posts.push(Object.fromEntries(options.body));
        return Promise.resolve(onPost());
      }
      return Promise.resolve(options.reply);
    },
  };
  const currentScript = { dataset: { player: "123", pwd: "fixture", skip }, remove() {} };
  vm.runInNewContext(source, {
    window, location, document: { currentScript }, XMLHttpRequest: XHR, URL, URLSearchParams,
  });
  async function xhr(path, response, status = 200) {
    const req = Object.assign(new XHR(), {
      responseURL: new URL(path, location).href, response, status,
    });
    req.send();
    await tick();
  }
  async function fetchReply(path, data) {
    const reply = { url: new URL(path, location).href, ok: true,
      clone: () => ({ text: async () => JSON.stringify(data) }) };
    assert.equal(await window.fetch(path, { reply }), reply);
    await tick();
  }
  return { posts, xhr, fetchReply };
}

test("tabbed sends, batched replies, actions and duplicate polls", async () => {
  const { posts, xhr, fetchReply } = browser();
  const first = message("9", "games");
  await xhr(submit, JSON.stringify({ msgs: [first] }));
  await fetchReply(poll, { msgs: [first, message(10, "/Radio", { format: 1 })] });
  const batch = [message(12, "trade"), message(11, "newbie")];
  await xhr(submit, { msgs: batch });
  assert.deepEqual(batch.map(line => line.mid), [12, 11]);
  assert.deepEqual(posts, ["games", "radio", "newbie", "trade"].map((channel, i) =>
    ({ player: "123", pwd: "fixture", channel, mid: String(9 + i) })));
});

test("ignore history, then recognize a delayed echo via fetch", async () => {
  const { posts, xhr, fetchReply } = browser();
  const history = message(10, "games");
  await fetchReply("/newchatmessages.php?lasttime=0", { msgs: [history] });
  await xhr(submit, { msgs: [] });
  await fetchReply(poll, { msgs: [history, message(11, "radio")] });
  assert.deepEqual(posts.map(p => p.mid), ["11"]);
});

test("ignore chatbot channels, other senders, PMs, events, commands and bad responses", async () => {
  const { posts, xhr, fetchReply } = browser();
  const data = { msgs: [
    ...skip.split(" ").map((channel, i) => message(i + 1, channel)),
    message(10, "games", { who: { id: "999", name: "Testwright" } }),
    message(11, "games", { type: "private" }), message(12, "games", { type: "event" }),
    message(13, "games", { format: "99" }), message(14, "games", { notnew: 1 }),
    message("pm15", "trade"), message(16, ""), message(17, "CLAN"),
  ] };
  await fetchReply(submit, data);
  await xhr(submit, "{");
  await xhr(submit, { output: "command output", channel: "trade" });
  await xhr(submit, { msgs: [message(18, "radio")] }, 500);
  await xhr("/elsewhere.php", { msgs: [message(19, "radio")] });
  await fetchReply("https://example.invalid" + submit, { msgs: [message(20, "games")] });
  assert.deepEqual(posts, []);
});

test("classic uses confirmed sender links only on submission", async () => {
  const { posts, xhr } = browser("lchat");
  const link = '<a target=mainpane href="showplayer.php?who=123"><font color=black>Example</font></a>';
  const receipt = "<font color=green>[games]</font> <b>" + link + ":</b> example<br>";
  await xhr(submit, receipt);
  await xhr(poll, receipt);
  await xhr(submit, receipt.replace("games", "clan"));
  await xhr(submit, receipt.replace("123", "456") + link);
  await xhr(submit, "<b>private to " + link + "</b>");
  await xhr(submit, "<b>" + link + "</b> unlabelled");
  await xhr(submit, "<font color=green>[trade]</font> <i><b>" + link + "</b> waves</i>");
  assert.deepEqual(posts.map(p => p.channel), ["games", "trade"]);
});

test("queue consecutive switches, recover after a failed request without retrying", async () => {
  let reject;
  const { posts, xhr } = browser("mchat", () => {
    if (!reject) return new Promise((_, fail) => { reject = fail; });
  });
  await xhr(submit, { msgs: [message(10, "games"), message(11, "games")] });
  assert.deepEqual(posts.map(p => p.mid), ["10"]);
  reject(new Error("offline"));
  await tick();
  await xhr(poll, { msgs: [message(10, "games")] });
  assert.deepEqual(posts.map(p => p.mid), ["10", "11"]);
});
