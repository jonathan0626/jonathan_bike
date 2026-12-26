"use strict";

const byId = id => document.getElementById(id);
const paint = byId("paint");
const ride = byId("ride");
const picker = byId("picker");
const custom = byId("custom");
const notice = byId("notice");
const presets = [
  ["冰川藍", "#9cd5e4"], ["珍珠白", "#ecedeb"], ["石墨灰", "#424b58"],
  ["珊瑚橘", "#f88151"], ["酒紅", "#ac3645"], ["松綠", "#339c83"],
];
let selection;
let latestConfirmation;
let lastPaint = presets[0][1];

async function post(name, body) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);
  try {
    const response = await fetch(`https://${GetParentResourceName()}/${name}`, {
      method: "POST", signal: controller.signal,
      headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
    });
    if (!response.ok || !(await response.json()).ok) throw Error("NUI request failed");
  } finally {
    clearTimeout(timer);
  }
}

const chips = presets.map(([name, color]) => {
  const button = document.createElement("button");
  button.type = "button";
  button.title = name;
  button.setAttribute("aria-label", name);
  button.style.setProperty("--chip", color);
  button.onclick = () => showPaint(color);
  byId("palette").append(button);
  return button;
});

function showPaint(color, syncText = true) {
  notice.hidden = true;
  const valid = /^#?[0-9a-f]{6}$/i.test(color);
  const hex = "#" + color.slice(-6).toLowerCase();
  custom.setCustomValidity(valid ? "" : "請輸入六位十六進位色碼。");
  byId("confirm").disabled = !valid || !!selection?.pending;
  chips.forEach((chip, i) => chip.setAttribute("aria-pressed", String(valid && hex === presets[i][1])));
  if (!valid) return;
  picker.value = hex;
  paint.style.setProperty("--tone", hex);
  if (syncText) custom.value = hex.toUpperCase();
}

function closePicker() {
  selection = undefined;
  paint.hidden = true;
}

function setPending(pending) {
  selection.pending = pending;
  for (const control of [custom, picker, ...chips, byId("cancel")]) control.disabled = pending;
  byId("confirm").disabled = pending || !custom.checkValidity();
}

async function submit(cancel) {
  const current = selection;
  if (!current || current.pending || (!cancel && !custom.checkValidity())) return;
  const { session } = current;
  const hex = picker.value;
  const [r, g, b] = hex.slice(1).match(/../g).map(s => parseInt(s, 16));
  setPending(true);
  if (!cancel) latestConfirmation = current;
  try {
    await post(cancel ? "closeUI" : "colorSelected", cancel ? { session } : { session, r, g, b });
    if (!cancel && latestConfirmation === current) lastPaint = hex;
    if (selection === current) closePicker();
  } catch {
    if (selection !== current) return;
    setPending(false);
    notice.textContent = "載具沒有回應，請重試或按 Esc 取消。";
    notice.hidden = false;
  }
}

custom.oninput = () => showPaint(custom.value, false);
picker.oninput = () => showPaint(picker.value);
byId("cancel").onclick = () => submit(true);
paint.onsubmit = event => { event.preventDefault(); submit(false); };
document.addEventListener("keydown", event => {
  if (selection && event.key === "Escape" && !event.repeat && !event.isComposing) {
    event.preventDefault();
    submit(true);
  }
});

function displayWear(value, max) {
  if (!Number.isFinite(value) || !Number.isFinite(max) || max <= 0) return;
  const percent = Math.min(100, Math.max(0, Math.ceil(value * 100 / max)));
  ride.dataset.state = percent <= 30 ? "critical" : percent <= 60 ? "low" : "normal";
  byId("status").textContent = percent === 0 ? "已損壞" : percent <= 30 ? "即將損壞" : percent <= 60 ? "已有磨損" : "良好";
  byId("reading").textContent = percent + "%";
  byId("progress").setAttribute("aria-valuenow", String(percent));
  byId("fill").style.width = percent + "%";
  byId("arc").style.strokeDashoffset = 100 - percent;
}

window.addEventListener("message", ({ data }) => {
  switch (data?.action) {
    case "openColorUI":
      // A ready acknowledgement can replay the current session during input or submission.
      if (data.session == null || data.session === selection?.session) return;
      selection = { session: data.session };
      byId("model").textContent = data.label || "隨身載具";
      setPending(false);
      showPaint(lastPaint);
      paint.hidden = false;
      byId("confirm").focus();
      break;
    case "closeColorUI": closePicker(); break;
    case "showHealthUI":
      closePicker();
      byId("vehicle").textContent = data.label || "隨身載具";
      displayWear(1, 1);
      ride.hidden = false;
      break;
    case "updateHealth": displayWear(data.value, data.max); break;
    case "hideHealthUI": ride.hidden = true; break;
  }
});

// A web view can start before the client has bound the ready callback.
// Only retry the read, and stop as soon as Lua delivers a live screen.
function ready(retries = 3) {
  if (selection || !ride.hidden) return;
  post("ready", {}).catch(() => {
    if (retries) setTimeout(() => ready(retries - 1), 500);
  });
}
if (typeof GetParentResourceName === "function") ready();
