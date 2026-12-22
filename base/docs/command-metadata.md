# Command Metadata

Read this before adding or changing commands in `base/bin/`.

Commands in `base/bin/` can declare CLI metadata in comments near the top of the
file. `base/bin/kaizian` scans the first 80 lines, and `tests/commands-metadata.sh`
expects command metadata to remain valid.

Supported metadata keys:

- `# kaizian:group=...` - override the command group inferred from the filename
- `# kaizian:name=...` - override the command name inferred from the filename
- `# kaizian:summary=...` - short help text
- `# kaizian:args=...` - usage arguments
- `# kaizian:subcommand=<args> — <summary>` - one line per subcommand, for a command that takes subcommands (`kaizian bar use <id>`, `kaizian bar reset`, ...); listings and help show each on its own row with its own summary, and `args` is derived from them
- `# kaizian:examples=...` - examples separated with ` | `
- `# kaizian:alias=...` / `# kaizian:aliases=...` - alternate routes
- `# kaizian:hidden=true` - hide from default command listings
- `# kaizian:requires-sudo=true` - mark commands that require sudo

Only use `kaizian:examples` where there are args that need explaining.

Prefer explicit metadata for user-facing commands. Keep routes consistent with
the filename unless there is a deliberate alias or compatibility route.

Example:

```bash
# kaizian:summary=Take a screenshot
# kaizian:args=[smart|region|windows|fullscreen] [slurp|copy]
# kaizian:examples=kaizian screenshot | kaizian capture screenshot region
```
