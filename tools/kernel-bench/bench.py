#!/usr/bin/env python3
# -*- coding: koi8-u -*-
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Reproducible kernel benchmark suite for the H170 / i5-6400 / GTX 1050 Ti box.

Run once on the stock kernel, reboot, run again on the new kernel, then:

    python3 compare.py results/<old> results/<new>

Everything is saved under results/<label>-<UTC timestamp>/:
  meta.txt      exact environment, governor, temperatures, tool versions
  raw/          full stdout/stderr of every command
  summary.json  medians and all runs
  summary.tsv   the same, tab separated

The suite avoids network and does not need a display.  It sets the CPU
governor to "performance" for the duration and restores it afterwards.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

BASE = Path(os.environ.get("KERNEL_BENCH_DIR", Path(__file__).resolve().parent))
RESULTS = BASE / "results"
TMP = BASE / "tmp"
CUDA_SRC = BASE / "cuda-bw.cu"
CUDA_BIN = BASE / "cuda-bw"

ENV = {**os.environ, "LC_ALL": "C", "LANG": "C", "TZ": "UTC"}


def sh(cmd: list[str], timeout: int = 180, password: str | None = None) -> subprocess.CompletedProcess:
    if password is None:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=ENV)
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=ENV,
                          input=password + "\n")


def save(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def get_governor() -> str:
    values = set()
    for p in Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cpufreq/scaling_governor"):
        try:
            values.add(p.read_text().strip())
        except OSError:
            pass
    return ",".join(sorted(values)) or "unknown"


def set_governor(governor: str, password: str | None = None) -> tuple[bool, str]:
    cmd = ["cpupower", "frequency-set", "-g", governor]
    r = sh(["sudo", "-n", *cmd], timeout=30) if password is None else sh(["sudo", "-S", *cmd], 30, password)
    return r.returncode == 0, (r.stdout + r.stderr).strip()


def temperatures() -> dict[str, float]:
    r = sh(["sensors"], timeout=20)
    if r.returncode != 0:
        return {}
    out: dict[str, float] = {}
    for line in r.stdout.splitlines():
        m = re.match(r"^(Package id 0|Core 0|Core 1|Core 2|Core 3):\s+\+?([\d.]+)", line)
        if m:
            out[m.group(1)] = float(m.group(2))
    return out


def build_meta(label: str, governor_before: str, governor_after: str) -> str:
    lines = [
        f"label: {label}",
        f"date_utc: {datetime.now(timezone.utc).isoformat()}",
        f"governor_before: {governor_before}",
        f"governor_after: {governor_after}",
        f"loadavg: {os.getloadavg()}",
        f"python: {sys.version.split()[0]}",
    ]
    commands = [
        ("uname", ["uname", "-a"]),
        ("cmdline", ["cat", "/proc/cmdline"]),
        ("os_release", ["grep", "-E", "^(PRETTY_NAME|VERSION_ID)=", "/etc/os-release"]),
        ("lscpu", ["lscpu"]),
        ("free", ["free", "-h"]),
        ("lsblk", ["lsblk", "-d", "-o", "NAME,MODEL,ROTA,SIZE,TYPE"]),
        ("findmnt_root", ["findmnt", "-T", "/", "-o", "TARGET,SOURCE,FSTYPE"]),
        ("cpupower", ["cpupower", "frequency-info"]),
        ("no_turbo", ["cat", "/sys/devices/system/cpu/intel_pstate/no_turbo"]),
        ("perf_paranoid", ["cat", "/proc/sys/kernel/perf_event_paranoid"]),
        ("sensors", ["sensors"]),
        ("nvidia_smi", ["nvidia-smi"]),
        ("nvcc", ["nvcc", "--version"]),
        ("sysbench", ["sysbench", "--version"]),
        ("fio", ["fio", "--version"]),
        ("perf", ["perf", "--version"]),
        ("stress_ng", ["stress-ng", "--version"]),
        ("openssl", ["openssl", "version"]),
    ]
    for name, cmd in commands:
        if not shutil.which(cmd[0]) and not Path(cmd[0]).exists():
            lines.append(f"\n## {name}\nMISSING: {cmd[0]}")
            continue
        r = sh(cmd, timeout=60)
        body = (r.stdout + r.stderr).strip()
        lines.append(f"\n## {name}\n{body}")
    return "\n".join(lines) + "\n"


def sanitize(label: str) -> str:
    return re.sub(r"[^A-Za-z0-9._+-]+", "_", label).strip("_") or "run"


class Suite:
    def __init__(self, run_dir: Path) -> None:
        self.run_dir = run_dir
        self.raw = run_dir / "raw"
        self.raw.mkdir(parents=True, exist_ok=True)
        self.records: list[dict] = []
        self.seq = 0

    def run_cmd(self, name: str, cmd: list[str], timeout: int = 180) -> subprocess.CompletedProcess:
        self.seq += 1
        print(f"    $ {' '.join(cmd)}", flush=True)
        r = sh(cmd, timeout=timeout)
        save(
            self.raw / f"{self.seq:02d}-{name}.txt",
            f"$ {' '.join(cmd)}\n\n[stdout]\n{r.stdout}\n[stderr]\n{r.stderr}\n[rc] {r.returncode}\n",
        )
        return r

    def record(self, test: str, metric: str, unit: str, higher: bool,
               runs: list[float], cmd: str) -> None:
        runs = [float(v) for v in runs]
        rec = {
            "test": test,
            "metric": metric,
            "unit": unit,
            "higher_is_better": higher,
            "runs": runs,
            "median": statistics.median(runs),
            "min": min(runs),
            "max": max(runs),
            "cmd": cmd,
        }
        self.records.append(rec)
        print(f"    {test}/{metric}: {rec['median']:.3f} {unit}  {runs}", flush=True)

    def repeat(self, test: str, cmd: list[str], reps: int, parser,
               metric: str, unit: str, higher: bool, timeout: int = 180) -> None:
        print(f"\n== {test} ==", flush=True)
        values: list[float] = []
        failures: list[str] = []
        for i in range(reps):
            r = self.run_cmd(f"{test}-run{i + 1}", cmd, timeout)
            if r.returncode != 0:
                failures.append(f"run{i + 1}:rc={r.returncode}")
                continue
            v = parser(r.stdout)
            if v is None:
                failures.append(f"run{i + 1}:parse")
            else:
                values.append(v)
        if values:
            self.record(test, metric, unit, higher, values, " ".join(cmd))
        else:
            print(f"    SKIP {test}: {', '.join(failures)}", flush=True)

    def fio_repeat(self, test: str, extra: list[str], rw: str, reps: int,
                   timeout: int = 120) -> None:
        print(f"\n== {test} ==", flush=True)
        bw_values: list[float] = []
        iops_values: list[float] = []
        failures: list[str] = []
        base = [
            "fio",
            f"--filename={TMP / 'fio-1g.dat'}",
            "--size=1G",
            "--direct=1",
            "--ioengine=libaio",
            "--time_based=1",
            "--runtime=15",
            "--group_reporting=1",
            "--output-format=json",
            "--randrepeat=1",
        ]
        for i in range(reps):
            sh(["sync"], timeout=60)
            r = self.run_cmd(f"{test}-run{i + 1}", base + extra, timeout)
            if r.returncode != 0:
                failures.append(f"run{i + 1}:rc={r.returncode}")
                continue
            try:
                data = json.loads(r.stdout)
                job = data["jobs"][0]
                stats = job[rw]
                bw_values.append(float(stats["bw_bytes"]) / 1e6)
                iops_values.append(float(stats["iops"]))
            except (json.JSONDecodeError, KeyError, TypeError, ValueError):
                failures.append(f"run{i + 1}:parse")
        if bw_values and iops_values:
            cmd = " ".join(base + extra)
            self.record(test, "bw_MBps", "MB/s", True, bw_values, cmd)
            self.record(test, "iops", "IOPS", True, iops_values, cmd)
        else:
            print(f"    SKIP {test}: {', '.join(failures)}", flush=True)


# ---- parsers ---------------------------------------------------------------

def p_events_per_sec(s: str) -> float | None:
    m = re.search(r"events per second:\s+([\d.]+)", s)
    return float(m.group(1)) if m else None


def p_mem_mibs(s: str) -> float | None:
    m = re.search(r"\(([\d.]+) MiB/sec\)", s)
    return float(m.group(1)) if m else None


def p_threads_eps(s: str) -> float | None:
    events = re.search(r"total number of events:\s+(\d+)", s)
    total = re.search(r"total time:\s+([\d.]+)s", s)
    if events and total and float(total.group(1)) > 0:
        return int(events.group(1)) / float(total.group(1))
    return None


def p_total_time(s: str) -> float | None:
    m = re.search(r"total time:\s+([\d.]+)s", s)
    return float(m.group(1)) if m else None


def _number(raw: str) -> float:
    """Parse '1009338', '1 009 338' or '1,009,338' the same way."""
    return float(raw.replace(" ", "").replace("\u00a0", "").replace("\u202f", "").replace(",", ""))


def p_perf_total_time(s: str) -> float | None:
    m = re.search(r"Total time:\s+([\d.]+)\s*\[sec\]", s)
    return float(m.group(1)) if m else None


def p_perf_ops(s: str) -> float | None:
    m = re.search(r"([\d][\d\s.,]*)\s*ops/sec", s)
    return _number(m.group(1)) if m else None


def p_perf_averaged(s: str) -> float | None:
    m = re.search(r"Averaged\s+([\d][\d\s.,]*)\s+operations/sec", s)
    return _number(m.group(1)) if m else None


def p_openssl_mbs(s: str) -> float | None:
    lines = [line for line in s.splitlines() if line.strip()]
    if not lines:
        return None
    values = re.findall(r"([\d.]+)k", lines[-1])
    if values:
        return float(values[-1]) / 1000.0  # k = 1000 bytes/s -> MB/s
    return None


def p_stress_forks(s: str) -> float | None:
    m = re.search(r"metrc:.*?\bfork\s+\d+\s+[\d.]+\s+[\d.]+\s+[\d.]+\s+([\d.]+)", s)
    return float(m.group(1)) if m else None


# ---- suite -----------------------------------------------------------------

def run_suite(s: Suite) -> None:
    # Warm up, stabilise clocks.
    s.run_cmd("warmup-sysbench", ["taskset", "-c", "2", "sysbench", "cpu",
                                  "--threads=1", "--cpu-max-prime=20000", "--time=5", "run"], 60)
    time.sleep(2)

    s.repeat("sysbench_cpu_1t",
             ["taskset", "-c", "2", "sysbench", "cpu", "--threads=1",
              "--cpu-max-prime=20000", "--time=10", "--events=0", "run"],
             3, p_events_per_sec, "events_per_sec", "events/s", True, 60)
    s.repeat("sysbench_cpu_4t",
             ["taskset", "-c", "0-3", "sysbench", "cpu", "--threads=4",
              "--cpu-max-prime=20000", "--time=10", "--events=0", "run"],
             3, p_events_per_sec, "events_per_sec", "events/s", True, 60)
    s.repeat("sysbench_threads_4t",
             ["taskset", "-c", "0-3", "sysbench", "threads", "--threads=4", "--time=10", "run"],
             3, p_threads_eps, "events_per_sec", "events/s", True, 60)

    s.repeat("sysbench_mem_read_4t",
             ["taskset", "-c", "0-3", "sysbench", "memory", "--memory-block-size=1M",
              "--memory-total-size=100G", "--threads=4", "--memory-oper=read", "run"],
             3, p_mem_mibs, "MiB_per_sec", "MiB/s", True, 120)
    s.repeat("sysbench_mem_write_4t",
             ["taskset", "-c", "0-3", "sysbench", "memory", "--memory-block-size=1M",
              "--memory-total-size=100G", "--threads=4", "--memory-oper=write", "run"],
             3, p_mem_mibs, "MiB_per_sec", "MiB/s", True, 120)

    s.repeat("perf_sched_msg_proc",
             ["taskset", "-c", "0-3", "perf", "bench", "sched", "messaging",
              "-g", "2", "-l", "5000"],
             3, p_perf_total_time, "total_time_s", "s", False, 120)
    s.repeat("perf_sched_msg_thread",
             ["taskset", "-c", "0-3", "perf", "bench", "sched", "messaging",
              "-g", "2", "-l", "5000", "-t"],
             3, p_perf_total_time, "total_time_s", "s", False, 120)
    s.repeat("perf_syscall_basic",
             ["taskset", "-c", "2", "perf", "bench", "syscall", "basic", "-l", "2000000"],
             3, p_perf_ops, "ops_per_sec", "ops/s", True, 120)
    s.repeat("perf_futex_hash",
             ["taskset", "-c", "0-3", "perf", "bench", "futex", "hash", "-t", "4", "-r", "5"],
             3, p_perf_averaged, "ops_per_sec", "ops/s", True, 120)
    s.repeat("perf_epoll_wait",
             ["taskset", "-c", "0-3", "perf", "bench", "epoll", "wait", "-t", "4", "-r", "5"],
             3, p_perf_averaged, "ops_per_sec", "ops/s", True, 120)

    for alg in ("sha256", "aes-256-gcm", "chacha20-poly1305"):
        s.repeat(f"openssl_{alg}",
                 ["taskset", "-c", "2", "openssl", "speed", "-seconds", "3", "-evp", alg],
                 2, p_openssl_mbs, "MB_per_sec", "MB/s", True, 60)

    TMP.mkdir(parents=True, exist_ok=True)
    s.run_cmd("fio-precondition",
              ["fio", f"--filename={TMP / 'fio-1g.dat'}", "--size=1G", "--bs=1M",
               "--rw=write", "--direct=1", "--ioengine=libaio", "--output-format=json"], 120)
    s.fio_repeat("fio_seq_read", ["--name=seqread", "--rw=read", "--bs=1M",
                                  "--iodepth=8", "--numjobs=1"], "read", 2)
    s.fio_repeat("fio_seq_write", ["--name=seqwrite", "--rw=write", "--bs=1M",
                                   "--iodepth=8", "--numjobs=1"], "write", 2)
    s.fio_repeat("fio_rand_read_4k", ["--name=randread", "--rw=randread", "--bs=4k",
                                      "--iodepth=32", "--numjobs=1"], "read", 2)
    s.fio_repeat("fio_rand_write_4k", ["--name=randwrite", "--rw=randwrite", "--bs=4k",
                                       "--iodepth=32", "--numjobs=1"], "write", 2)
    (TMP / "fio-1g.dat").unlink(missing_ok=True)

    s.repeat("stress_fork",
             ["taskset", "-c", "0-3", "stress-ng", "--fork", "4", "--timeout", "10",
              "--metrics-brief"],
             2, p_stress_forks, "forks_per_sec", "ops/s", True, 60)

    # CUDA: validates the NVIDIA stack and measures PCIe / device bandwidth.
    if CUDA_SRC.exists() and shutil.which("nvcc"):
        need_build = (not CUDA_BIN.exists()
                      or CUDA_BIN.stat().st_mtime < CUDA_SRC.stat().st_mtime)
        if need_build:
            r = s.run_cmd("cuda-build", ["nvcc", "-O3", "-arch=sm_61",
                                         "-o", str(CUDA_BIN), str(CUDA_SRC)], 300)
            if r.returncode != 0:
                print("    CUDA build failed; skipping CUDA bandwidth", flush=True)
    if CUDA_BIN.exists():
        for metric, idx in (("H2D", 0), ("D2H", 1), ("D2D", 2), ("VADD", 3)):
            vals: list[float] = []
            pattern = re.compile(rf"^{metric}\s+([\d.]+)\s+GB/s", re.MULTILINE)
            for i in range(3):
                r = s.run_cmd(f"cuda-{metric}-run{i + 1}", [str(CUDA_BIN)], 120)
                m = pattern.search(r.stdout)
                if m:
                    vals.append(float(m.group(1)))
            if vals:
                s.record(f"cuda_{metric.lower()}", "GB_per_sec", "GB/s", True,
                         vals, str(CUDA_BIN))
            else:
                print(f"    SKIP cuda_{metric.lower()}", flush=True)

    cuda_test = Path.home() / "cuda-test"
    if cuda_test.exists():
        r = s.run_cmd("cuda-test-smoke", [str(cuda_test)], 120)
        print(f"    cuda-test smoke: rc={r.returncode}", flush=True)


def write_summary(s: Suite, label: str, meta: str) -> None:
    s.run_dir.mkdir(parents=True, exist_ok=True)
    save(s.run_dir / "meta.txt", meta)
    payload = {
        "label": label,
        "date_utc": datetime.now(timezone.utc).isoformat(),
        "records": s.records,
    }
    save(s.run_dir / "summary.json", json.dumps(payload, indent=2) + "\n")
    rows = ["test\tmetric\tunit\thigher_is_better\tmedian\tmin\tmax\truns"]
    for r in s.records:
        rows.append(
            f"{r['test']}\t{r['metric']}\t{r['unit']}\t{str(r['higher_is_better']).lower()}\t"
            f"{r['median']:.6f}\t{r['min']:.6f}\t{r['max']:.6f}\t"
            + ",".join(f"{v:.6f}" for v in r["runs"])
        )
    save(s.run_dir / "summary.tsv", "\n".join(rows) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--label", default=None, help="result label (default: kernel release)")
    ap.add_argument("--no-performance", action="store_true",
                    help="do not switch the CPU governor to performance")
    ap.add_argument("--ask-sudo", action="store_true",
                    help="prompt for the sudo password if 'sudo -n' is not cached")
    args = ap.parse_args()

    label = args.label or os.uname().release
    run_dir = RESULTS / f"{sanitize(label)}-{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}"
    governor_before = get_governor()
    governor_after = governor_before
    changed = False
    password: str | None = None

    if not args.no_performance and "performance" not in governor_before.split(","):
        ok, msg = set_governor("performance")
        if not ok and args.ask_sudo:
            import getpass
            try:
                password = os.environ.get("WSM_BENCH_PASSWORD") or getpass.getpass("sudo password: ")
            except (EOFError, OSError):
                password = None
            if password:
                ok, msg = set_governor("performance", password)
        if ok:
            changed = True
            governor_after = get_governor()
            print(f"governor: {governor_before} -> {governor_after}", flush=True)
        else:
            print(f"warning: could not set performance governor ({msg}); "
                  f"run with --ask-sudo or 'sudo -v' first", flush=True)

    suite = Suite(run_dir)
    started = time.time()
    try:
        run_suite(suite)
    finally:
        if changed:
            ok, msg = set_governor(governor_before.split(",")[0], password)
            print(f"governor restored: {ok} ({msg.splitlines()[-1] if msg else ''})",
                  flush=True)
        meta = build_meta(label, governor_before, governor_after)
        write_summary(suite, label, meta)

    print("\n" + "=" * 78)
    print(f"kernel : {os.uname().release}")
    print(f"label  : {label}")
    print(f"results: {run_dir}")
    print(f"elapsed: {time.time() - started:.1f}s")
    print("=" * 78)
    print(f"{'test':28} {'metric':16} {'median':>14}  unit")
    for r in suite.records:
        print(f"{r['test']:28} {r['metric']:16} {r['median']:14.3f}  {r['unit']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
