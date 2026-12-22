"""Shared helpers for Kaizian's Python commands (network wifi, network ethernet, bluetooth).

A command finds this module beside its own real path, so a dev checkout uses its own copy:

    sys.dont_write_bytecode = True
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib", "python"))
    import kaizian_cli

Commands in /usr/bin are links into /usr/share/kaizian/bin, so the path is the same for both.
dont_write_bytecode comes first: run as root, the import would otherwise write a __pycache__ into
/usr/share/kaizian/lib/python, a folder dpkg owns.
tests/kaizian-lib.sh covers every function.
"""

import os
import signal
import subprocess
import sys
from collections.abc import Callable, Iterable


class UsageError(Exception):
    """Bad arguments: the command exits 2 with the message."""


class CancelledError(BaseException):
    """SIGTERM arrived (see run(cancel_on_sigterm=True)): the command exits 143."""


def c_env() -> dict[str, str]:
    """The environment with LC_ALL=C, so the output of the tools run is parsed in English."""
    env = os.environ.copy()
    env["LC_ALL"] = "C"
    return env


def run_cmd(
    args: list[str],
    *,
    input_text: str | None = None,
    stdin: int | None = None,
    check: bool = False,
    timeout: float | None = None,
    clean: Callable[[str], str] | None = None,
) -> subprocess.CompletedProcess[str]:
    """Runs a command in the C locale and captures its output as text.

    With check, a nonzero exit raises RuntimeError with the command's message (passed through
    clean when given, for tools that color their output). A timeout raises RuntimeError too.
    stdin is subprocess.DEVNULL for tools that must not wait on input; input_text is sent instead.
    """
    try:
        proc = subprocess.run(
            args,
            input=input_text,
            stdin=stdin if input_text is None else None,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=c_env(),
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as exc:
        raise RuntimeError(f"command timed out: {' '.join(args)}") from exc
    if check and proc.returncode != 0:
        msg = (proc.stderr or proc.stdout).strip()
        if clean is not None:
            msg = clean(msg)
        raise RuntimeError(msg or f"{args[0]} exited with status {proc.returncode}")
    return proc


def nm_split_escaped(line: str) -> list[str]:
    """Splits an `nmcli -t` line on unescaped `:` and unescapes `\\:` and `\\\\`."""
    fields: list[str] = []
    cur: list[str] = []
    esc = False
    for ch in line:
        if esc:
            cur.append(ch)
            esc = False
        elif ch == "\\":
            esc = True
        elif ch == ":":
            fields.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    if esc:
        cur.append("\\")
    fields.append("".join(cur))
    return fields


def nm_parse_kv(output: str) -> dict[str, list[str]]:
    """Reads `nmcli -t -f ... show` output into key -> values, skipping empty values and `--`."""
    result: dict[str, list[str]] = {}
    for line in output.splitlines():
        if ":" not in line:
            continue
        key, val = line.split(":", 1)
        key = key.strip()
        val = val.strip()
        if not val or val == "--":
            continue
        result.setdefault(key, []).append(val)
    return result


def strip_double_dash(args: list[str]) -> list[str]:
    """Drops a leading `--`, which ends the options before an argument that starts with `-`."""
    if args and args[0] == "--":
        return args[1:]
    return args


def wants_help(argv: list[str]) -> bool:
    """-h or --help as the first or second word, and not after `--`."""
    return any(a in ("-h", "--help") for a in argv[:2]) and "--" not in argv[:2]


def parse_global_flags(argv: list[str], value_flags: Iterable[str] = ()) -> tuple[bool, list[str]]:
    """Takes --json from anywhere before `--` and returns (as_json, the other words).

    A flag in value_flags takes the next word as its value, so a value spelled "--json" stays.
    """
    value_flags = set(value_flags)
    as_json = False
    rest: list[str] = []
    after_dash = False
    skip_next = False
    for arg in argv:
        if skip_next:
            rest.append(arg)
            skip_next = False
            continue
        if not after_dash and arg == "--":
            after_dash = True
            rest.append(arg)
            continue
        if not after_dash and arg in value_flags:
            rest.append(arg)
            skip_next = True
            continue
        if not after_dash and arg == "--json":
            as_json = True
            continue
        rest.append(arg)
    return as_json, rest


def _raise_cancelled(_signum: int, _frame: object) -> None:
    raise CancelledError("cancelled")


def run(main: Callable[[list[str]], int], prog: str, *, cancel_on_sigterm: bool = False) -> None:
    """Runs main(sys.argv[1:]) and exits: its status, 2 for a UsageError, 1 for a RuntimeError or
    OSError (each with "prog: message" on stderr), 130 on Ctrl+C. With cancel_on_sigterm, SIGTERM
    raises CancelledError inside main, so it can undo a half-made change, and then exits 143."""
    if cancel_on_sigterm:
        signal.signal(signal.SIGTERM, _raise_cancelled)
    try:
        status = main(sys.argv[1:])
    except CancelledError:
        raise SystemExit(143)
    except KeyboardInterrupt:
        raise SystemExit(130)
    except UsageError as exc:
        sys.stderr.write(f"{prog}: {exc}\n")
        raise SystemExit(2)
    except (RuntimeError, OSError) as exc:
        sys.stderr.write(f"{prog}: {exc}\n")
        raise SystemExit(1)
    raise SystemExit(status)
