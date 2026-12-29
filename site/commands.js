// The Turkish voice commands of the Mac app (Sources/VoiceCommands.swift), for the page. Keep the two in step.
const C = (words, out, pause) => ({ words: words.split(" "), out, pause });
const COMMANDS = [
  C("iki nokta üst üste", ":"), C("yeni paragraf", "\n\n"), C("yeni satır", "\n"), C("noktalı virgül", ";"),
  C("soru işareti", "?", 1), C("ünlem işareti", "!", 1), C("üç nokta", "…", 1), C("virgül", ","), C("nokta", ".", 1),
];
const UNDO = ["geri al", "bunu sil", "son cümleyi sil"];
const LITERAL = ["koy", "ekle", "aç", "kullan", "yaz", "gir", "işaret", "başla", "sil"];
const low = s => s.toLocaleLowerCase("tr"), up = s => s.toLocaleUpperCase("tr");
const core = t => low(t.replace(/^\p{P}+|\p{P}+$/gu, ""));
const marked = t => /[.,;:!?…]$/.test(t);
const lowerFirst = w => /['’]/.test(w) || /\p{Lu}/u.test(w.slice(1)) ? w : low(w.slice(0, 1)) + w.slice(1);

/** Returns the text to write, or null when the whole dictation says "geri al". */
export function applyCommands(text) {
  const t = text.split(/\s+/).filter(Boolean), c = t.map(core);
  if (UNDO.includes(c.join(" "))) return null;
  let out = "", cap = false;
  for (let i = 0; i < t.length;) {
    const k = COMMANDS.find(({ words, pause }) => {
      const end = i + words.length;
      if (end > t.length || words.some((w, j) => c[i + j] !== w) || t.slice(i, end - 1).some(marked)) return false;
      if (pause) return i > 0 && marked(out) && marked(t[end - 1]);
      return end >= t.length || marked(t[end - 1]) || !LITERAL.some(l => c[end].startsWith(l));
    });
    if (!k) {
      if (out && !out.endsWith("\n")) out += " ";
      out += cap ? up(t[i].slice(0, 1)) + t[i].slice(1) : t[i];
      cap = false; i++;
      continue;
    }
    const next = i + k.words.length, last = t[next - 1];
    if (k.out[0] === "\n") { out += k.out; cap = true; i = next; continue; }
    out = out.replace(/[.,;:!?…]+$/, "") + k.out;
    cap = ".?!…".includes(k.out);
    i = next;
    if (!cap && /[.!?]$/.test(last) && next < t.length) { out += " " + lowerFirst(t[next]); i++; }
  }
  return out;
}
