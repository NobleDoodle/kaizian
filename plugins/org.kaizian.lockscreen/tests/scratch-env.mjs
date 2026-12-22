// The environment a test runs a script in: HOME and every XDG folder inside
// the test's scratch home, so nothing reaches the real one (PLAN.md).
import { join } from "node:path"

export function scratchEnv(home, extra = {}) {
  return {
    PATH: process.env.PATH, HOME: home,
    XDG_CONFIG_HOME: join(home, ".config"), XDG_DATA_HOME: join(home, ".local/share"),
    XDG_STATE_HOME: join(home, ".local/state"), XDG_CACHE_HOME: join(home, ".cache"),
    XDG_RUNTIME_DIR: join(home, ".run"),
    ...extra
  }
}
