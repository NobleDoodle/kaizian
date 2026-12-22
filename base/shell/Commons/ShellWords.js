.pragma library

// Building bash command text: import qs.Commons, then ShellWords.quote. Prefer
// an argv (Util.execArgv) where one will do.

// A value as one bash word, single-quoted, so nothing in it is expanded.
function quote(value) {
  return "'" + String(value === null || value === undefined ? "" : value).replace(/'/g, "'\\''") + "'"
}
