#!/usr/bin/env python3
"""devtop: which developer things are running on the computer and how much they use. Ctrl+a m in WezTerm.

    python3 devtop.py [project_dir ...]     (WezTerm passes PROJECT_ROOTS from projects.lua)
    python3 devtop.py --once                one reading to standard output, without the UI

Sections:
  Projects      processes running in project directories, per project: commands from a terminal
                (npm run dev, tauri dev...) with ports, Neovim with LSP servers, Claude Code (with what
                it started itself). ⚠ = a process without a terminal, e.g. a server that survived closing
                its tab and holds a port.
  Editors       VS Code, Cursor, Zed, WebStorm with all their processes (extensions, language servers).
  Browsers      every browser together with all its tab processes.
  Docker        the Docker virtual machine and containers with ports.
  Other ports   remaining user processes that listen on a port.

Keys: j/k or arrows select, x kills the selected process (with confirmation), q quits.

No extra packages: processes are read directly from the system through ctypes (macOS: libproc,
Windows: Toolhelp and process memory). On Windows the UI needs windows-curses
(install.ps1 installs it); --once works without it.
"""
import collections
import ctypes
import ctypes.util
import os
import signal
import struct
import subprocess
import sys
import threading
import time

REFRESH = 2.0  # seconds
DOCKER_REFRESH = 10.0  # docker ps is slower, so less often
WINDOWS = sys.platform == "win32"

# Process names in lowercase, without .exe
SHELLS = {"zsh", "-zsh", "bash", "-bash", "fish", "sh", "login", "pwsh", "powershell", "cmd", "nu"}
# Terminal processes: a command under them has "its own" terminal. WezTerm starts shells through wezterm-mux-server,
# and on Windows there is also conhost / OpenConsole between the terminal and the shell.
TERMINALS = {"wezterm-gui", "wezterm", "wezterm-mux-server", "terminal", "iterm2", "kitty", "ghostty", "alacritty",
             "windowsterminal", "openconsole", "conhost"}
# Language servers and editor tools recognised by process name or a fragment of the command
EDITOR_HINTS = ("vtsls", "tsserver", "language-server", "langserver", "-ls", "eslint", "tailwindcss",
                "prettierd", "rust-analyzer", "lua-language-server", "stylua", "marksman", "copilot")
# Apps recognised by the program path, so together with their helper processes:
# macOS: "/<bundle>.app/", Windows: a fragment of the install directory
EDITOR_APPS = {
    "VS Code": ("Visual Studio Code", r"\microsoft vs code"),
    "Cursor": ("Cursor", r"\programs\cursor"),
    "Zed": ("Zed", r"\zed"),
    "WebStorm": ("WebStorm", r"\webstorm"),
}
BROWSERS = {
    "Google Chrome": ("Google Chrome", r"\google\chrome"),
    "Arc": ("Arc", r"\thebrowsercompany"),
    "Firefox": ("Firefox", r"\mozilla firefox"),
    "Safari": ("Safari", None),
    "Microsoft Edge": ("Microsoft Edge", r"\microsoft\edge\application"),
    "Brave Browser": ("Brave Browser", r"\bravesoftware"),
    "Zen": ("Zen", r"\zen browser"),
    "Vivaldi": ("Vivaldi", r"\vivaldi"),
    "Opera": ("Opera", r"\opera"),
    "Chromium": ("Chromium", r"\chromium"),
}
DOCKER_APPS = {"Docker": ("Docker", r"\docker\docker"), "OrbStack": ("OrbStack", None)}
DOCKER_NAMES = ("com.docker", "docker", "qemu", "vpnkit", "colima", "limactl")
# Programs with ports that are not dev and would only clutter "Other ports"
IGNORED_PORT_OWNERS = {"rapportd", "controlcenter", "sharingd", "wezterm", "wezterm-gui", "spotify", "svchost",
                       "lsass", "services", "wininit", "spoolsv", "system"}

Proc = collections.namedtuple("Proc", "pid ppid name rss cpu_ns cwd exe args")


# ─── Reading processes: macOS (libproc) ───

if sys.platform == "darwin":
    class _BsdInfo(ctypes.Structure):
        _fields_ = [("flags", ctypes.c_uint32), ("status", ctypes.c_uint32), ("xstatus", ctypes.c_uint32),
                    ("pid", ctypes.c_uint32), ("ppid", ctypes.c_uint32), ("uid", ctypes.c_uint32),
                    ("gid", ctypes.c_uint32), ("ruid", ctypes.c_uint32), ("rgid", ctypes.c_uint32),
                    ("svuid", ctypes.c_uint32), ("svgid", ctypes.c_uint32), ("rfu", ctypes.c_uint32),
                    ("comm", ctypes.c_char * 16), ("name", ctypes.c_char * 32), ("nfiles", ctypes.c_uint32),
                    ("pgid", ctypes.c_uint32), ("pjobc", ctypes.c_uint32), ("tdev", ctypes.c_uint32),
                    ("tpgid", ctypes.c_uint32), ("nice", ctypes.c_int32), ("start_sec", ctypes.c_uint64),
                    ("start_usec", ctypes.c_uint64)]

    class _TaskInfo(ctypes.Structure):
        _fields_ = [("virtual_size", ctypes.c_uint64), ("resident_size", ctypes.c_uint64),
                    ("total_user", ctypes.c_uint64), ("total_system", ctypes.c_uint64),
                    ("threads_user", ctypes.c_uint64), ("threads_system", ctypes.c_uint64)] + \
                   [(f"i{i}", ctypes.c_int32) for i in range(12)]

    class _AllInfo(ctypes.Structure):
        _fields_ = [("bsd", _BsdInfo), ("task", _TaskInfo)]

    class _Timebase(ctypes.Structure):
        _fields_ = [("numer", ctypes.c_uint32), ("denom", ctypes.c_uint32)]

    _lib = ctypes.CDLL(ctypes.util.find_library("proc") or "/usr/lib/libproc.dylib")
    _libc = ctypes.CDLL(None)
    _tb = _Timebase()
    _libc.mach_timebase_info(ctypes.byref(_tb))
    _NS_PER_TICK = _tb.numer / _tb.denom  # CPU times from libproc are in Mach clock units (on M1: 125/3 ns)

    def _cwd(pid):
        buf = ctypes.create_string_buffer(2352)  # struct proc_vnodepathinfo
        if _lib.proc_pidinfo(pid, 9, 0, buf, 2352) <= 0:  # PROC_PIDVNODEPATHINFO
            return ""
        return buf.raw[152:1176].split(b"\0", 1)[0].decode(errors="replace")  # vip_path after vnode_info

    def _exe_args(pid):
        """Full program path and arguments (KERN_PROCARGS2)."""
        mib = (ctypes.c_int * 3)(1, 49, pid)  # CTL_KERN, KERN_PROCARGS2
        size = ctypes.c_size_t(0)
        if _libc.sysctl(mib, 3, None, ctypes.byref(size), None, 0) != 0 or not size.value:
            return "", []
        buf = ctypes.create_string_buffer(size.value)
        if _libc.sysctl(mib, 3, buf, ctypes.byref(size), None, 0) != 0:
            return "", []
        raw = buf.raw[:size.value]
        argc = struct.unpack("i", raw[:4])[0]
        exe, _, rest = raw[4:].partition(b"\0")
        args = rest.lstrip(b"\0").split(b"\0")[:argc]
        return exe.decode(errors="replace"), [a.decode(errors="replace") for a in args]

    def read_processes():
        """Processes of the current user: pid -> Proc."""
        count = _lib.proc_listallpids(None, 0)
        buf = (ctypes.c_int * (count * 2))()
        count = _lib.proc_listallpids(buf, ctypes.sizeof(buf))
        me, procs = os.getuid(), {}
        for pid in buf[:count]:
            if pid <= 0:
                continue
            info = _AllInfo()
            if _lib.proc_pidinfo(pid, 2, 0, ctypes.byref(info), ctypes.sizeof(info)) != ctypes.sizeof(info):
                continue  # PROC_PIDTASKALLINFO: processes of other users and the system are not accessible
            if info.bsd.uid != me:
                continue
            name = (info.bsd.name or info.bsd.comm).decode(errors="replace")
            cpu = int((info.task.total_user + info.task.total_system) * _NS_PER_TICK)
            exe, args = _exe_args(pid)
            procs[pid] = Proc(pid, info.bsd.ppid, name, info.task.resident_size, cpu, _cwd(pid), exe, args)
        return procs

    def listening_ports():
        """pid -> sorted TCP ports the process listens on."""
        out = _run(["lsof", "-nP", "-iTCP", "-sTCP:LISTEN", "-Fpn"])
        ports, pid = collections.defaultdict(set), None
        for line in out.splitlines():
            if line.startswith("p"):
                pid = int(line[1:])
            elif line.startswith("n") and pid:
                port = line.rsplit(":", 1)[-1]
                if port.isdigit():
                    ports[pid].add(int(port))
        return {pid: sorted(p) for pid, p in ports.items()}


# ─── Reading processes: Windows (Toolhelp, process memory) ───

elif WINDOWS:
    from ctypes import wintypes

    class _ProcessEntry(ctypes.Structure):
        _fields_ = [("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD), ("th32ProcessID", wintypes.DWORD),
                    ("th32DefaultHeapID", ctypes.c_size_t), ("th32ModuleID", wintypes.DWORD),
                    ("cntThreads", wintypes.DWORD), ("th32ParentProcessID", wintypes.DWORD),
                    ("pcPriClassBase", ctypes.c_long), ("dwFlags", wintypes.DWORD),
                    ("szExeFile", ctypes.c_wchar * 260)]

    class _MemoryCounters(ctypes.Structure):
        _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD),
                    ("PeakWorkingSetSize", ctypes.c_size_t), ("WorkingSetSize", ctypes.c_size_t),
                    ("QuotaPeakPagedPoolUsage", ctypes.c_size_t), ("QuotaPagedPoolUsage", ctypes.c_size_t),
                    ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t), ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
                    ("PagefileUsage", ctypes.c_size_t), ("PeakPagefileUsage", ctypes.c_size_t)]

    class _BasicInfo(ctypes.Structure):
        _fields_ = [("ExitStatus", ctypes.c_void_p), ("PebBaseAddress", ctypes.c_void_p),
                    ("AffinityMask", ctypes.c_void_p), ("BasePriority", ctypes.c_void_p),
                    ("UniqueProcessId", ctypes.c_void_p), ("InheritedFromUniqueProcessId", ctypes.c_void_p)]

    _k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    _ntdll = ctypes.WinDLL("ntdll")
    _shell32 = ctypes.WinDLL("shell32")
    _k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    _k32.OpenProcess.restype = wintypes.HANDLE
    _k32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    _k32.CloseHandle.argtypes = [wintypes.HANDLE]
    _k32.ReadProcessMemory.argtypes = [wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
                                       ctypes.POINTER(ctypes.c_size_t)]
    _k32.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
    _k32.K32GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD]
    _k32.QueryFullProcessImageNameW.argtypes = [wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR,
                                                ctypes.POINTER(wintypes.DWORD)]
    _ntdll.NtQueryInformationProcess.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.ULONG,
                                                 ctypes.POINTER(wintypes.ULONG)]
    _shell32.CommandLineToArgvW.restype = ctypes.POINTER(wintypes.LPWSTR)
    _shell32.CommandLineToArgvW.argtypes = [wintypes.LPCWSTR, ctypes.POINTER(ctypes.c_int)]
    _k32.LocalFree.argtypes = [ctypes.c_void_p]
    _QUERY_LIMITED, _QUERY, _VM_READ = 0x1000, 0x0400, 0x0010

    def _read(handle, address, size):
        buf, done = ctypes.create_string_buffer(size), ctypes.c_size_t(0)
        if not _k32.ReadProcessMemory(handle, ctypes.c_void_p(address), buf, size, ctypes.byref(done)):
            return None
        return buf.raw[:done.value]

    def _unicode_string(handle, raw, offset):
        """UNICODE_STRING from the process parameter block (64-bit): length, buffer."""
        length = struct.unpack_from("<H", raw, offset)[0]
        address = struct.unpack_from("<Q", raw, offset + 8)[0]
        data = _read(handle, address, length) if length and address else None
        return data.decode("utf-16-le", errors="replace") if data else ""

    def _cwd_cmdline(handle):
        """Working directory and command line from the process PEB (64-bit processes only)."""
        info, size = _BasicInfo(), wintypes.ULONG(0)
        if _ntdll.NtQueryInformationProcess(handle, 0, ctypes.byref(info), ctypes.sizeof(info), ctypes.byref(size)):
            return "", ""
        peb = _read(handle, (info.PebBaseAddress or 0) + 0x20, 8)  # PEB.ProcessParameters
        if not peb:
            return "", ""
        params = _read(handle, struct.unpack("<Q", peb)[0], 0x80)  # RTL_USER_PROCESS_PARAMETERS
        if not params or len(params) < 0x80:
            return "", ""
        return _unicode_string(handle, params, 0x38).rstrip("\\"), _unicode_string(handle, params, 0x70)

    def _split_cmdline(cmdline):
        if not cmdline:
            return []
        argc = ctypes.c_int(0)
        argv = _shell32.CommandLineToArgvW(cmdline, ctypes.byref(argc))
        if not argv:
            return [cmdline]
        try:
            return [argv[i] for i in range(argc.value)]
        finally:
            _k32.LocalFree(argv)

    def read_processes():
        """Processes that can be opened (i.e. of the current user): pid -> Proc."""
        snapshot = _k32.CreateToolhelp32Snapshot(0x2, 0)  # TH32CS_SNAPPROCESS
        entry, entries = _ProcessEntry(), []
        entry.dwSize = ctypes.sizeof(entry)
        ok = _k32.Process32FirstW(snapshot, ctypes.byref(entry))
        while ok:
            entries.append((entry.th32ProcessID, entry.th32ParentProcessID, entry.szExeFile))
            ok = _k32.Process32NextW(snapshot, ctypes.byref(entry))
        _k32.CloseHandle(snapshot)
        procs = {}
        for pid, ppid, exe_file in entries:
            if pid == 0:
                continue
            handle = _k32.OpenProcess(_QUERY | _VM_READ, False, pid) or _k32.OpenProcess(_QUERY_LIMITED, False, pid)
            if not handle:
                continue  # processes of the system and other users
            try:
                times = [wintypes.FILETIME() for _ in range(4)]
                if not _k32.GetProcessTimes(handle, *[ctypes.byref(t) for t in times]):
                    continue
                cpu = sum((t.dwHighDateTime << 32 | t.dwLowDateTime) for t in times[2:]) * 100  # 100 ns → ns
                mem = _MemoryCounters()
                mem.cb = ctypes.sizeof(mem)
                rss = mem.WorkingSetSize if _k32.K32GetProcessMemoryInfo(handle, ctypes.byref(mem), mem.cb) else 0
                size = wintypes.DWORD(1024)
                path = ctypes.create_unicode_buffer(1024)
                exe = path.value if _k32.QueryFullProcessImageNameW(handle, 0, path, ctypes.byref(size)) else ""
                cwd, cmdline = _cwd_cmdline(handle)
                name = exe_file[:-4] if exe_file.lower().endswith(".exe") else exe_file
                procs[pid] = Proc(pid, ppid, name, rss, cpu, cwd, exe, _split_cmdline(cmdline))
            finally:
                _k32.CloseHandle(handle)
        return procs

    def listening_ports():
        """pid -> sorted TCP ports the process listens on (netstat -ano)."""
        ports = collections.defaultdict(set)
        for line in _run(["netstat", "-ano", "-p", "TCP"]).splitlines() + \
                _run(["netstat", "-ano", "-p", "TCPv6"]).splitlines():
            parts = line.split()
            if len(parts) == 5 and parts[3] == "LISTENING" and parts[4].isdigit():
                port = parts[1].rsplit(":", 1)[-1]
                if port.isdigit():
                    ports[int(parts[4])].add(int(port))
        return {pid: sorted(p) for pid, p in ports.items()}


def _run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=8,
                              creationflags=0x08000000 if WINDOWS else 0).stdout  # no console window
    except (OSError, subprocess.TimeoutExpired):
        return ""


def docker_containers():
    """Containers from docker ps, or None when Docker is not running."""
    try:
        out = subprocess.run(["docker", "ps", "--format", "{{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}"],
                             capture_output=True, text=True, timeout=8, creationflags=0x08000000 if WINDOWS else 0)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return [l.split("\t") for l in out.stdout.splitlines()] if out.returncode == 0 else None


class DockerWatcher(threading.Thread):
    """docker ps in the background, so it does not slow down the view."""

    def __init__(self):
        super().__init__(daemon=True)
        self.containers = None

    def run(self):
        while True:
            self.containers = docker_containers()
            time.sleep(DOCKER_REFRESH)


# ─── Grouping ───

Row = collections.namedtuple("Row", "label detail ports cpu rss pids warn")


def base_name(proc):
    """Process name for comparisons: lowercase, without .exe."""
    return proc.name.lower()


def short_command(proc):
    """Readable command name: "npm run dev", "vite", "tauri dev", "cargo run"."""
    if is_claude(proc):
        return "Claude Code"
    args = proc.args or [proc.name]
    base = os.path.basename(args[0].replace("\\", "/")).lstrip("-")
    if base.lower().endswith(".exe"):
        base = base[:-4]
    if base.lower() in ("node", "bun", "deno", "python3", "python") and len(args) > 1:
        script = os.path.basename(args[1].replace("\\", "/"))
        if script in ("npm-cli.js", "npx-cli.js", "pnpm.cjs", "pnpm.js", "yarn.js", "yarn.cjs"):
            script = script.split("-")[0].split(".")[0]
        return " ".join([script] + args[2:4])
    return " ".join([base] + args[1:3])


def is_editor(proc):
    text = proc.name + " " + " ".join(proc.args[:3])
    return base_name(proc) in ("nvim", "vim") or any(h in text for h in EDITOR_HINTS)


def is_claude(proc):
    # The native installer on macOS runs ~/.local/share/claude/versions/<version>, so the process name is the version
    first = os.path.basename((proc.args[0] if proc.args else "").replace("\\", "/")).lower()
    return "claude" in (base_name(proc), first, first[:-4]) or "/claude/" in proc.exe.replace("\\", "/")


def app_of(proc, apps):
    """Name of the app from apps whose installation the process comes from, or None."""
    exe = proc.exe.lower()
    for label, (bundle, windows_dir) in apps.items():
        if (f"/{bundle.lower()}.app/" in exe) or (WINDOWS and windows_dir and windows_dir in exe):
            return label
    return None


def same_path(a, b):
    """Compares paths like the file system does: case-insensitive (macOS and Windows by default)."""
    return os.path.normpath(a).casefold() == os.path.normpath(b).casefold()


class Snapshot:
    def __init__(self, procs, prev, elapsed, ports, roots, containers):
        self.procs, self.ports = procs, ports
        self.roots = [os.path.normpath(r).casefold() for r in roots]
        self.children = collections.defaultdict(list)
        for p in procs.values():
            self.children[p.ppid].append(p.pid)
        self.cpu = {}
        for pid, p in procs.items():
            before = prev.get(pid)
            self.cpu[pid] = max(0.0, (p.cpu_ns - before) / (elapsed * 1e9) * 100) if before is not None and elapsed else None
        self.used = set()
        # Apps first: VS Code also has processes in project directories, and those are not terminal commands
        editors, browsers, docker = self.app_rows(EDITOR_APPS), self.app_rows(BROWSERS), self.docker_rows(containers)
        self.sections = [
            ("Projects", self.project_rows()),
            ("Editors", editors),
            ("Browsers", browsers),
            ("Docker", docker),
            ("Other ports", self.other_port_rows()),
        ]

    def subtree(self, pid):
        out, seen, stack = [], set(), [pid]
        while stack:
            p = stack.pop()
            if p in self.procs and p not in seen:
                seen.add(p)
                out.append(p)
                stack.extend(self.children.get(p, []))
        return out

    def row(self, label, detail, pids, warn=False):
        pids = [p for p in pids if p not in self.used]
        self.used.update(pids)
        cpus = [self.cpu.get(p) for p in pids]
        cpu = None if any(c is None for c in cpus) else sum(cpus)
        ports = sorted({port for p in pids for port in self.ports.get(p, [])})
        return Row(label, detail, ports, cpu, sum(self.procs[p].rss for p in pids), pids, warn)

    def project_of(self, cwd):
        if not cwd:
            return None
        path = os.path.normpath(cwd)
        folded = path.casefold()
        for root in self.roots:
            if folded.startswith(root + os.sep):  # ~/projects and ~/Projects are the same directory
                return path[len(root) + 1:].split(os.sep, 1)[0]
        return None

    def ancestors(self, pid):
        seen, pid = set(), self.procs[pid].ppid
        while pid in self.procs and pid not in seen:
            seen.add(pid)
            yield self.procs[pid]
            pid = self.procs[pid].ppid

    def under_terminal(self, pid):
        return any(base_name(p) in TERMINALS for p in self.ancestors(pid))

    def has_project_ancestor(self, pid, project):
        """Is there already a process of this project higher up in the tree (other than a shell)? Then it counts with it,
        e.g. vite under npm run dev, or the commands Claude runs."""
        return any(base_name(p) not in SHELLS and base_name(p) not in TERMINALS and self.project_of(p.cwd) == project
                   for p in self.ancestors(pid))

    def project_rows(self):
        # Roots: the topmost process in the project (except shells and the terminal), the rest counts in its tree.
        by_project = collections.defaultdict(list)
        for p in self.procs.values():
            project = self.project_of(p.cwd)
            if not project or p.pid in self.used or base_name(p) in SHELLS or base_name(p) in TERMINALS:
                continue
            if not self.has_project_ancestor(p.pid, project):
                by_project[project].append(p)
        rows = []
        for project in sorted(by_project, key=str.casefold):
            editor, claude, commands = [], [], []
            for p in by_project[project]:
                (editor if is_editor(p) else claude if is_claude(p) else commands).append(p)
            first = True
            for p in sorted(commands, key=lambda p: p.pid):
                orphan = not self.under_terminal(p.pid)
                detail = short_command(p) + ("  (no terminal)" if orphan else "")
                rows.append(self.row(project if first else "", detail, self.subtree(p.pid), warn=orphan))
                first = False
            if editor:
                rows.append(self.row(project if first else "", "Neovim + LSP",
                                     [q for p in editor for q in self.subtree(p.pid)]))
                first = False
            if claude:
                rows.append(self.row(project if first else "", "Claude Code",
                                     [q for p in claude for q in self.subtree(p.pid)]))
        return rows

    def app_rows(self, apps):
        # An app with all processes from its installation and whatever they started
        groups = collections.defaultdict(set)
        for p in self.procs.values():
            label = app_of(p, apps)
            if label:
                groups[label].update(self.subtree(p.pid))
        rows = []
        for label in sorted(groups, key=lambda l: -sum(self.procs[p].rss for p in groups[l])):
            rows.append(self.row(label, plural(len(groups[label])), sorted(groups[label])))
        return rows

    def docker_rows(self, containers):
        app_pids = {pid for r in self.app_rows(DOCKER_APPS) for pid in r.pids}
        pids = sorted(app_pids | {p.pid for p in self.procs.values()
                                  if p.pid not in self.used and any(h in base_name(p) for h in DOCKER_NAMES)})
        rows = [self.row("Docker", "virtual machine and services", pids)] if pids else []
        for name, image, ports, status in containers or []:
            published = sorted({p.split("->")[0].rsplit(":", 1)[-1] for p in ports.split(", ") if "->" in p})
            rows.append(Row("", f"{name} ({image.split('/')[-1]})  {status}", [", ".join(published)] if published else [],
                            None, 0, [], False))
        return rows

    def other_port_rows(self):
        rows = []
        for pid in sorted(self.ports):
            if pid in self.used or pid not in self.procs:
                continue
            p = self.procs[pid]
            if base_name(p) in IGNORED_PORT_OWNERS:
                continue
            rows.append(self.row(p.name, short_command(p), [pid]))
        return rows

    def total(self):
        rows = [r for _, rs in self.sections for r in rs]
        cpus = [r.cpu for r in rows if r.cpu is not None]
        return sum(cpus) if cpus else None, sum(r.rss for r in rows)


# ─── Display ───

def plural(n):
    return "1 process" if n == 1 else f"{n} processes"


def fmt_mem(n):
    return f"{n / 2**30:.1f} GB" if n >= 2**30 else f"{n / 2**20:.0f} MB" if n else ""


def fmt_cpu(c):
    return "…" if c is None else f"{c:.0f}%"


def fmt_ports(ports, width=14):
    text = ", ".join(f":{p}" if isinstance(p, int) else p for p in ports)
    return text if len(text) <= width else text[:width - 1] + "…"


def lines(snapshot, width):
    """Lines to display: (text, style, Row or None)."""
    out = [(f"{'PROJECT / APP':<22} {'WHAT':<34} {'PORT':<14} {'CPU':>5} {'RAM':>8}", "head", None)]
    for title, rows in snapshot.sections:
        if not rows:
            continue
        out.append(("", None, None))
        out.append((title, "section", None))
        for r in rows:
            detail = ("⚠ " if r.warn else "") + r.detail
            text = (f"{r.label[:22]:<22} {detail[:34]:<34} {fmt_ports(r.ports):<14} "
                    f"{fmt_cpu(r.cpu) if r.pids else '':>5} {fmt_mem(r.rss):>8}")
            out.append((text[:width], "warn" if r.warn else "row", r if r.pids else None))
    cpu, rss = snapshot.total()
    out.append(("", None, None))
    out.append((f"{'total':<72}{fmt_cpu(cpu):>5} {fmt_mem(rss):>8}", "total", None))
    return out


def ui(screen, roots):
    import curses
    curses.curs_set(0)
    curses.use_default_colors()
    for i, color in enumerate((curses.COLOR_BLUE, curses.COLOR_YELLOW, curses.COLOR_RED, curses.COLOR_GREEN), 1):
        curses.init_pair(i, color, -1)
    styles = {"head": curses.A_DIM, "section": curses.color_pair(1) | curses.A_BOLD, "warn": curses.color_pair(3),
              "total": curses.A_BOLD, "row": curses.A_NORMAL}
    docker = DockerWatcher()
    docker.start()
    screen.timeout(int(REFRESH * 1000))
    prev, last, selected, message = {}, time.monotonic(), 0, ""
    while True:
        procs = read_processes()
        now = time.monotonic()
        snap = Snapshot(procs, prev, now - last, listening_ports(), roots, docker.containers)
        prev, last = {pid: p.cpu_ns for pid, p in procs.items()}, now
        while True:
            height, width = screen.getmaxyx()
            view = lines(snap, width - 1)
            choosable = [i for i, (_, _, r) in enumerate(view) if r]
            selected = min(selected, max(0, len(choosable) - 1))
            screen.erase()
            for y, (text, style, row) in enumerate(view[:height - 2]):
                attr = styles.get(style, curses.A_NORMAL)
                if choosable and y == choosable[selected]:
                    attr |= curses.A_REVERSE
                screen.addnstr(y, 0, text, width - 1, attr)
            help_text = message or "j/k select · x kill process · q quit · ⚠ = no terminal (forgotten?)"
            screen.addnstr(height - 1, 0, help_text, width - 1, curses.A_DIM)
            screen.refresh()
            key = screen.getch()
            message = ""
            if key == -1:
                break  # refresh interval passed
            if key in (ord("q"), 27):
                return
            if key in (ord("j"), curses.KEY_DOWN):
                selected = min(selected + 1, len(choosable) - 1)
            elif key in (ord("k"), curses.KEY_UP):
                selected = max(selected - 1, 0)
            elif key == ord("x") and choosable:
                row = view[choosable[selected]][2]
                screen.addnstr(height - 1, 0, f"Kill {row.detail} ({plural(len(row.pids))})? y/n ".ljust(width - 1),
                               width - 1, curses.color_pair(2) | curses.A_BOLD)
                screen.timeout(-1)
                if screen.getch() == ord("y"):
                    for pid in row.pids:
                        try:
                            os.kill(pid, signal.SIGTERM)  # TerminateProcess on Windows
                        except OSError:
                            pass
                    message = f"Killed {row.detail}"
                screen.timeout(int(REFRESH * 1000))
                break


def main():
    if sys.platform != "darwin" and not WINDOWS:
        sys.exit("devtop runs on macOS and Windows")
    args = sys.argv[1:]
    roots = [os.path.realpath(os.path.expanduser(a)) for a in args if a != "--once"] or \
        [os.path.expanduser(p) for p in ("~/own/Projects", "~/projects", "~/work")]
    if "--once" in args:
        prev = {pid: p.cpu_ns for pid, p in read_processes().items()}
        time.sleep(1)
        snap = Snapshot(read_processes(), prev, 1.0, listening_ports(), roots, docker_containers())
        for text, _, _ in lines(snap, 200):
            print(text)
        return
    try:
        import curses
    except ImportError:
        sys.exit("The curses module is missing. On Windows: py -m pip install --user windows-curses (install.ps1 does this)")
    curses.wrapper(ui, roots)


if __name__ == "__main__":
    if WINDOWS:
        sys.stdout.reconfigure(encoding="utf-8")  # non-ASCII characters and ⚠ in the Windows console
    main()
