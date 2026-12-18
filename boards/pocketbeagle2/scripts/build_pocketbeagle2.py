#!/usr/bin/env python3
"""Cross-build and package a PocketBeagle 2 (AM6232, aarch64) host runtime on a Linux PC.

Same flow as scripts/build_beaglebone_black.py: one command on the PC, one folder to copy to the board.
The GPIO pins are written to cfg/pocketbeagle2-<role>.cfg and can be changed there or on the command line.
"""
import argparse
import hashlib
import importlib.util
import json
import os
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

BOARD = Path(__file__).resolve().parents[1]
ROOT = BOARD.parents[1]
BUILD_PREFIX = "pocketbeagle2-build"

# Shared by the BeagleBone Black and PocketBeagle 2 build scripts (boards/nanostack_source.py)
sys.path.insert(0, str(BOARD.parent))
import nanostack_source  # noqa: E402
import build_naming  # noqa: E402
ROLES = ("br", "rn")
EM_AARCH64 = 183

# Pinned sources. libgpiod 2.2.x is the API of Debian 13; it needs kernel GPIO uAPI v2 (Linux 5.10+).
GPIOD_VERSION = "2.2.2"
# From kernel.org sha256sums.asc, the line for libgpiod-2.2.2.tar.xz (PGP signature not verified here)
GPIOD_SHA256 = "7e3bff0209d75fbca2e9fcff1fd5f07cc58b543e129e08b6d4bb1e4a56cfec0d"
GPIOD_URLS = (
    "https://mirrors.edge.kernel.org/pub/software/libs/libgpiod/libgpiod-{v}.tar.xz",
    "https://www.kernel.org/pub/software/libs/libgpiod/libgpiod-{v}.tar.xz",
)

# Defaults describe the wiring in POCKETBEAGLE2_WIRING.md. They are starting points: confirm the chip label
# and line with boards/pocketbeagle2/scripts/runtime/list-hw.sh on the board, or pass --int-chip/--int-line.
# The bus number in spidevB.C is assigned at boot (no "spi" alias on AM62x): confirm with list-hw.sh
DEFAULT_SPI_DEVICE = "/dev/spidev1.0"
DEFAULT_INT_CHIP = "600000.gpio"   # main_gpio0 on AM62x
DEFAULT_INT_LINE = 85              # GPIO0_85, header pin P2.03 (see POCKETBEAGLE2_WIRING.md)
DEFAULT_RESET_CHIP = "600000.gpio"  # main_gpio0 on AM62x
DEFAULT_RESET_LINE = 50            # GPIO0_50, header pin P1.20, RCP RESET_N (see POCKETBEAGLE2_WIRING.md)


def run(arguments, **kwargs):
    return subprocess.run([str(arg) for arg in arguments], check=True, **kwargs)


def capture(arguments):
    return run(arguments, capture_output=True, text=True).stdout.strip()


def safe_label(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,79}", value) or ".." in value:
        raise ValueError("Profile/release must be a simple label without spaces or paths")
    return value


def compiler_info(command):
    executable = shutil.which(command)
    if not executable:
        raise ValueError(f"Missing compiler {command}. Install it with: sudo apt-get install "
                         "gcc-aarch64-linux-gnu g++-aarch64-linux-gnu (see POCKETBEAGLE2.md section 1, step 1.1)")
    target = capture([executable, "-dumpmachine"])
    if not re.fullmatch(r"aarch64[^\s]*linux[^\s]*gnu", target):
        raise ValueError(f"Wrong compiler target {target}: require aarch64 Linux, not x86 or 32-bit ARM")
    return {"path": executable, "target": target,
            "version": capture([executable, "-dumpfullversion", "-dumpversion"]),
            "sysroot": capture([executable, "-print-sysroot"])}


def validate_elf_header(binary):
    data = binary.read_bytes()[:64]
    if len(data) != 64 or data[:7] != b"\x7fELF\x02\x01\x01":
        raise ValueError(f"Not a little-endian ELF64 binary: {binary}")
    if struct.unpack_from("<H", data, 18)[0] != EM_AARCH64:
        raise ValueError(f"Not an aarch64 binary: {binary}")


def inspect_binary(binary, readelf):
    validate_elf_header(binary)
    program = capture([readelf, "-l", binary])
    if "INTERP" in program:
        raise ValueError(f"Static bundle contains a dynamic loader: {binary}")
    dynamic = capture([readelf, "-d", binary])
    if re.search(r"\((?:NEEDED|RPATH|RUNPATH)\)", dynamic):
        raise ValueError(f"Static bundle contains dynamic dependencies: {binary}")
    notes = capture([readelf, "-n", binary])
    match = re.search(r"OS: Linux, ABI: ([0-9.]+)", notes)
    minimum = match.group(1) if match else None
    if minimum and tuple(map(int, minimum.split("."))) > (6, 1, 0):
        raise ValueError(f"Runtime minimum kernel {minimum} exceeds PocketBeagle 2 kernel 6.1 or later")
    return {"static": True, "libraries": [], "minimum_kernel_note": minimum}


def config_text(role, args):
    """The per-role cfg file. All GPIO choices live here and are documented in place."""
    port = 4902 if role == "br" else 4903
    text = ("# PocketBeagle 2 host configuration. Edit this file to change pins; no rebuild is needed.\n"
            "# Command line options override these values, for example:\n"
            "#   sudo scripts/run-host.sh br --int-chip 600000.gpio --int-line 85\n"
            "[spi-cfg]\nbackend = spidev\n"
            f"devname = {args.spi_device}\nspeed = {args.speed}\n"
            "# INT pin from the RCP, active low. chip = gpiochipN, /dev/gpiochipN or the chip label\n"
            "# printed by scripts/list-hw.sh (labels do not change between boots, numbers can).\n"
            f"int-chip = {args.int_chip}\nint-line = {args.int_line}\n"
            f"int-bias = {args.int_bias}\n")
    if args.reset_chip is not None:
        text += ("# RCP RESET_N, pulsed low on every start of the host so that the RCP always boots clean.\n"
                 f"reset-chip = {args.reset_chip}\nreset-line = {args.reset_line}\n")
    else:
        text += "# RESET_N not wired (build with --no-reset). To use it: reset-chip = 600000.gpio, reset-line = 50 (P1.20)\n"
    text += f"log-level = info\nstats-interval = 300\n\n[ncp-cfg]\nport = {port}\n"
    if role == "br":
        text += ("\n[dhcp-cfg]\nexternal-server-enabled = false\nexternal-server-address = 2020:ABCD::\n"
                 "\n[radius-cfg]\nexternal-server-enabled = false\nexternal-server-address = 2020:ABCD::\n")
    return text


def write_checksums(directory):
    lines = []
    for item in sorted(directory.rglob("*")):
        if item.is_symlink():
            raise ValueError(f"Bundle symlink not allowed: {item}")
        if item.is_file() and item.name != "SHA256SUMS":
            digest = hashlib.sha256(item.read_bytes()).hexdigest()
            lines.append(f"{digest}  {item.relative_to(directory).as_posix()}\n")
    (directory / "SHA256SUMS").write_text("".join(lines))


def sha256_file(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def prepare_gpiod(compilers, jobs, sysroot):
    """Download, verify, cross-build and cache a static libgpiod 2.x for the target."""
    cache = ROOT / "build-pocketbeagle2/dependencies"
    cache.mkdir(parents=True, exist_ok=True)
    identity = {"version": GPIOD_VERSION, "sha256": GPIOD_SHA256, "compiler": compilers["c"],
                "sysroot": str(sysroot) if sysroot else None}
    key = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()[:16]
    prefix = cache / f"libgpiod-{GPIOD_VERSION}-{key}"
    if (prefix / "lib/libgpiod.a").is_file() and (prefix / "include/gpiod.h").is_file():
        print("[PocketBeagle 2] Reusing cached static libgpiod", flush=True)
        return prefix
    archive = cache / f"libgpiod-{GPIOD_VERSION}.tar.xz"
    if not archive.exists():
        if not shutil.which("curl"):
            raise ValueError("curl is required for the first libgpiod download")
        last_error = None
        for template in GPIOD_URLS:
            with tempfile.TemporaryDirectory(prefix="download-", dir=cache) as directory:
                candidate = Path(directory) / "archive.tar.xz"
                try:
                    run(["curl", "--fail", "--location", "--retry", "2", "--connect-timeout", "30",
                         "--max-time", "300", "--output", candidate, template.format(v=GPIOD_VERSION)])
                except subprocess.CalledProcessError as error:
                    last_error = error
                    continue
                actual = sha256_file(candidate)
                if actual != GPIOD_SHA256:
                    raise ValueError("libgpiod source checksum differs from the pinned release; refusing it "
                                     f"(expected {GPIOD_SHA256}, got {actual}, from {template.format(v=GPIOD_VERSION)})")
                os.replace(candidate, archive)
                break
        else:
            raise ValueError("Cannot download libgpiod (check the proxy settings, or place "
                             f"libgpiod-{GPIOD_VERSION}.tar.xz into {cache}): {last_error}")
    if sha256_file(archive) != GPIOD_SHA256:
        raise ValueError(f"{archive} does not match the pinned checksum; delete it and retry")
    with tempfile.TemporaryDirectory(prefix="gpiod-build-", dir=cache) as directory:
        workspace = Path(directory)
        extraction = workspace / "source"
        extraction.mkdir()
        with tarfile.open(archive) as stream:
            members = stream.getmembers()
            for member in members:
                target = (extraction / member.name).resolve()
                if (Path(member.name).is_absolute() or not target.is_relative_to(extraction)
                        or not (member.isfile() or member.isdir() or member.issym())):
                    raise ValueError("Unsafe libgpiod archive entry")
            stream.extractall(extraction, members=members)
        source = extraction / f"libgpiod-{GPIOD_VERSION}"
        build = workspace / "build"
        build.mkdir()
        flags = "-O2 -mcpu=cortex-a53"
        if sysroot:
            flags += " --sysroot=" + shlex.quote(str(sysroot))
        env = {k: v for k, v in os.environ.items()
               if k not in {"CPATH", "C_INCLUDE_PATH", "CPLUS_INCLUDE_PATH", "LIBRARY_PATH", "CC", "CXX",
                            "CFLAGS", "CPPFLAGS", "LDFLAGS", "CONFIG_SITE"} and not k.startswith("PKG_CONFIG")}
        env.update(CC=compilers["c"]["path"], CFLAGS=flags, CONFIG_SITE="/dev/null",
                   # configure cannot run target programs while cross compiling
                   ac_cv_func_malloc_0_nonnull="yes", ac_cv_func_realloc_0_nonnull="yes")
        stage = workspace / "install"
        run([source / "configure", "--host=" + compilers["c"]["target"], "--prefix=" + str(prefix),
             "--enable-static", "--disable-shared", "--disable-tools", "--disable-bindings-cxx",
             "--disable-bindings-python", "--disable-tests"], cwd=build, env=env)
        run(["make", "-j", jobs], cwd=build, env=env)
        run(["make", "DESTDIR=" + str(stage), "install"], cwd=build, env=env)
        result = stage / str(prefix).lstrip("/")
        for name in ("lib/libgpiod.a", "include/gpiod.h"):
            if not (result / name).is_file():
                raise ValueError(f"libgpiod build did not produce {name}")
        licenses = result / "share/libgpiod-source"
        licenses.mkdir(parents=True)
        for name in ("COPYING", "AUTHORS"):
            if (source / name).is_file():
                shutil.copy2(source / name, licenses / name)
        shutil.copy2(archive, licenses / archive.name)
        if prefix.exists():
            shutil.rmtree(prefix)
        shutil.move(str(result), prefix)
    return prefix


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--nanostack", type=Path, metavar="DIR",
                        help="Use this ti-wisun-nanostack checkout instead of the git submodule "
                             "third_party/ti-wisun-nanostack (for working on the stack)")
    parser.add_argument("--target-profile", default="pocketbeagle2-static", help="Label for the target image; not a guarantee")
    parser.add_argument("--release", help="Name the output folder pocketbeagle2-runtime-<name> yourself. Without it the "
                                          "folder is pocketbeagle2-build-1, -2, ... Existing folders are never overwritten")
    parser.add_argument("--sysroot", type=Path, help="Optional compiler-matched target sysroot")
    parser.add_argument("--dbus-prefix", type=Path, help="Optional prebuilt static libdbus prefix")
    parser.add_argument("--gpiod-prefix", type=Path, help="Optional prebuilt static libgpiod 2.x prefix")
    parser.add_argument("--cc", default="aarch64-linux-gnu-gcc")
    parser.add_argument("--cxx", default="aarch64-linux-gnu-g++")
    parser.add_argument("--readelf", default="aarch64-linux-gnu-readelf")
    parser.add_argument("--spi-device", default=DEFAULT_SPI_DEVICE, help="spidev node on the board")
    parser.add_argument("--int-chip", default=DEFAULT_INT_CHIP,
                        help="GPIO chip of the INT pin: gpiochipN, /dev/gpiochipN or chip label")
    parser.add_argument("--int-line", type=int, default=DEFAULT_INT_LINE, help="line offset of the INT pin")
    parser.add_argument("--int-bias", default="pull-up", choices=("as-is", "pull-up", "pull-down", "disabled"))
    parser.add_argument("--reset-chip", help=f"GPIO chip of the RCP RESET_N pin (default {DEFAULT_RESET_CHIP}, P1.20)")
    parser.add_argument("--reset-line", type=int, help=f"line offset of the RCP RESET_N pin (default {DEFAULT_RESET_LINE})")
    parser.add_argument("--no-reset", action="store_true",
                        help="RESET_N is not wired: the host then does not reset the RCP at start")
    parser.add_argument("--speed", type=int, default=1000000)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--ofdm-o1-mcs6", action="store_true",
                        help="Boot with the SUN OFDM option 1 MCS6 profile instead of FSK. FSK is the default. OFDM support "
                             "is always built in and is switched at run time with: "
                             "wfanctl set NCP:PhyProfile ofdm-o1-mcs6 (before interface:up). "
                             "Needs the layered RCP image artifacts/rcp_trx.bin.")
    args = parser.parse_args(argv)

    profile = safe_label(args.target_profile)
    if args.release:
        safe_label(args.release)
    if not re.fullmatch(r"/dev/spidev[0-9]+\.[0-9]+", args.spi_device):
        raise ValueError("SPI device must be /dev/spidevB.C")
    if not re.fullmatch(r"[A-Za-z0-9_./-]{1,64}", args.int_chip) or (
            args.reset_chip is not None and not re.fullmatch(r"[A-Za-z0-9_./-]{1,64}", args.reset_chip)):
        raise ValueError("GPIO chip must be gpiochipN, /dev/gpiochipN or a chip label such as 600000.gpio")
    if args.int_line < 0 or not 1 <= args.speed <= 4000000 or args.jobs < 1:
        raise ValueError("Require nonnegative INT line, speed 1..4000000 Hz and positive jobs")
    if (args.reset_chip is None) != (args.reset_line is None) or (args.reset_line is not None and args.reset_line < 0):
        raise ValueError("--reset-chip and --reset-line must be given together")
    if args.no_reset and args.reset_chip is not None:
        raise ValueError("--no-reset cannot be combined with --reset-chip/--reset-line")
    if args.no_reset:
        pass
    elif args.reset_chip is None:
        args.reset_chip, args.reset_line = DEFAULT_RESET_CHIP, DEFAULT_RESET_LINE
    if args.reset_chip is not None and args.reset_chip == args.int_chip and args.reset_line == args.int_line:
        raise ValueError("The RESET pin must differ from the INT pin")
    sdk = nanostack_source.nanostack_root(ROOT, args.nanostack)
    compilers = {"c": compiler_info(args.cc), "cxx": compiler_info(args.cxx)}
    if compilers["c"]["target"] != compilers["cxx"]["target"] or compilers["c"]["version"] != compilers["cxx"]["version"]:
        raise ValueError("C and C++ compilers must have matching target and version")
    for tool in ("cmake", "ninja", args.readelf, "git", "autoreconf", "make", "pkg-config"):
        if not shutil.which(tool):
            raise ValueError(f"Missing build tool: {tool} (see POCKETBEAGLE2.md section 1, step 1.1)")
    sysroot = args.sysroot.resolve() if args.sysroot else None
    if sysroot and (not sysroot.is_dir() or sysroot == Path("/")):
        raise ValueError("Explicit sysroot must be an existing target directory, not /")

    spec = importlib.util.spec_from_file_location("pocketbeagle2_daemon", BOARD / "scripts/pocketbeagle2_daemon.py")
    daemon = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(daemon)

    output_root = ROOT / "build-pocketbeagle2"
    if output_root.is_symlink():
        raise ValueError("build-pocketbeagle2 must not be a symlink")
    # --release <name> names the folder yourself; otherwise it is pocketbeagle2-build-1, -2, ...
    if args.release:
        destination = output_root / ("pocketbeagle2-runtime-" + safe_label(args.release))
        if destination.exists():
            raise ValueError(f"Release already exists; choose a new label: {destination}")
    else:
        destination = build_naming.next_build_dir(output_root, BUILD_PREFIX)
    output_root.mkdir(exist_ok=True)

    gpiod_prefix = args.gpiod_prefix.resolve() if args.gpiod_prefix else prepare_gpiod(compilers, args.jobs, sysroot)
    dbus_prefix = args.dbus_prefix.resolve() if args.dbus_prefix else daemon.prepare_dbus(ROOT, compilers, sysroot, args.jobs)

    build = Path(tempfile.mkdtemp(prefix="compile-", dir=output_root))
    command = ["cmake", "-S", ROOT / "linux-host", "-B", build, "-G", "Ninja",
               f"-DCMAKE_TOOLCHAIN_FILE={BOARD / 'cmake/pocketbeagle2-aarch64.cmake'}",
               f"-DCMAKE_C_COMPILER={compilers['c']['path']}", f"-DCMAKE_CXX_COMPILER={compilers['cxx']['path']}",
               f"-DWISUN_NANOSTACK_ROOT={sdk}", f"-DGPIOD_PREFIX={gpiod_prefix}",
               "-DENABLE_FTDI_SPI=OFF", "-DCMAKE_EXE_LINKER_FLAGS=-static"]
    command.append("-DWISUN_OFDM_O1_MCS6=" + ("ON" if args.ofdm_o1_mcs6 else "OFF"))
    if sysroot:
        command.append(f"-DPB2_SYSROOT={sysroot}")
    run(command)
    run(["cmake", "--build", build, "--target", *(f"wisun-rcp-host-{role}" for role in ROLES),
         "--parallel", args.jobs])
    reports = {role: inspect_binary(build / "bin" / f"wisun-rcp-host-{role}", args.readelf) for role in ROLES}

    daemon_stage = daemon.build_daemon(ROOT, build, compilers, sysroot, args.jobs, dbus_prefix)
    staged_files = {"sbin/wfantund": daemon_stage / "usr/local/sbin/wfantund",
                    "bin/wfanctl": daemon_stage / "usr/local/bin/wfanctl",
                    "system/wpantund-dbus.conf": daemon_stage / "etc/dbus-1/system.d/wpantund.conf"}
    for name, item in staged_files.items():
        if not item.is_file() or item.is_symlink():
            raise ValueError(f"Missing or unsafe staged daemon artifact: {item}")
        if name.startswith(("bin/", "sbin/")):
            reports[Path(name).name] = inspect_binary(item, args.readelf)
            if b"unix:path=/run/dbus/system_bus_socket\0" not in item.read_bytes():
                raise ValueError("Static libdbus has the wrong target socket; rebuild with "
                                 "--with-system-socket=/run/dbus/system_bus_socket")

    revision = capture(["git", "-C", ROOT, "rev-parse", "HEAD"])
    dirty = bool(capture(["git", "-C", ROOT, "status", "--porcelain", "--untracked-files=no"]))
    source_hash = hashlib.sha256()
    for directory in (ROOT / "linux-host", sdk):
        for item in nanostack_source.source_files(directory):
            if item.is_file() and item.suffix in {".c", ".cpp", ".h", ".hpp", ".cmake", ".opts"}:
                source_hash.update(str(item.relative_to(directory)).encode() + b"\0")
                source_hash.update(item.read_bytes())

    with tempfile.TemporaryDirectory(prefix="package-", dir=output_root) as temporary:
        stage = Path(temporary) / "bundle"
        for sub in ("bin", "cfg", "scripts", "overlays"):
            (stage / sub).mkdir(parents=True)
        for role in ROLES:
            shutil.copy2(build / "bin" / f"wisun-rcp-host-{role}", stage / "bin")
            (stage / "cfg" / f"pocketbeagle2-{role}.cfg").write_text(config_text(role, args))
        for name, item in staged_files.items():
            target = stage / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, target)
        (stage / "cfg/wpantund.conf").write_text('Config:NCP:DriverName "spinel"\n')
        templates = BOARD / "scripts/runtime"
        for name in ("preflight.sh", "run-host.sh", "run-wfantund.sh", "install-system-files.sh", "list-hw.sh",
                     "install-overlay.sh", "set-pins.sh"):
            shutil.copy2(templates / name, stage / "scripts" / name)
            run(["bash", "-n", stage / "scripts" / name])
        for item in sorted((BOARD / "overlays").glob("*")):
            shutil.copy2(item, stage / "overlays" / item.name)
        shutil.copy2(BOARD / "POCKETBEAGLE2.md", stage / "POCKETBEAGLE2.md")
        shutil.copy2(BOARD / "POCKETBEAGLE2_WIRING.md", stage / "POCKETBEAGLE2_WIRING.md")
        metadata = {"target_profile": profile, "architecture": "aarch64-linux-gnu",
                    "host_commit": revision, "tracked_worktree_dirty": dirty, "nanostack": str(sdk), "nanostack_source": nanostack_source.revision(sdk),
                    "source_inputs_sha256": source_hash.hexdigest(), "compilers": compilers,
                    "sysroot": str(sysroot) if sysroot else "compiler supplied",
                    "spi_device": args.spi_device, "int_chip": args.int_chip, "int_line": args.int_line,
                    "int_bias": args.int_bias, "speed_hz": args.speed,
                    "reset_chip": args.reset_chip, "reset_line": args.reset_line,
                    "libgpiod": GPIOD_VERSION, "build_command": [str(part) for part in command],
                    "hardware_qualified": False, "linkage": "static", "target_kernel": "6.x (k3)",
                    "phy_boot_default": "ofdm-o1-mcs6" if args.ofdm_o1_mcs6 else "fsk",
                    "phy_profiles": nanostack_source.phy_profile_names(sdk), "binaries": reports}
        (stage / "BUILD_INFO.json").write_text(json.dumps(metadata, indent=2) + "\n")
        (stage / "RUNTIME_REQUIREMENTS.txt").write_text(
            "aarch64 64-bit Linux (PocketBeagle 2, Debian 13); image label is not a compatibility guarantee.\n"
            "Applications are fully static; no target application shared libraries required.\n"
            "Require TUN, IPv6 loopback, system D-Bus, spidev and GPIO character devices (/dev/gpiochipN).\n"
            "Use one host role per RCP. Verify device tree overlay, wiring, firmware and frame limits independently.\n"
            + json.dumps(reports, indent=2) + "\n")
        licenses = stage / "LICENSES"
        licenses.mkdir()
        shutil.copy2(ROOT / "LICENSE", licenses / "WFANTUND-LICENSE")
        for source_name, target_name in (("share/dbus-static-source", "dbus-source"),
                                         ("share/libgpiod-source", "libgpiod-source")):
            source_dir = (dbus_prefix if "dbus" in source_name else gpiod_prefix) / source_name
            if not source_dir.is_dir():
                raise ValueError(f"Static dependency prefix must include {source_name} with license/source archive")
            shutil.copytree(source_dir, licenses / target_name)
        # Root launchers reject group/other-writable package paths; normalize modes independent of umask.
        for item in stage.rglob("*"):
            item.chmod(0o755 if item.is_dir() or item.suffix == ".sh" or item.parent.name in {"bin", "sbin"}
                       else 0o644)
        stage.chmod(0o755)
        write_checksums(stage)
        (stage / "SHA256SUMS").chmod(0o644)
        if not args.release:
            # another build may have finished while this one ran: take the next free number now
            destination = build_naming.next_build_dir(output_root, BUILD_PREFIX)
        os.rename(stage, destination)
    print(f"\nBuild completed: {destination}")
    print("Next: scp this folder to the PocketBeagle 2, then cd into it there.")
    print("See boards/pocketbeagle2/POCKETBEAGLE2.md, section 3.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        print(f"PocketBeagle 2 build failed: {error}", file=sys.stderr)
        sys.exit(1)
