// Official OpenCode global plugin for MTMR Intelligent Touch Bar.
// Observe-only: writes real OpenCode lifecycle events to mtmr-hub without altering any permissions.
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const BASE_DIR = process.env.MTMR_TOUCHBAR_DIR || path.join(os.homedir(), ".config", "mtmr-touchbar");
const AGENTS_DIR = path.join(BASE_DIR, "cache", "agents");
const TARGET = path.join(AGENTS_DIR, "opencode.json");

function emit(state, detail = "") {
  try {
    fs.mkdirSync(AGENTS_DIR, { recursive: true });
    const payload = JSON.stringify({
      agent: "opencode",
      displayName: "OPENCODE",
      bundleId: "ai.opencode.desktop",
      state,
      detail,
      updatedAt: Math.floor(Date.now() / 1000),
    }) + "\n";
    const tmp = path.join(AGENTS_DIR, `.opencode.tmp.${process.pid}.${Date.now()}`);
    fs.writeFileSync(tmp, payload, "utf8");
    fs.renameSync(tmp, TARGET);
  } catch {
    // Never interrupt OpenCode
  }
}

export const MtmrTouchBarStatus = async () => {
  return {
    event: async ({ event }) => {
      if (!event || typeof event.type !== "string") return;
      switch (event.type) {
        case "permission.asked":
          emit("NEEDS APPROVAL", "permission");
          break;
        case "permission.replied":
          emit("EXECUTING", "permission.replied");
          break;
        case "session.status": {
          const st = event.properties?.status?.type || event.properties?.status || event.data?.status;
          if (st === "busy" || st === "retry") emit("THINKING", String(st));
          else if (st === "idle") emit("COMPLETED", "session.status.idle");
          break;
        }
        case "session.idle":
        case "session.execution.succeeded":
          emit("COMPLETED", event.type);
          break;
        case "session.error":
          emit("ERROR", "session.error");
          break;
        case "session.deleted":
          emit("IDLE", "session.deleted");
          break;
        default:
          break;
      }
    },
    "tool.execute.before": async (input) => {
      emit("EXECUTING", input?.tool || "tool");
    },
    "tool.execute.after": async () => {
      emit("THINKING", "post-tool");
    },
  };
};
