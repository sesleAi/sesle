// Tiny Dictate local correction verification. Never change or block Pi input.
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  pi.on("input", event => {
    const app = "/Applications/TinyDictate.app/Contents/MacOS/TinyDictate";
    if (event.source !== "interactive" || !event.text || event.text.length > 2048 ||
        !existsSync(homedir() + "/Library/Caches/TinyDictate-Hooks/pi.sock") || !existsSync(app)) return;
    const child = spawn(app, ["--agent-hook", "pi"], { stdio: ["pipe", "ignore", "ignore"], timeout: 1500 });
    child.on("error", () => {});
    child.stdin.on("error", () => {});
    child.stdin.end(JSON.stringify({hook_event_name: "UserPromptSubmit", prompt: event.text}));
  });
}
