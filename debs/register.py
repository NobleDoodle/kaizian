#!/usr/bin/env python3
"""Records Kaizian's own packages as installed on a system whose files the image copied.

The image copies Kaizian's own files into place (chroot/); it does not install Kaizian's
packages (decided 2026-12-14). Copied files belong to no package, so apt would never update
them. This writes dpkg's records for the packages built from the same commit, as if dpkg had
installed them: their status entries, the lists of files they own with checksums, their
conffiles and maintainer scripts, and their diversions. Nothing in the image is installed or
changed but what only the packages have, which the image lacks: their doc files
(/usr/share/doc/<package>) and their copies of the files they divert (/usr/share/kaizian/diverted).
From then on, `kaizian-update` (apt dist-upgrade) upgrades them like any package.

It first checks that every path in every package is on the system as the package has it
(type, mode, content, link target) and fails on any difference, writing nothing; the
exceptions are files the desktop redraws for the display (debs/redrawn.list), as on a machine
that installed the packages. After writing, `dpkg --audit` and `apt-get check` must pass, or
the records are taken back out.

    register.py [--check] <deb...>

--check: only compare and report; write nothing. Runs as root, while no dpkg or apt runs.
"""
import fcntl, hashlib, io, os, re, shutil, stat, subprocess, sys, tarfile, tempfile

ADMIN = "/var/lib/dpkg"
DIVERTED = "/usr/share/kaizian/diverted"      # debs/harvest.py: a package's copy of a file it diverts
HERE = os.path.dirname(os.path.abspath(__file__))
# The control members dpkg keeps in its info folder, besides the file list it writes itself.
INFO = ("md5sums", "conffiles", "preinst", "postinst", "prerm", "postrm", "config",
        "templates", "triggers", "shlibs", "symbols")


def die(msg):
    sys.exit(f"register: {msg}")


def run(*cmd, **kw):
    return subprocess.run(cmd, check=True, stdout=subprocess.PIPE, **kw).stdout


def stanzas(text):
    """dpkg control or status text -> list of (package name, raw stanza text)."""
    out = []
    for block in re.split(r"\n\s*\n", text.strip("\n")):
        if block.strip():
            m = re.search(r"^Package:\s*(\S+)", block, re.M)
            out.append((m.group(1) if m else "", block.strip("\n")))
    return out


def field(block, name):
    m = re.search(rf"^{name}:[ \t]*(.*)$", block, re.M)
    return m.group(1).strip() if m else ""


def where(link, target):
    """Where a link leads, absolute (debhelper may make an image's absolute link relative)."""
    return os.path.normpath(target if target.startswith("/") else os.path.join(os.path.dirname(link), target))


def member_path(name):
    """A tar member's name as dpkg's .list has it: /usr/bin/x, and /. for the root."""
    name = name[2:] if name.startswith("./") else name.lstrip("/")
    return "/" + os.path.normpath(name) if name not in ("", ".") else "/."


def file_md5(path):
    h = hashlib.md5()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def redrawn_paths():
    """debs/redrawn.list: files a machine redraws after install, one path per line."""
    with open(os.path.join(HERE, "redrawn.list"), encoding="utf-8") as fh:
        paths = {l.split("#", 1)[0].strip() for l in fh} - {""}
    return paths.__contains__


class Package:
    def __init__(self, deb):
        self.deb = deb
        ctl = tarfile.open(fileobj=io.BytesIO(run("dpkg-deb", "--ctrl-tarfile", deb)))
        self.members = {}
        for m in ctl.getmembers():
            name = m.name[2:] if m.name.startswith("./") else m.name
            if m.isfile():
                self.members[name] = (ctl.extractfile(m).read(), stat.S_IMODE(m.mode))
        self.control = self.members.pop("control")[0].decode()
        self.name = field(self.control, "Package")
        self.version = field(self.control, "Version")
        self.arch = field(self.control, "Architecture")
        if field(self.control, "Multi-Arch") == "same":
            die(f"{self.name}: Multi-Arch: same is not supported")
        self.conffiles = [l.strip() for l in self.members.get("conffiles", (b"", 0))[0].decode().splitlines()
                          if l.strip() and not l.startswith("remove-on-upgrade")]
        trig = self.members.get("triggers", (b"", 0))[0].decode()
        if re.search(r"^\s*interest", trig, re.M):
            die(f"{self.name}: trigger interest would need dpkg's trigger records; not supported")
        self.paths = []          # every path, as dpkg's .list has it
        self.conf_md5 = {}       # conffile -> md5 of the packaged version
        self.docs = []           # (path, data, mode): files only the package has, which the image
                                 # lacks: its doc files, and its copies of what it diverts
        self.diverts = []        # paths the package diverts (it ships a copy under DIVERTED)
        self.problems = []       # differences from the system
        self.notes = []

    def compare(self, root, redrawn):
        conf = set(self.conffiles)
        # Streamed: kaizian-themes alone is about 300 MB.
        proc = subprocess.Popen(["dpkg-deb", "--fsys-tarfile", self.deb], stdout=subprocess.PIPE)
        data = tarfile.open(fileobj=proc.stdout, mode="r|")
        sums = {}               # path -> (md5, size, content if small), for hard links
        for m in data:
            p = member_path(m.name)
            self.paths.append(p)
            if p == "/.":
                continue
            disk = os.path.join(root, p.lstrip("/"))
            if p.startswith(DIVERTED + "/") and m.isfile():
                self.diverts.append(p[len(DIVERTED):])
            try:
                st = os.lstat(disk)
            except FileNotFoundError:
                st = None
            # Only the package has these: its doc files, and under DIVERTED its copy of each file
            # it diverts, which the postinst puts in place (checked below against the image's).
            own_only = p.startswith(f"/usr/share/doc/{self.name}") or p.startswith(DIVERTED + "/") or p == DIVERTED
            if m.isdir():
                if st is None and own_only:
                    self.docs.append((p, None, stat.S_IMODE(m.mode)))
                elif st is None or not stat.S_ISDIR(st.st_mode):
                    self.problems.append(f"not a folder here: {p}")
                continue
            if m.issym():
                if st is None or not stat.S_ISLNK(st.st_mode):
                    self.problems.append(f"not a link here: {p}")
                elif where(p, os.readlink(disk)) != where(p, m.linkname):
                    self.problems.append(f"link leads elsewhere: {p} -> {os.readlink(disk)}, packaged {m.linkname}")
                continue
            if m.islnk():           # a hard link: the same content as the member it names
                md5, size, content = sums[member_path(m.linkname)]
            elif m.isfile():
                h, size, content = hashlib.md5(), 0, b""
                fh = data.extractfile(m)
                for chunk in iter(lambda: fh.read(1 << 20), b""):
                    h.update(chunk)
                    size += len(chunk)
                    if size <= 1 << 20:
                        content += chunk
                md5 = h.hexdigest()
                sums[p] = (md5, size, content)
            else:
                self.problems.append(f"unsupported member type: {p}")
                continue
            if p in conf:
                self.conf_md5[p] = md5
            if st is None:
                if own_only and size == len(content):
                    self.docs.append((p, content, stat.S_IMODE(m.mode)))
                else:
                    self.problems.append(f"missing: {p}")
                continue
            if not stat.S_ISREG(st.st_mode):
                self.problems.append(f"not a file here: {p}")
            elif stat.S_IMODE(st.st_mode) != stat.S_IMODE(m.mode):
                # A conffile is the owner's once changed, mode too: dpkg keeps it on upgrade
                # (the image's Brave profile in /etc/skel, which Brave rewrote as 0600).
                if p in conf:
                    self.notes.append(f"conffile changed by the image (dpkg keeps it as changed): {p}")
                else:
                    self.problems.append(f"mode {stat.S_IMODE(st.st_mode):o}, packaged {stat.S_IMODE(m.mode):o}: {p}")
            elif (st.st_uid, st.st_gid) != (m.uid, m.gid):
                self.problems.append(f"owner {st.st_uid}:{st.st_gid}, packaged {m.uid}:{m.gid}: {p}")
            elif st.st_size != size or file_md5(disk) != md5:
                if redrawn(p):
                    self.notes.append(f"redrawn for this display: {p}")
                elif p in conf:
                    self.notes.append(f"conffile changed by the image (dpkg keeps it as changed): {p}")
                else:
                    self.problems.append(f"content differs: {p}")
        data.close()
        if proc.wait():
            die(f"dpkg-deb could not read {self.deb}")
        # A file the package diverts: the image has the package's version in its place, as the
        # package's postinst puts it there.
        for path in self.diverts:
            want = sums[DIVERTED + path][0]
            if not os.path.isfile(path) or file_md5(path) != want:
                self.problems.append(f"not the package's version (it diverts the other aside): {path}")
        missing_conf = conf - set(self.conf_md5)
        if missing_conf:
            self.problems.append(f"conffiles not in the package: {' '.join(sorted(missing_conf))}")

    def status(self):
        """The status entry dpkg writes for an installed package."""
        lines = self.control.strip("\n").split("\n")
        out = [lines[0], "Status: install ok installed"] + lines[1:]
        if self.conffiles:
            # Before Description, where dpkg puts it (dpkg rewrites the file in its own order anyway).
            i = next((k for k, l in enumerate(out) if l.startswith("Description:")), len(out))
            out[i:i] = ["Conffiles:"] + [f" {c} {self.conf_md5[c]}" for c in self.conffiles]
        return "\n".join(out)


def lock():
    """dpkg's and apt's locks, as dpkg takes them (fcntl), so neither runs meanwhile."""
    fds = []
    for f in ("lock-frontend", "lock"):
        fd = os.open(os.path.join(ADMIN, f), os.O_RDWR | os.O_CREAT, 0o640)
        try:
            fcntl.lockf(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            die(f"{ADMIN}/{f} is held: dpkg or apt is running")
        fds.append(fd)
    return fds


def original(path):
    """The file another package ships at path, from that package's .deb (apt-get download)."""
    owner = run("dpkg-query", "-S", path).decode().split(":")[0].strip()
    version = run("dpkg-query", "-W", "-f", "${Version}", owner).decode()
    with tempfile.TemporaryDirectory() as tmp:
        os.chmod(tmp, 0o755)
        run("apt-get", "download", "-qq", "-o", "APT::Sandbox::User=root", f"{owner}={version}", cwd=tmp)
        deb = os.path.join(tmp, os.listdir(tmp)[0])
        data = tarfile.open(fileobj=io.BytesIO(run("dpkg-deb", "--fsys-tarfile", deb)))
        m = data.getmember("." + path)
        return data.extractfile(m).read(), stat.S_IMODE(m.mode)


def main(argv):
    check = argv[:1] == ["--check"]
    debs = argv[1:] if check else argv
    if not debs:
        die("usage: register.py [--check] <deb...>")
    if os.geteuid() != 0:
        die("run as root")
    redrawn = redrawn_paths()
    pkgs = [Package(d) for d in debs]
    status_text = open(os.path.join(ADMIN, "status"), encoding="utf-8").read()
    have = {name: block for name, block in stanzas(status_text)}
    todo, forget = [], set()
    for p in pkgs:
        cur = have.get(p.name, "")
        state = field(cur, "Status")
        if state.endswith(" installed"):
            if field(cur, "Version") == p.version:
                print(f"register: {p.name} {p.version} is already installed")
                continue
            die(f"{p.name} {field(cur, 'Version')} is installed; the package here is {p.version}")
        if cur and not state.endswith(" not-installed"):
            die(f"{p.name} is in dpkg's records as '{state}': settle it with dpkg first")
        if cur:
            forget.add(p.name)      # a stale entry (purged before): ours replaces it
        todo.append(p)
    bad = 0
    for p in todo:
        p.compare("/", redrawn)
        for n in p.notes:
            print(f"note  {p.name}: {n}")
        for x in p.problems[:40]:
            print(f"FAIL  {p.name}: {x}")
        if len(p.problems) > 40:
            print(f"FAIL  {p.name}: ... and {len(p.problems) - 40} more")
        bad += len(p.problems)
        print(f"{'ok  ' if not p.problems else 'FAIL'}  {p.name} {p.version}: {len(p.paths)} paths, "
              f"{len(p.problems)} differ, {len(p.docs)} paths only the package has, to add")
    if bad:
        die(f"{bad} paths differ from the packages: nothing recorded (were they built from this tree?)")
    if check or not todo:
        return
    if os.listdir(os.path.join(ADMIN, "updates")):
        die(f"{ADMIN}/updates is not empty: run dpkg --configure -a first")

    fds = lock()
    info = os.path.join(ADMIN, "info")
    written = []
    backup = os.path.join(ADMIN, "status-register")
    shutil.copy2(os.path.join(ADMIN, "status"), backup)
    try:
        for p in todo:
            for path, content, mode in p.docs:
                if content is None:
                    os.makedirs(path, mode=mode, exist_ok=True)
                else:
                    os.makedirs(os.path.dirname(path), exist_ok=True)
                    with open(path, "wb") as fh:
                        fh.write(content)
                    os.chmod(path, mode)
            for name, (content, mode) in p.members.items():
                if name in INFO:
                    f = os.path.join(info, f"{p.name}.{name}")
                    with open(f, "wb") as fh:
                        fh.write(content)
                    os.chmod(f, mode)
                    written.append(f)
            f = os.path.join(info, f"{p.name}.list")
            with open(f, "w", encoding="utf-8", errors="surrogateescape") as fh:
                fh.write("".join(x + "\n" for x in p.paths))
            written.append(f)
        # The diversions the packages' preinst makes: the other package's file goes to
        # .distrib, as dpkg-divert --rename would have moved it before ours was unpacked.
        for p in todo:
            for path in p.diverts:
                listed = run("dpkg-divert", "--listpackage", path).decode().strip()
                if listed == p.name:
                    continue
                if listed:
                    raise RuntimeError(f"{path} is already diverted by {listed}")
                content, mode = original(path)
                with open(path + ".distrib", "wb") as fh:
                    fh.write(content)
                os.chmod(path + ".distrib", mode)
                run("dpkg-divert", "--package", p.name, "--no-rename", "--add",
                    "--divert", path + ".distrib", path)
        tmp = os.path.join(ADMIN, "status.register-new")
        with open(tmp, "w", encoding="utf-8") as fh:
            kept = [block for name, block in stanzas(status_text) if name not in forget]
            fh.write("\n\n".join(kept + [p.status() for p in todo]) + "\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, os.path.join(ADMIN, "status"))
        for fd in fds:
            os.close(fd)
        fds = []
        audit = run("dpkg", "--audit").decode().strip()
        if audit:
            raise RuntimeError(f"dpkg --audit: {audit}")
        r = subprocess.run(["apt-get", "check", "-qq"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode:
            raise RuntimeError(f"apt-get check:\n{r.stdout.decode()}")
    except (RuntimeError, subprocess.CalledProcessError, OSError) as e:
        shutil.copy2(backup, os.path.join(ADMIN, "status"))
        for f in written:
            os.remove(f)
        for p in todo:
            for path in p.diverts:
                if run("dpkg-divert", "--listpackage", path).decode().strip() == p.name:
                    run("dpkg-divert", "--package", p.name, "--no-rename", "--remove",
                        "--divert", path + ".distrib", path)
                    os.remove(path + ".distrib")
        die(f"taken back out: {e}")
    finally:
        os.remove(backup)
    for p in todo:
        print(f"register: {p.name} {p.version} recorded as installed")


if __name__ == "__main__":
    main(sys.argv[1:])
