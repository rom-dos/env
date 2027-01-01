// OpenCode plugin: Initialize session state and environment
// Runs on session.created event

import { Plugin } from "@opencode/plugin";
import { existsSync, writeFileSync, mkdirSync } from "fs";
import { join } from "path";
import { homedir } from "os";

function getLocalTimestamp(): string {
  const date = new Date();
  const tz =
    process.env.TIME_ZONE || Intl.DateTimeFormat().resolvedOptions().timeZone;

  try {
    const localDate = new Date(date.toLocaleString("en-US", { timeZone: tz }));
    const year = localDate.getFullYear();
    const month = String(localDate.getMonth() + 1).padStart(2, "0");
    const day = String(localDate.getDate()).padStart(2, "0");
    const hours = String(localDate.getHours()).padStart(2, "0");
    const minutes = String(localDate.getMinutes()).padStart(2, "0");
    const seconds = String(localDate.getSeconds()).padStart(2, "0");

    return `${year}-${month}-${day} ${hours}:${minutes}:${seconds}`;
  } catch {
    return new Date().toISOString();
  }
}

function getProjectName(cwd: string | undefined): string {
  if (!cwd) return "Session";

  // Extract project name from path
  const parts = cwd.split("/").filter((p) => p);

  // Look for common project indicators
  const projectIndicators = ["Projects", "projects", "src", "repos", "code"];
  for (let i = parts.length - 1; i >= 0; i--) {
    if (projectIndicators.includes(parts[i]) && parts[i + 1]) {
      return parts[i + 1];
    }
  }

  // Default to last directory component
  return parts[parts.length - 1] || "Session";
}

export default Plugin.define({
  id: "initialize-session",
  setup(ctx) {
    const controller = new AbortController();
    const seen = new Set<string>();

    void (async () => {
      // The plugin loads when a location first gets a session, after that
      // session's session.created has fired, so also catch the first
      // execution of any session not seen yet.
      for await (const event of ctx.event.subscribe({
        types: ["session.created", "session.execution.started"],
        signal: controller.signal,
      })) {
        const sessionId = event.data.sessionID;
        if (seen.has(sessionId)) continue;
        seen.add(sessionId);

        try {
          const paiDir = process.env.PAI_DIR || join(homedir(), ".claude");
          let cwd = ctx.location.directory;
          if (event.type === "session.created") {
            cwd = event.data.subpath
              ? join(event.data.location.directory, event.data.subpath)
              : event.data.location.directory;
          }

          // Get project name
          const projectName = getProjectName(cwd);

          // Ensure required directories exist
          const requiredDirs = [
            join(paiDir, "hooks", "lib"),
            join(paiDir, "history", "sessions"),
            join(paiDir, "history", "learnings"),
            join(paiDir, "history", "research"),
          ];

          for (const dir of requiredDirs) {
            if (!existsSync(dir)) {
              mkdirSync(dir, { recursive: true });
            }
          }

          // Create session marker file
          const sessionFile = join(paiDir, ".current-session");
          writeFileSync(
            sessionFile,
            JSON.stringify(
              {
                session_id: sessionId,
                started: getLocalTimestamp(),
                cwd: cwd,
                project: projectName,
              },
              null,
              2,
            ),
          );

          console.log(`[initialize-session] Session initialized: ${projectName}`, {
            session_id: sessionId,
            project: projectName,
            cwd: cwd,
          });
        } catch (error) {
          // Never crash - just log
          console.error(
            "[initialize-session] Session initialization error:",
            error instanceof Error ? error.message : String(error),
          );
        }
      }
    })();

    return () => controller.abort();
  },
});
