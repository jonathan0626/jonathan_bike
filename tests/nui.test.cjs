const test = require("node:test");
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const { runInNewContext } = require("node:vm");

const html = readFileSync(join(__dirname, "../html/index.html"), "utf8");
const script = readFileSync(join(__dirname, "../html/script.js"), "utf8");
const flush = () => new Promise(resolve => setImmediate(resolve));

async function fixture(readyOk = true) {
  const nodes = {}, events = {}, calls = [], timers = new Set();
  const listen = (name, fn) => { events[name] = fn; };
  const document = { addEventListener: listen, getElementById: id => nodes[id], createElement: element };
  function element(tag = "") {
    return {
      hidden: /\bhidden\b/.test(tag), value: tag.match(/value="([^"]*)"/)?.[1] || "",
      dataset: {}, attributes: {}, children: [],
      style: { setProperty(name, value) { this[name] = value; } },
      focus() { document.activeElement = this; },
      append(child) { this.children.push(child); },
      setAttribute(key, value) { this.attributes[key] = String(value); },
      setCustomValidity(message) { this.error = message; },
      checkValidity() { return !this.error; },
    };
  }
  for (const [tag, id] of html.matchAll(/<[^>]*\bid="([^"]+)"[^>]*>/g)) nodes[id] = element(tag);

  // Resolve callbacks in test-controlled order, even after another picker opens.
  function fetch(url, { body, method, signal }) {
    return new Promise((resolve, reject) => {
      const reply = (ok = true) => resolve({ ok: true, json: async () => ({ ok }) });
      signal.addEventListener("abort", () => reject(new Error("aborted")), { once: true });
      calls.push({ url, method, body: JSON.parse(body), reply });
    });
  }
  runInNewContext(script, {
    document, window: { addEventListener: listen }, fetch, AbortController,
    GetParentResourceName: () => "test_resource",
    setTimeout(fn) { timers.add(fn); return fn; },
    clearTimeout(fn) { timers.delete(fn); },
  });
  const ready = calls.shift();
  assert.equal(ready.url, "https://test_resource/ready");
  assert.equal(ready.method, "POST");
  assert.deepEqual(ready.body, {});
  ready.reply(readyOk);
  await flush();
  assert.equal(timers.size, readyOk ? 0 : 1);

  const send = (action, data = {}) => events.message({ data: { action, ...data } });
  return {
    nodes, calls, document, timers, send,
    open: session => send("openColorUI", { session, label: "隨身重機" }),
    color(value) { nodes.custom.value = value; nodes.custom.oninput(); },
    confirm() {
      let prevented = false;
      nodes.paint.onsubmit({ preventDefault() { prevented = true; } });
      assert.ok(prevented);
    },
    escape(extra = {}) {
      let prevented = false;
      events.keydown({ key: "Escape", ...extra, preventDefault() { prevented = true; } });
      return prevented;
    },
  };
}

test("startup retries only the ready handshake and stops after a live view", async () => {
  const { timers, calls, open, color, nodes, escape } = await fixture(false);
  function fire() {
    const [fn] = timers;
    timers.delete(fn);
    fn();
  }
  fire();
  assert.equal(calls[0].url, "https://test_resource/ready");
  calls[0].reply(false);
  await flush();
  open(12);
  color("#abcdef");
  fire();
  assert.equal(escape({ repeat: true }), false);
  assert.equal(escape({ isComposing: true }), false);
  assert.equal(calls.length, 1);
  assert.equal(nodes.custom.value, "#abcdef");
  assert.equal(timers.size, 0);
});

test("picker restores focus and synchronizes presets, color input and custom hex", async () => {
  const { nodes, document, open } = await fixture();
  open(undefined);
  assert.ok(nodes.paint.hidden && nodes.ride.hidden);
  open(1);
  assert.equal(nodes.paint.hidden, false);
  assert.equal(document.activeElement, nodes.confirm);
  assert.equal(nodes.model.textContent, "隨身重機");
  const chips = nodes.palette.children;
  assert.equal(chips.length, 6);
  chips[2].onclick();
  assert.equal(nodes.picker.value, chips[2].style["--chip"]);
  assert.equal(nodes.custom.value, nodes.picker.value.toUpperCase());
  assert.deepEqual(chips.filter(c => c.attributes["aria-pressed"] === "true"), [chips[2]]);
  nodes.picker.value = "#ff7f10";
  nodes.picker.oninput();
  assert.equal(nodes.custom.value, "#FF7F10");
  assert.equal(nodes.paint.style["--tone"], "#ff7f10");
});

test("ready replay keeps the paint draft and cannot resubmit the same session", async () => {
  const { calls, nodes, open, color, confirm, escape } = await fixture();
  open(10);
  color("#62abf0");
  open(10); // The Lua ready callback can repeat the original open message.
  assert.equal(nodes.custom.value, "#62abf0");
  confirm();
  open(10);
  confirm();
  escape();
  assert.equal(calls.length, 1);
  assert.deepEqual(calls[0].body, { session: 10, r: 98, g: 171, b: 240 });
  calls[0].reply();
  await flush();
  assert.ok(nodes.paint.hidden);
});

test("paint controls wait for an acknowledgement and recover on failure or replacement", async () => {
  const { calls, nodes, open, color, confirm, send } = await fixture();
  const controls = [nodes.custom, nodes.picker, ...nodes.palette.children];
  open(11);
  color("123abc");
  confirm();
  assert.ok(controls.every(control => control.disabled));
  calls[0].reply(false);
  await flush();
  assert.ok(controls.every(control => !control.disabled));
  assert.equal(nodes.custom.value, "123abc");
  color("fedcba");
  confirm();
  assert.deepEqual(calls[1].body, { session: 11, r: 254, g: 220, b: 186 });
  send("closeColorUI");
  open(12);
  assert.ok(controls.every(control => !control.disabled));
  calls[1].reply();
  await flush();
  assert.ok(!nodes.paint.hidden && !nodes.confirm.disabled);
});

test("invalid hex never posts and a pending confirmation sends one RGB request", async () => {
  const { calls, nodes, open, confirm, color, escape } = await fixture();
  open(13);
  for (const invalid of ["", "abc", "#12345", "zz22cc", "#0011223"]) {
    color(invalid);
    assert.ok(nodes.confirm.disabled);
    confirm();
  }
  assert.equal(calls.length, 0);
  color("0080fF");
  assert.equal(nodes.confirm.disabled, false);
  confirm();
  confirm();
  escape();
  assert.ok(nodes.confirm.disabled && nodes.cancel.disabled);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, "https://test_resource/colorSelected");
  assert.equal(calls[0].method, "POST");
  assert.deepEqual(calls[0].body, { session: 13, r: 0, g: 128, b: 255 });
  calls[0].reply();
  await flush();
  assert.ok(nodes.paint.hidden);
});

test("Escape cancels invalid input once and does not interrupt gameplay when closed", async () => {
  const { calls, nodes, open, color, escape } = await fixture();
  assert.equal(escape(), false);
  open(2);
  color("oops");
  assert.equal(escape(), true);
  nodes.cancel.onclick();
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, "https://test_resource/closeUI");
  assert.deepEqual(calls[0].body, { session: 2 });
  calls[0].reply();
  await flush();
  assert.ok(nodes.paint.hidden);
  assert.equal(escape(), false);
});

test("a timed-out confirmation permits retry and a stale failure cannot disturb another picker", async () => {
  const { calls, nodes, timers, open, confirm, send } = await fixture();
  open(8);
  confirm();
  for (const expire of timers) expire();
  await flush();
  assert.ok(!nodes.notice.hidden && !nodes.confirm.disabled && !nodes.cancel.disabled);
  confirm();
  send("closeColorUI");
  open(9);
  calls[1].reply(false);
  await flush();
  assert.ok(!nodes.paint.hidden && nodes.notice.hidden && !nodes.confirm.disabled);
  assert.equal(timers.size, 0);
});

test("out-of-order success cannot replace the more recent confirmed paint", async () => {
  const { calls, nodes, open, color, confirm, send } = await fixture();
  for (const [session, hex] of [[21, "#00ffaa"], [22, "#337755"]]) {
    open(session);
    color(hex);
    confirm();
    send("closeColorUI"); // Lua can drop focus before fetch resolves.
  }
  calls[1].reply();
  await flush();
  open(23);
  calls[0].reply();
  await flush();
  assert.equal(nodes.paint.hidden, false);
  send("closeColorUI");
  open(24);
  assert.equal(nodes.picker.value, "#337755");
});

test("durability stays in bounds with consistent bar, dial, severity and accessible reading", async () => {
  const { nodes, send, open } = await fixture();
  open(26);
  send("showHealthUI", { label: "隨身公路車" });
  assert.ok(nodes.paint.hidden && !nodes.ride.hidden);
  assert.equal(nodes.vehicle.textContent, "隨身公路車");
  assert.equal(nodes.reading.textContent, "100%");
  for (const [value, percent, severity] of [
    [1300, 100, "normal"], [721, 61, "normal"], [720, 60, "low"], [361, 31, "low"],
    [360, 30, "critical"], [1, 1, "critical"], [0, 0, "critical"], [-1, 0, "critical"],
  ]) {
    send("updateHealth", { value, max: 1200 });
    assert.equal(nodes.ride.dataset.state, severity);
    assert.equal(nodes.reading.textContent, percent + "%");
    assert.equal(nodes.progress.attributes["aria-valuenow"], String(percent));
    assert.equal(nodes.fill.style.width, percent + "%");
    assert.equal(nodes.arc.style.strokeDashoffset, 100 - percent);
  }
  for (const [value, max] of [[NaN, 100], [Infinity, 100], [1, 0], [1, -1], [1, NaN], ["99", 100]]) {
    send("updateHealth", { value, max });
    assert.equal(nodes.reading.textContent, "0%");
  }
  send("hideHealthUI");
  assert.ok(nodes.ride.hidden);
});
