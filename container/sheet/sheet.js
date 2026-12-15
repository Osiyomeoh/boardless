// boardless run sheet: runs one C file on QNX 8.0 through boardless-sheet and draws where the time went.
// Everything from the server or the program goes into the page as text (textContent), never as HTML.
"use strict";
(() => {
  const $ = (id) => document.getElementById(id);
  const SVG = "http://www.w3.org/2000/svg";

  // The session key arrives in the address's #fragment, which the browser never sends to a server. Keep it for
  // this tab and take it out of the address bar, so it isn't on screen in a screenshot or a recording.
  let key = "";
  try {
    key = location.hash.slice(1) || sessionStorage.getItem("boardless-key") || "";
    if (location.hash) sessionStorage.setItem("boardless-key", key);
  } catch (e) {
    key = location.hash.slice(1);
  }
  if (location.hash) history.replaceState(null, "", location.pathname);

  const LANES = [
    { id: "build", name: "qcc", sub: "build for QNX" },
    { id: "image", name: "mkqnximage", sub: "fresh disk image" },
    { id: "boot", name: "QEMU", sub: "boot QNX, run it" },
  ];
  const MAX_LINES = 4000;
  const runs = [];
  let shown = null; // the run the figure shows
  let live = null; // the run going now
  let timer = 0;
  const argsFor = new Map();

  const secs = (s) => `${s.toFixed(1)} s`;
  const base = (p) => p.split("/").pop().replace(/\.c$/, "");

  function headers(json) {
    const h = { "X-Boardless-Token": key };
    if (json) h["Content-Type"] = "application/json";
    return h;
  }
  async function getJSON(path) {
    const r = await fetch(path, { headers: headers(false), cache: "no-store" });
    const body = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(body.error || `the run sheet answered ${r.status}`);
    return body;
  }
  function notice(text) {
    $("notice").textContent = text;
    $("notice").hidden = !text;
  }
  function status(text, fault) {
    $("status").textContent = text;
    $("status").classList.toggle("fault", !!fault);
  }
  function el(ns, tag, attrs, text) {
    const e = ns ? document.createElementNS(ns, tag) : document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) e.setAttribute(k, v);
    if (text != null) e.textContent = text;
    return e;
  }

  // ---------- start up

  async function init() {
    $("today").textContent = new Date().toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
    $("controls").addEventListener("submit", start);
    $("stop").addEventListener("click", stop);
    $("explain").addEventListener("click", explain);
    $("file").addEventListener("change", pick);
    new ResizeObserver(() => draw()).observe($("timing"));
    draw();
    renderConsole();
    if (!key) {
      notice("Open the address that `boardless sheet` printed in your terminal. It carries a key for this session.");
      setRunning(false, true);
      return;
    }
    try {
      const [files, st] = await Promise.all([getJSON("/api/files"), getJSON("/api/status")]);
      $("folder").textContent = files.dir;
      const q = /version (\S+)/.exec(st.qemu || "");
      const parts = ["QNX SDP 8.0", `x86_64 target in QEMU${q ? " " + q[1] : ""}`, "qcc -Vgcc_ntox86_64"];
      $("setup").replaceChildren(...parts.flatMap((t, i) => [i ? " · " : "", el(null, "span", { class: "nb" }, t)]));
      if (!st.sdp) notice("SDP 8.0 isn't installed yet. In a terminal, run: boardless setup <installer.run>");
      const sel = $("file");
      for (const f of files.files) sel.append(el(null, "option", { value: f }, f));
      if (!files.files.length) {
        notice("No .c files in this folder. Start boardless sheet from a folder that has C programs in it.");
        setRunning(false, true);
        return;
      }
      const hello = files.files.find((f) => f.endsWith("hello.c"));
      sel.value = hello || files.files[0];
      sel.dataset.was = sel.value;
      showSource(sel.value);
    } catch (e) {
      notice(e.message);
      setRunning(false, true);
    }
  }

  function pick() {
    const sel = $("file");
    argsFor.set(sel.dataset.was, $("args").value);
    $("args").value = argsFor.get(sel.value) || "";
    sel.dataset.was = sel.value;
    showSource(sel.value);
  }

  async function showSource(path) {
    $("listing-name").textContent = path;
    const ol = $("source");
    try {
      const { text } = await getJSON(`/api/source?path=${encodeURIComponent(path)}`);
      const frag = document.createDocumentFragment();
      for (const line of text.replace(/\n$/, "").split("\n")) frag.append(el(null, "li", {}, line));
      ol.replaceChildren(frag);
    } catch (e) {
      ol.replaceChildren(el(null, "li", {}, e.message));
    }
  }

  function setRunning(on, dead) {
    $("run").disabled = on || !!dead;
    $("file").disabled = on || !!dead;
    $("stop").hidden = !on;
  }

  // ---------- a run

  async function start(ev) {
    ev.preventDefault();
    if (live) return;
    const file = $("file").value;
    const args = $("args").value;
    const timeout = Number($("timeout").value);
    if (!Number.isInteger(timeout) || timeout < 10 || timeout > 3600) {
      status("Timeout: a whole number of seconds from 10 to 3600.", true);
      return;
    }
    const r = {
      n: runs.length + 1, file, args, started: new Date(), t0: performance.now(), t: 0,
      phases: {}, first: null, lines: [], notes: [], code: null, ended: false, stopped: false, fault: "",
    };
    runs.push(r);
    live = shown = r;
    setRunning(true);
    showSource(file);
    status(`Starting run ${r.n}: ${file}`);
    renderAll();
    clearInterval(timer);
    timer = setInterval(() => {
      if (live) {
        live.t = Math.max(live.t, (performance.now() - live.t0) / 1000);
        draw();
      }
    }, 200);

    let resp;
    try {
      resp = await fetch("/api/run", { method: "POST", headers: headers(true), body: JSON.stringify({ file, args, timeout }) });
    } catch (e) {
      return finish(r, "Can't reach the run sheet. Is `boardless sheet` still running in your terminal?");
    }
    if (!resp.ok) {
      const body = await resp.json().catch(() => ({}));
      return finish(r, body.error || `the run sheet answered ${resp.status}`);
    }
    const reader = resp.body.getReader();
    const dec = new TextDecoder();
    let buf = "";
    try {
      for (;;) {
        const { value, done } = await reader.read();
        if (done) break;
        buf += dec.decode(value, { stream: true });
        let i;
        while ((i = buf.indexOf("\n")) >= 0) {
          const line = buf.slice(0, i);
          buf = buf.slice(i + 1);
          if (line) handle(r, JSON.parse(line));
        }
      }
    } catch (e) {
      /* the connection dropped; reported below */
    }
    if (!r.ended) finish(r, "The run sheet stopped answering before the run ended. Is `boardless sheet` still running?");
  }

  async function stop() {
    status("Stopping: ending qcc, mkqnximage or QEMU, whichever is running.");
    try {
      await fetch("/api/stop", { method: "POST", headers: headers(false) });
    } catch (e) {
      status("Can't reach the run sheet to stop the run.", true);
    }
  }

  function handle(r, e) {
    if (e.t != null) r.t = Math.max(r.t, e.t);
    const name = base(r.file);
    if (e.type === "note") {
      r.notes.push(e.text);
    } else if (e.type === "phase") {
      const p = (r.phases[e.phase] ||= {});
      if (e.state === "start") {
        p.start = e.t;
        if (e.cmd) addLine(r, "cmd", e.cmd);
      } else {
        if (p.start == null) p.start = e.t;
        p.end = e.t;
        p.state = e.state;
        if (e.secs != null) p.secs = e.secs;
        if (e.code != null) r.code = e.code;
      }
      const say = {
        "build start": `qcc is building ${r.file} for QNX 8.0 x86_64.`,
        "image start": `Built in ${secs(r.phases.build?.secs ?? 0)}. mkqnximage is making a fresh QNX disk image.`,
        "image done": `Disk image ready in ${secs(p.secs ?? 0)}.`,
        "boot start": `QEMU is booting QNX 8.0 to run ${name}. In software emulation that takes about 20 s on an M1.`,
      }[`${e.phase} ${e.state}`];
      if (say) status(say);
      describe(r);
    } else if (e.type === "line") {
      if (e.first) r.first = e.t;
      addLine(r, e.stream, e.text);
    } else if (e.type === "end") {
      r.code = e.code;
      r.stopped = e.stopped;
      r.t = e.t;
      finish(r);
    }
  }

  function finish(r, fault) {
    r.ended = true;
    if (fault) r.fault = fault;
    if (live === r) {
      live = null;
      clearInterval(timer);
      r.t = Math.max(r.t, (performance.now() - r.t0) / 1000);
    }
    setRunning(false);
    const s = summary(r);
    status(s.text, s.fault);
    describe(r);
    renderAll();
  }

  // What happened, in the page's voice: say what happened, don't judge it.
  function summary(r) {
    const name = base(r.file);
    const b = r.phases;
    if (r.fault) return { text: r.fault, fault: true, exit: "–", why: "" };
    if (r.stopped) return { text: `Stopped after ${secs(r.t)}.`, exit: "–", why: "stopped" };
    if (b.boot?.state === "done") return { text: `${name} exited with ${r.code} after ${secs(r.t)} in all.`, exit: String(r.code), why: "" };
    if (b.boot?.state === "timeout")
      return { text: `No exit after ${b.boot.secs} s: the program was still running, or QNX didn't finish booting. The last console lines are below.`, fault: true, exit: String(r.code ?? 124), why: "no exit before the timeout" };
    if (b.build?.state === "failed") return { text: `qcc couldn't build ${r.file}. Its messages are in the serial console panel.`, fault: true, exit: String(r.code ?? 2), why: "build failed" };
    if (b.image?.state === "failed") return { text: "mkqnximage couldn't make the disk image. Its last lines are in the serial console panel.", fault: true, exit: String(r.code ?? 2), why: "image failed" };
    if (!r.ended) return { text: "", exit: "running", why: "" };
    const last = r.notes[r.notes.length - 1];
    return { text: last || `The run ended with code ${r.code}.`, fault: true, exit: r.code == null ? "–" : String(r.code), why: "from boardless" };
  }

  function describe(r) {
    const parts = LANES.filter((l) => r.phases[l.id]?.secs != null).map((l) => `${l.name} ${secs(r.phases[l.id].secs)}`);
    const s = summary(r);
    $("diagram-desc").textContent = `Run ${r.n}, ${r.file}. ${parts.join(", ") || "Starting"}.${r.ended ? " " + s.text : ""}`;
  }

  // ---------- console

  const TAGS = { qcc: "qcc", mkqnximage: "mkqnximage", console: "console" };
  function lineNode(l) {
    const span = el(null, "span", { class: "ln" });
    if (l.stream === "cmd") span.append(el(null, "span", { class: "cmd" }, `$ ${l.text}`));
    else {
      if (TAGS[l.stream]) span.append(el(null, "span", { class: "tag" }, TAGS[l.stream]));
      span.append(document.createTextNode(l.text));
    }
    return span;
  }
  function addLine(r, stream, text) {
    r.lines.push({ stream, text });
    if (r.lines.length > MAX_LINES) r.lines.shift();
    if (shown !== r) return;
    const pre = $("console");
    const atEnd = pre.scrollHeight - pre.scrollTop - pre.clientHeight < 24;
    pre.querySelector(".empty")?.remove();
    pre.append(lineNode({ stream, text }));
    while (pre.childElementCount > MAX_LINES) pre.firstElementChild.remove();
    if (atEnd) pre.scrollTop = pre.scrollHeight;
  }
  function renderConsole() {
    const pre = $("console");
    const r = shown;
    if (!r || !r.lines.length) {
      pre.replaceChildren(el(null, "span", { class: "empty" }, r ? "Nothing printed yet." : "The program's output on QNX shows here."));
      return;
    }
    const frag = document.createDocumentFragment();
    for (const l of r.lines) frag.append(lineNode(l));
    pre.replaceChildren(frag);
    pre.scrollTop = pre.scrollHeight;
  }

  // ---------- title block and runs table

  function renderTitle() {
    const r = shown;
    const exit = $("tb-exit");
    if (!r) return;
    const s = summary(r);
    exit.textContent = s.exit;
    exit.classList.toggle("pending", !/^-?\d+$/.test(s.exit));
    $("tb-why").textContent = s.why;
    $("tb-prog").textContent = r.file;
    $("tb-args").textContent = r.args.trim() || "none";
    $("tb-total").textContent = r.ended ? secs(r.t) : "running";
    $("tb-when").textContent = r.started.toLocaleTimeString("en-GB");
    $("tb-fig").textContent = String(r.n);
    $("fig-no").textContent = String(r.n);
    $("fig-title").textContent = `Where the time went: ${r.file}${r.args.trim() ? " " + r.args.trim() : ""}`;
  }

  function renderRuns() {
    const tb = $("runs");
    if (!runs.length) return;
    const frag = document.createDocumentFragment();
    for (const r of [...runs].reverse()) {
      const tr = el(null, "tr", r === shown ? { "aria-current": "true" } : {});
      const b = el(null, "button", { type: "button", "aria-label": `Show run ${r.n}` }, String(r.n));
      b.addEventListener("click", () => {
        shown = r;
        renderAll();
      });
      const td0 = el(null, "td");
      td0.append(b);
      tr.append(td0, el(null, "td", {}, r.file), el(null, "td", {}, r.args.trim() || "–"));
      for (const l of LANES) {
        const p = r.phases[l.id];
        tr.append(el(null, "td", { class: "num" }, p?.secs != null ? secs(p.secs) : p?.state === "failed" ? "failed" : "–"));
      }
      tr.append(el(null, "td", { class: "num" }, r.ended ? summary(r).exit : "running"));
      frag.append(tr);
    }
    tb.replaceChildren(frag);
  }

  // ---------- Claude's reading of a run
  // The server keeps only the last run that ended, so only that one can be asked about. Nothing is sent until the
  // button is pressed. The answer goes into the page as text, like everything else.

  function renderExplain() {
    const r = shown;
    const latest = !!r && r === runs[runs.length - 1] && !live;
    const can = latest && r.ended && !r.stopped && !r.fault && r.code != null && r.code !== 0;
    const box = $("explain-box");
    box.hidden = !(can || r?.answer || r?.answerError);
    if (box.hidden) return;
    const ask = can && !r.answer;
    $("explain").hidden = !ask;
    $("explain-hint").hidden = !ask;
    $("explain").disabled = !!r.asking;
    $("explain").textContent = r.asking ? "Claude is reading; QNX checks after" : `Ask Claude about exit ${r.code}`;
    $("explain-hint").textContent = `Sends ${r.file} and this run's console to Claude, then runs the arguments Claude suggests on QNX, up to 3 tries.`;
    $("explain-answer").hidden = !r.answer && !r.answerError;
    $("explain-by").textContent = r.answer ? `${r.answer.by}. The "on QNX" lines are what QNX did; the rest is Claude's reading.` : "";
    answerText($("explain-text"), r.answer ? r.answer.text : r.answerError || "");
    $("explain-text").classList.toggle("fault", !r.answer);
  }

  // boardless's own lines about the checks start like this; boardless-explain marks any line of Claude's that does.
  const QNX_SAID = /^(Checked on QNX|Confirmed on QNX|Not confirmed|Nothing to check on QNX|Nothing checked on QNX|Suggested arguments|Suggested: no arguments)/;

  function answerText(p, text) {
    const frag = document.createDocumentFragment();
    text.split("\n").forEach((line, i) => {
      if (i) frag.append("\n");
      if (!QNX_SAID.test(line)) return frag.append(line);
      const cls = line.startsWith("Confirmed") ? "qnx-said ok" : line.startsWith("Not confirmed") ? "qnx-said no" : "qnx-said";
      frag.append(el(null, "span", { class: cls }, line));
    });
    p.replaceChildren(frag);
  }

  async function explain() {
    const r = shown;
    if (!r || r.asking || live) return;
    r.asking = true;
    r.answerError = "";
    status(`Claude is reading ${r.file} and the console of run ${r.n}. Each check on QNX takes about a minute.`);
    renderExplain();
    try {
      const resp = await fetch("/api/explain", { method: "POST", headers: headers(true), body: "{}" });
      const body = await resp.json().catch(() => ({}));
      if (!resp.ok) throw new Error(body.error || `the run sheet answered ${resp.status}`);
      const by = (body.notes || []).find((n) => n.startsWith("answered by "));
      r.answer = { text: body.text, by: by ? by.replace(/^answered by /, "") : "Claude" };
      status(`Claude's reading of exit ${r.code} is under the console.`);
    } catch (e) {
      r.answerError = e.message;
      status(e.message, true);
    } finally {
      r.asking = false;
      renderExplain();
    }
  }

  function renderAll() {
    renderTitle();
    renderExplain();
    renderConsole();
    renderRuns();
    draw();
  }

  // ---------- the timing diagram

  function niceStep(span, maxTicks) {
    for (const s of [1, 2, 5, 10, 15, 20, 30, 60, 120, 300, 600]) if (span / s <= maxTicks) return s;
    return 600;
  }

  function draw() {
    const svg = $("diagram");
    const W = Math.round(svg.getBoundingClientRect().width) || 600;
    const narrow = W < 560;
    const L = narrow ? 96 : 150;
    const R = narrow ? 52 : 80;
    const top = 22;
    const laneH = narrow ? 54 : 58;
    const dimY = top + LANES.length * laneH + 22; // the total, as a datasheet dimension line
    const H = dimY + 12;
    const r = shown;
    const span = r ? Math.max(20, r.t * 1.06) : 30;
    const step = niceStep(span, narrow ? 4 : 10);
    const tmax = Math.ceil(span / step) * step;
    const x = (t) => L + ((W - L - R) * Math.min(Math.max(t, 0), tmax)) / tmax;

    svg.setAttribute("viewBox", `0 0 ${W} ${H}`);
    svg.setAttribute("height", String(H));
    const g = [];
    for (let t = 0; t <= tmax + 1e-9; t += step) {
      g.push(el(SVG, "line", { class: "grid", x1: x(t), x2: x(t), y1: top - 4, y2: dimY - 10 }));
      g.push(el(SVG, "text", { class: "ruler-text", x: x(t), y: top - 9, "text-anchor": t === 0 ? "start" : "middle" }, t + step > tmax ? `${t} s` : String(t)));
    }
    LANES.forEach((lane, i) => {
      const baseY = top + (i + 1) * laneH - 14;
      const highY = baseY - (narrow ? 22 : 26);
      g.push(el(SVG, "text", { class: "lane-name", x: 0, y: highY + 10 }, lane.name));
      g.push(el(SVG, "text", { class: "lane-sub", x: 0, y: highY + 25 }, lane.sub));
      const p = r && r.phases[lane.id];
      if (!p || p.start == null) {
        g.push(el(SVG, "path", { class: "idle", d: `M${L} ${baseY}H${W - R}` }));
        return;
      }
      const going = !p.state && !r.ended;
      const end = p.end != null ? p.end : r.t;
      const xs = x(p.start);
      const xe = Math.max(x(end), xs + 1);
      const fault = p.state === "failed" || p.state === "timeout";
      g.push(el(SVG, "rect", { class: `high${fault ? " fault" : ""}`, x: xs, y: highY, width: xe - xs, height: baseY - highY }));
      const d = going ? `M${L} ${baseY}H${xs}V${highY}H${xe}` : `M${L} ${baseY}H${xs}V${highY}H${xe}V${baseY}H${W - R}`;
      g.push(el(SVG, "path", { class: `trace${fault ? " fault" : ""}`, d }));
      let label = p.secs != null ? secs(p.secs) : going ? secs(Math.max(0, r.t - p.start)) : "";
      if (p.state === "failed") label = "failed";
      if (p.state === "timeout") label = `no exit in ${p.secs} s`;
      if (!p.state && r.stopped) label = "stopped";
      if (label) {
        const wide = xe - xs > label.length * 7.5 + 8;
        g.push(el(SVG, "text", { class: `secs${fault ? " fault-text" : ""}`, x: wide ? (xs + xe) / 2 : xe + 5, y: highY - 6, "text-anchor": wide ? "middle" : "start" }, label));
      }
      if (lane.id === "boot") {
        if (r.first != null && r.first >= p.start) {
          const xf = x(r.first);
          g.push(el(SVG, "line", { class: "mark-line", x1: xf, x2: xf, y1: highY, y2: baseY + 6 }));
          g.push(el(SVG, "text", { class: "mark", x: xf, y: baseY + 18, "text-anchor": "middle" }, narrow ? "1st output" : `first output at ${secs(r.first)}`));
        }
        if (p.state === "done") g.push(el(SVG, "text", { class: "exit-mark", x: xe + 6, y: baseY - 4 }, `exit ${r.code}`));
      }
    });
    if (r && r.t > 0) {
      const x0 = x(0);
      const x1 = Math.max(x(r.t), x0 + 14);
      g.push(el(SVG, "path", { class: "dim", d: `M${x0} ${dimY - 5}V${dimY + 5}M${x1} ${dimY - 5}V${dimY + 5}M${x0} ${dimY}H${x1}` }));
      g.push(el(SVG, "path", { class: "dim-head", d: `M${x0} ${dimY}l7 -3v6zM${x1} ${dimY}l-7 -3v6z` }));
      g.push(el(SVG, "text", { class: "dim-text", x: x1 + 6, y: dimY + 4 }, `${r.ended ? "total" : "so far"} ${secs(r.t)}`));
    }
    svg.replaceChildren(...g);
  }

  init();
})();
