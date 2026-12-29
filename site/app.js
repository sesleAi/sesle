import { applyCommands } from "./commands.js";
const $ = id => document.getElementById(id);

// ---- language of the page
const EN = {
  navCommands: "Commands", navMac: "Mac app", h1: "You say it.<br>It writes it.",
  lead: "Sesle is Turkish dictation for the Mac. Press the shortcut, speak, press it again, then paste with ⌘V wherever you like. Your voice stays on your computer.",
  tryIt: "Try it here first, in your browser (in Turkish)", start: "Start and speak", copy: "Copy", clear: "Clear",
  placeholder: "Try saying: “Sayın müdürüm, virgül, yeni paragraf, raporu ekte gönderiyorum.”",
  cold: "The first time, a 34 MB Turkish model downloads. What you say is never sent to a server.",
  h2c: "It punctuates by itself. You can also say it.", youSay: "You say", itWrites: "Sesle writes", undo: "takes back the last dictation",
  pause: "Everyday words such as “nokta” (point, full stop) count as punctuation only with a short pause before and after them.",
  h2l: "Add a name once and it is favored from then on",
  learn: "Add people, places and brands to Personal Vocabulary in the Mac app. Your word list stays on your Mac, and you can delete it at any time.",
  h2n: "A small, fast model that knows its limits", f0: "voice recordings sent to a server", f1b: "31 MB", f1: "download size of the Turkish and Azerbaijani model",
  f2b: "7.5–7.9%", f2: "word error rate in TinyASR’s own Turkish tests (FLEURS and Common Voice 17)",
  limits: "It can be wrong with names and places, in noise and on very short sounds. Read an important text before you send it.",
  h2m: "The Mac app is in its last tests", macP: "The first version is built and being tried on our own computers. The download will open here when that is done. It is free and open source: <a href=\"https://github.com/sesleAi/sesle\">the code is on GitHub</a>.",
  macN: "The microphone is its only permission. It runs in the macOS sandbox, with no access to the internet, your files or what you type. Needs an Apple silicon Mac with macOS 15 or later.",
  credit: "Sesle is a modified version of <a href=\"https://github.com/caliperdynamics/TinyDictate\">Tiny Dictate</a> by Caliper Dynamics and uses <a href=\"https://github.com/dkaraush/tinyasr\">TinyASR</a>. It is not affiliated with either.",
  privacy: "No account, no cookies, no ads. The microphone opens only when you start it.",
  hold: "Click and speak", listening: "Finish", speak: "Speak now. Press Finish when you are done.", preparing: "Preparing…", working: "Writing…",
  ready: "Click to speak again. You can also hold the Option (Alt) key while you speak.", loading: "Downloading the model: ", noMic: "The microphone could not be opened. Allow it for this page in your browser and press Start and speak again.",
  failed: "The model could not start: ", nothing: "I could not hear any words. Check that the right microphone is chosen and try again.", undone: "The last dictation was taken back.", copied: "Copied.", old: "This browser cannot run the model. Try a current Chrome, Safari or Firefox.",
};
const TR = {
  hold: "Tıkla ve konuş", listening: "Bitir", speak: "Şimdi konuş. Bitince Bitir’e bas.", preparing: "Hazırlanıyor…", working: "Yazıyorum…",
  ready: "Yeniden konuşmak için tıkla. İstersen Option (Alt) tuşunu basılı tutarak da konuşabilirsin.", loading: "Model iniyor: ", noMic: "Mikrofon açılamadı. Tarayıcında bu sayfaya izin verip yeniden “Başla ve konuş”a bas.",
  failed: "Model başlatılamadı: ", nothing: "Kelime duyamadım. Doğru mikrofonun seçili olduğuna bakıp yeniden dene.", undone: "Son dikte geri alındı.", copied: "Kopyalandı.", old: "Bu tarayıcı modeli çalıştıramıyor. Güncel bir Chrome, Safari ya da Firefox ile dene.",
};
for (const el of document.querySelectorAll("[data-t]")) TR[el.dataset.t] = el.innerHTML;
TR.placeholder = $("out").placeholder;
let words = TR;
let statusKey = "cold", statusExtra = "", talkKey = "start";
const say = (key, extra = "") => { statusKey = key; statusExtra = extra; $("status").textContent = words[key] + extra; };
const label = key => { talkKey = key; $("talk").textContent = words[key]; };
function setPage(lang) {
  words = lang === "en" ? EN : TR;
  document.documentElement.lang = lang;
  document.title = lang === "en" ? "Sesle: Turkish dictation for the Mac" : "Sesle: Mac için Türkçe dikte";
  // Both tables are fixed text of this file; nothing from outside is put in as markup.
  for (const el of document.querySelectorAll("[data-t]")) el.innerHTML = words[el.dataset.t];
  $("out").placeholder = words.placeholder;
  $("lang").textContent = lang === "en" ? "Türkçe" : "English";
  $("lang").lang = lang === "en" ? "tr" : "en";
  say(statusKey, statusExtra); label(talkKey);
}
$("lang").onclick = () => {
  const lang = words === EN ? "tr" : "en";
  try { localStorage.setItem("lang", lang); } catch {}
  setPage(lang);
};
let first = null;
try { first = localStorage.getItem("lang"); } catch {}
if ((first || (/^(tr|az)/.test(navigator.language) ? "tr" : "en")) === "en") setPage("en");

// ---- command examples
const SAMPLES = [
  ["Sayın müdürüm, virgül, yeni paragraf, raporu ekte gönderiyorum.", /virgül|yeni paragraf/g, "yeni paragraf"],
  ["Merhaba, virgül nasılsın? Soru işareti.", /virgül|Soru işareti/g, "soru işareti"],
  ["Toplantı bitti, nokta, yarın görüşürüz.", /nokta/g, "bitti, nokta"],
  ["Bu çok önemli bir nokta.", null, "önemli bir nokta"],
];
SAMPLES.forEach(([text, spoken, name], i) => {
  const b = document.createElement("button");
  b.type = "button"; b.textContent = name; b.lang = "tr";
  b.onclick = () => {
    for (const o of $("picks").children) o.setAttribute("aria-pressed", o === b);
    $("said").innerHTML = spoken ? text.replace(spoken, "<mark>$&</mark>") : text;
    $("wrote").textContent = applyCommands(text);
  };
  $("picks").append(b);
  if (!i) b.onclick();
});

// ---- dictation
const threads = self.crossOriginIsolated && typeof SharedArrayBuffer === "function" ? Math.min(4, navigator.hardwareConcurrency || 1) : 1;
const MODEL = "tr-az.tzf", MODEL_BYTES = 31313514;
let worker, mic = null, ready = false, holding = false, base = "", before = null, idle, committed = [], live = [];
const bytes = async f => { const r = await fetch("engine/" + f); if (!r.ok) throw new Error(f + " " + r.status); return r; };
async function unpack(blob) {
  const head = new Uint8Array(await blob.slice(0, 2).arrayBuffer());
  if (head[0] !== 0x1f || head[1] !== 0x8b) return blob.arrayBuffer();
  return new Response(blob.stream().pipeThrough(new DecompressionStream("gzip"))).arrayBuffer();
}
const wasm = async name => {
  const fast = await bytes(name + "-relaxed.wasm").then(r => r.arrayBuffer()).catch(() => null);
  return fast && WebAssembly.validate(fast) ? fast : bytes(name + ".wasm").then(r => r.arrayBuffer());
};
async function model() {
  const r = await bytes(MODEL + ".gz"), rd = r.body.getReader(), parts = [];
  for (let got = 0; ;) {
    const { done, value } = await rd.read();
    if (done) break;
    parts.push(value); got += value.length;
    say("loading", Math.min(100, Math.round(got / MODEL_BYTES * 100)) + "%");
  }
  return unpack(new Blob(parts));
}
async function boot() {
  const zip = f => bytes(f).then(r => r.blob()).then(unpack);
  const [one, vad, para, mt, helper, data] = await Promise.all([
    wasm("tinyasr"), zip("silero_vad.onnx.gz"), zip("tinypar.tpar.gz"), threads > 1 ? wasm("tinyasr-mt").catch(() => null) : null,
    bytes("helper.js").then(r => r.text()), model(),
  ]);
  worker = new Worker("engine/worker.js");
  await new Promise((resolve, reject) => {
    worker.onerror = e => reject(new Error(e.message || "worker"));
    worker.onmessage = ({ data: m }) => {
      if (m.type === "ready") worker.postMessage({ type: "model", file: MODEL, buf: data }, [data]);
      else if (m.type === "loaded") resolve();
      else if (m.type === "error") reject(new Error(m.text));
    };
    worker.postMessage({ type: "init", wasm: one, vad, para, mt, threads, helper });
  });
  worker.onmessage = heard;
}

const RATE = `class P extends AudioWorkletProcessor{constructor(){super();this.r=sampleRate/16000;this.t=0;this.p=0;this.q=0;this.o=[]}
process(i){const c=i[0][0];if(!c)return true;const r=this.r,n=c.length,x=new Float32Array(n);
for(let j=0;j<n;j++){const a=j>0?c[j-1]:this.p,b=c[j],d=j+1<n?c[j+1]:c[j];x[j]=r>=2?(a+b+d)/3:b}
let t=this.t;while(t<n-1){const k=Math.floor(t),f=t-k,a=k<0?this.q:x[k];this.o.push(a+(x[k+1]-a)*f);t+=r}
this.t=t-n;this.p=c[n-1];this.q=x[n-1];if(this.o.length>=640){const o=Float32Array.from(this.o);this.o=[];this.port.postMessage(o,[o.buffer])}return true}}
registerProcessor("p",P)`; // resampler from tinyasr's web demo (Apache-2.0)
async function openMic() {
  const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
  const ctx = new AudioContext(), url = URL.createObjectURL(new Blob([RATE], { type: "text/javascript" }));
  await ctx.audioWorklet.addModule(url);
  URL.revokeObjectURL(url);
  const src = ctx.createMediaStreamSource(stream), node = new AudioWorkletNode(ctx, "p");
  node.port.onmessage = ({ data }) => {
    if (!holding) return;
    let sum = 0;
    for (const v of data) sum += v * v;
    bars(Math.sqrt(sum / data.length));
    worker.postMessage({ type: "audio", x: data });
  };
  src.connect(node);
  if (ctx.state === "suspended") await ctx.resume();
  mic = { stream, ctx };
}
function closeMic() {
  if (!mic) return;
  mic.stream.getTracks().forEach(t => t.stop());
  mic.ctx.close(); mic = null;
}
const rest = () => { clearTimeout(idle); idle = setTimeout(closeMic, 45000); };
document.addEventListener("visibilitychange", () => { if (document.hidden) { stop(); closeMic(); } });

const rows = [...$("mark").children];
let step = 0;
function bars(level) {
  const l = Math.min(1, level * 9); step++;
  rows.forEach((r, i) => r.style.setProperty("--w", (l * (.12 + .2 * Math.abs(Math.sin(step * .35 + i * 1.7)))).toFixed(3)));
}

const line = list => list.map((w, i) => (i && !w.join ? " " : "") + w.text).join("").trim();
function write(text) {
  const gap = base && text && !/\s$/.test(base) && !/^[\n.,;:!?…]/.test(text) ? " " : "";
  $("out").value = base + gap + text;
  $("out").scrollTop = $("out").scrollHeight;
}
function heard({ data: m }) {
  if (m.type === "events") {
    for (const e of m.ev) {
      if (e.type === "commit") { committed.push(...e.words); live = []; }
      else if (e.type === "replace") { committed = [...e.words]; live = []; }
      else if (e.type === "partial") live = [...e.open, ...e.tail];
    }
    write(line([...committed, ...live]));
  } else if (m.type === "stopped") {
    const text = line(committed), result = applyCommands(text);
    $("talk").disabled = false; label("hold");
    if (!text) { $("out").value = base; say("nothing"); }
    else if (result === null && before !== null) { $("out").value = before; before = null; say("undone"); }
    else { const kept = base; write(result ?? text); before = kept; say("ready"); }
  } else if (m.type === "error") { say("failed", m.text.split("\n")[0]); $("talk").disabled = false; label("hold"); }
}
async function begin() {
  if (!ready || holding || $("talk").disabled) return;
  holding = true; clearTimeout(idle);
  $("talk").classList.add("live"); label("listening");
  base = $("out").value; committed = []; live = [];
  try { if (!mic) await openMic(); } catch { holding = false; $("talk").classList.remove("live"); label("hold"); say("noMic"); return; }
  if (!holding) { rest(); label("hold"); return; }
  say("speak");
  worker.postMessage({ type: "start", file: MODEL, lang: "tr" });
  worker.postMessage({ type: "audio", x: new Float32Array(4800) });
}
function stop() {
  if (!holding) return;
  if (!mic) { holding = false; $("talk").classList.remove("live"); return; }
  $("talk").disabled = true; $("talk").classList.remove("live"); label("working");
  // Keep the end of the last word, then give the model the silence it needs to close a sentence.
  setTimeout(() => {
    holding = false; bars(0); rest();
    worker.postMessage({ type: "audio", x: new Float32Array(9600) });
    worker.postMessage({ type: "stop" });
  }, 200);
}
async function start() {
  if (typeof DecompressionStream !== "function" || typeof AudioWorkletNode !== "function" || !navigator.mediaDevices) { say("old"); return; }
  $("talk").disabled = true; label("preparing");
  try { if (!mic) await openMic(); } catch { say("noMic"); $("talk").disabled = false; label("start"); return; }
  try { if (!worker) await boot(); } catch (e) { worker = null; closeMic(); say("failed", e.message); $("talk").disabled = false; label("start"); return; }
  ready = true; rest();
  $("talk").disabled = false; $("talk").focus();
  begin(); // one click is enough: the first dictation starts by itself
}
const talk = $("talk");
talk.onclick = () => { if (!ready) start(); };
// A click starts and a click ends; a longer press works like the key in the Mac app: release to end.
let pressed = 0;
talk.onpointerdown = e => { if (ready && e.button === 0) { talk.setPointerCapture(e.pointerId); if (holding) { pressed = 0; stop(); } else { pressed = performance.now(); begin(); } } };
talk.onpointerup = () => { if (pressed && performance.now() - pressed > 500) stop(); pressed = 0; };
talk.onpointercancel = stop;
talk.oncontextmenu = e => e.preventDefault();
talk.onkeydown = e => { if (ready && !e.repeat && (e.key === " " || e.key === "Enter")) { e.preventDefault(); if (holding) stop(); else begin(); } };
talk.onkeyup = e => { if (ready && e.key === " ") e.preventDefault(); };
addEventListener("keydown", e => { if (e.key === "Alt") { if (ready && !e.repeat) { e.preventDefault(); begin(); } } else if (e.altKey) stop(); });
addEventListener("keyup", e => { if (e.key === "Alt") { if (ready) e.preventDefault(); stop(); } });
addEventListener("blur", stop);
$("clear").onclick = () => { $("out").value = ""; before = null; $("out").focus(); };
$("copy").onclick = async () => { try { await navigator.clipboard.writeText($("out").value); say("copied"); } catch { $("out").select(); } };
