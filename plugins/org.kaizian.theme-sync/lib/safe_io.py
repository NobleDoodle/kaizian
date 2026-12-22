"""Theme Sync's safe file I/O and trusted PATH, shared by its Python helpers.

Every write goes through a directory resolved once, verified and kept open as a
descriptor; every create, stat, rename and unlink is relative to it, so a symlink
swapped into any ancestor cannot redirect it. Legitimate symlinks (a dotfile
manager's) are honored by resolving the path first, then walking the resolved
chain with O_NOFOLLOW: nothing in it may be a symlink when it is opened, and every
component must be owned by root or this user and unwritable by anyone else.

Commands are found only in root-owned directories nobody else can write
(trusted_path): these helpers run unattended from a user service and theme hooks.
/usr/local is left out (nothing here lives there, and it is the entry most often
left group-writable), and /bin and /sbin are usrmerge links to /usr/bin.
"""
import json
import os
import stat
from pathlib import Path



def pathlib_read(name: str) -> str:
    with open(name, "r", encoding="ascii") as handle:
        return handle.read().strip()


def _overflow_uid() -> int:
    """The uid the kernel shows for an owner not mapped into this namespace, or
    -1 where that uid belongs to a real account.

    Under systemd's sandboxing -- anything needing a mount namespace, in a
    user's service manager -- only this account is mapped, and every read-only
    bind mount (/, /usr, /home) reports this uid instead of root. Such a
    directory cannot be written by anyone here at all, so it is trusted like
    root's; the mode check below still applies to it either way. The service's
    own unit no longer sandboxes that way, and outside such a namespace the
    same number is the nobody account."""
    try:
        overflow = int(pathlib_read("/proc/sys/kernel/overflowuid"))
    except (OSError, ValueError):
        overflow = 65534
    # Only an owner outside every range this namespace maps is the "unmapped"
    # stand-in. Where the uid is mapped -- the host namespace, where it is the
    # nobody account -- it is a real account and is trusted with nothing.
    try:
        mapping = pathlib_read("/proc/self/uid_map")
    except OSError:
        return -1
    for line in mapping.splitlines():
        try:
            inside, _, count = (int(field) for field in line.split())
        except ValueError:
            return -1
        if inside <= overflow < inside + count:
            return -1
    return overflow


_OVERFLOW_UID = _overflow_uid()


PATH_CANDIDATES = ("/usr/bin", "/usr/share/kaizian/bin")


def trusted_path() -> str:
    keep = []
    for directory in PATH_CANDIDATES:
        try:
            info = os.stat(directory)
        except OSError:
            continue
        if not stat.S_ISDIR(info.st_mode):
            continue
        # Root, or an owner not mapped into this namespace -- under systemd's
        # sandboxing /usr reports the overflow uid rather than root, and a
        # directory owned by an unmapped uid cannot be written by anyone here.
        if info.st_uid not in (0, _OVERFLOW_UID):
            continue
        if info.st_mode & (stat.S_IWGRP | stat.S_IWOTH):
            continue
        keep.append(directory)
    # With nothing surviving there is nothing to resolve against, and an empty
    # PATH fails every lookup silently. Fall back to the same fixed identities
    # the shell entry points use rather than to whatever was inherited.
    return ":".join(keep) if keep else ":".join(PATH_CANDIDATES)


SAFE_DIR_MODE = 0o700


_TEMPORARY_ATTEMPTS = 16


def _verify_directory(descriptor: int, where: str) -> None:
    info = os.fstat(descriptor)
    if not stat.S_ISDIR(info.st_mode):
        raise OSError(f"not a directory: {where}")
    if info.st_uid not in (0, os.geteuid(), _OVERFLOW_UID):
        raise OSError(f"directory belongs to uid {info.st_uid}: {where}")
    # Group- or world-writable is only safe with the sticky bit, which stops
    # anyone but an entry's owner renaming or removing it -- the /tmp rule.
    # Another account can still create a new name in such a directory, but the
    # ownership check above rejects walking into anything it made.
    if (info.st_mode & (stat.S_IWGRP | stat.S_IWOTH)
            and not info.st_mode & stat.S_ISVTX):
        raise OSError(f"directory is writable by others: {where}")


def open_dir(path, create: bool = False) -> int:
    """Return a verified descriptor for path. The caller closes it."""
    resolved = Path(os.path.realpath(str(path)))
    if not resolved.is_absolute():
        raise ValueError(f"refusing a relative directory: {path}")
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC
    descriptor = os.open("/", flags)
    try:
        _verify_directory(descriptor, "/")
        walked = Path("/")
        for part in resolved.parts[1:]:
            walked = walked / part
            try:
                nested = os.open(part, flags | os.O_NOFOLLOW, dir_fd=descriptor)
            except FileNotFoundError:
                if not create:
                    raise
                os.mkdir(part, SAFE_DIR_MODE, dir_fd=descriptor)
                nested = os.open(part, flags | os.O_NOFOLLOW, dir_fd=descriptor)
            os.close(descriptor)
            descriptor = nested
            _verify_directory(descriptor, str(walked))
        return descriptor
    except BaseException:
        os.close(descriptor)
        raise


def atomic_write(path, data, mode: int | None = None) -> None:
    """Replace path with data, through a temporary in a verified directory."""
    path = Path(path)
    descriptor = open_dir(path.parent, create=True)
    try:
        atomic_write_at(descriptor, path.name, data, mode)
    finally:
        os.close(descriptor)


def atomic_write_at(descriptor: int, name: str, data, mode: int | None = None) -> None:
    """atomic_write for a name in a directory already open and verified, so a
    caller that walked there itself, following no link, keeps that walk."""
    if name in ("", ".", "..") or "/" in name:
        raise OSError(f"refusing to write {name!r}: not a plain file name")
    if isinstance(data, str):
        data = data.encode()
    if mode is None:
        try:
            mode = stat.S_IMODE(
                os.stat(name, dir_fd=descriptor, follow_symlinks=False).st_mode)
        except (FileNotFoundError, OSError):
            mode = 0o644
    temporary = None
    for _ in range(_TEMPORARY_ATTEMPTS):
        candidate = f".{name}.{os.urandom(8).hex()}.tmp"
        try:
            opened = os.open(
                candidate,
                os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC,
                0o600,
                dir_fd=descriptor,
            )
        except FileExistsError:
            continue
        temporary = candidate
        break
    if temporary is None:
        raise OSError(f"could not create a temporary beside {name}")
    try:
        with os.fdopen(opened, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
            os.fchmod(handle.fileno(), mode)
        os.replace(temporary, name,
                   src_dir_fd=descriptor, dst_dir_fd=descriptor)
        os.fsync(descriptor)
    except BaseException:
        try:
            os.unlink(temporary, dir_fd=descriptor)
        except FileNotFoundError:
            pass
        raise


def safe_read(path, limit: int) -> str | None:
    """Read at most limit characters through a verified parent descriptor.

    At most limit + 1 characters are read, so the size is judged from what was
    actually read rather than from a stat that a swap could invalidate."""
    path = Path(path)
    try:
        descriptor = open_dir(path.parent)
    except OSError:
        return None
    try:
        # O_NONBLOCK, and nothing but a regular file: a fifo planted at the path
        # would otherwise block this unattended service indefinitely.
        opened = os.open(path.name, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC,
                         dir_fd=descriptor)
    except OSError:
        return None
    finally:
        os.close(descriptor)
    try:
        regular = stat.S_ISREG(os.fstat(opened).st_mode)
    except OSError:
        regular = False
    if not regular:
        os.close(opened)
        return None
    try:
        with os.fdopen(opened, "r", encoding="utf-8", errors="strict") as handle:
            content = handle.read(limit + 1)
    except (OSError, ValueError, UnicodeDecodeError):
        return None
    return None if len(content) > limit else content


def prepare_lock(path) -> None:
    """Create path as a private regular lock file, following no symlink.

    The sync script then opens it read-only and takes an flock on it, so even
    a successful swap can never truncate or write through this path."""
    path = Path(path)
    # This removes whatever is in the way -- a symlink planted at the lock path,
    # or a fifo that would block the open forever. That is worth having, but it
    # is an unlink, so it is confined to names that are actually locks rather
    # than offered for any path a caller names.
    if path.suffix != ".lock":
        raise ValueError(f"refusing to prepare a lock at {path}: not a .lock name")
    descriptor = open_dir(path.parent, create=True)
    try:
        try:
            existing = os.stat(path.name, dir_fd=descriptor, follow_symlinks=False)
            if not stat.S_ISREG(existing.st_mode) or existing.st_uid != os.geteuid():
                os.unlink(path.name, dir_fd=descriptor)
        except FileNotFoundError:
            pass
        opened = os.open(
            path.name,
            os.O_RDONLY | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC,
            0o600,
            dir_fd=descriptor,
        )
        try:
            # A lock left behind by an older version was created by a shell
            # redirection under the caller's umask, so narrow it here rather
            # than leaving it as whatever that happened to produce.
            os.fchmod(opened, 0o600)
        finally:
            os.close(opened)
    finally:
        os.close(descriptor)


MAX_FOREIGN_FILE = 8 * 1024 * 1024


def open_regular(path, mode="r"):
    """Open path for reading, as a regular file only and without blocking. This
    runs unattended on every window event, and a fifo planted where a file is
    expected would otherwise block it -- and every sync queued behind it --
    indefinitely."""
    opened = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    try:
        if not stat.S_ISREG(os.fstat(opened).st_mode):
            raise OSError(f"not a regular file: {path}")
        return os.fdopen(opened, mode)
    except BaseException:
        os.close(opened)
        raise


def read_capped(path, limit=MAX_FOREIGN_FILE):
    """Read a file another program writes (a browser's Preferences, say), or
    None if it will not fit.

    Nothing bounds such a file, and this runs unattended on every window event.
    At most limit+1 characters are read, so the size is judged from what was
    actually read rather than from a stat that could change underneath.
    Undecodable content returns None too, so the caller skips it rather than
    rewriting a file through replacement characters."""
    try:
        with open_regular(path) as handle:
            data = handle.read(limit + 1)
    except (OSError, UnicodeDecodeError):
        return None
    return None if len(data) > limit else data


def read_capped_bytes(path, limit=MAX_FOREIGN_FILE):
    """read_capped for content that is copied rather than parsed."""
    try:
        with open_regular(path, "rb") as handle:
            data = handle.read(limit + 1)
    except OSError:
        return None
    return None if len(data) > limit else data


def safe_unlink(path):
    """Remove path relative to a verified descriptor for its directory, the way
    every write is made. Already absent is the goal, not an error."""
    path = Path(path)
    try:
        descriptor = open_dir(path.parent)
    except FileNotFoundError:
        return
    try:
        os.unlink(path.name, dir_fd=descriptor)
    except FileNotFoundError:
        pass
    finally:
        os.close(descriptor)


def read_json(path):
    text = safe_read(path, 4 << 20)
    if text is None:
        return {}
    try:
        data = json.loads(text)
    except (ValueError, RecursionError):
        return {}
    return data if isinstance(data, dict) else {}
