"""Wi-SUN stack sources for the BeagleBone Black and PocketBeagle 2 builds.

Both board build scripts use the ti-wisun-nanostack git submodule directly, in its own layout.
There is no SDK to download, no --sdk option and no symbolic-link view.

    third_party/ti-wisun-nanostack/
        nanostack/    frameworks/    mbedtls/    source/ti/

The cc13xx and Docker builds are separate and unchanged: they still use WISUN_SDK_ROOT.
"""

import os
import subprocess
from pathlib import Path

SUBMODULE = Path("third_party/ti-wisun-nanostack")

# Files the host needs. A missing one means the submodule is empty or at the wrong commit.
REQUIRED_FILES = (
    "source/ti/ti_wisunfan/rcp/rcp_host.c",
    "source/ti/ti_wisunfan/rcp/rcp_types.h",
    "source/ti/ti_wisunfan/apps/common/include/phy_profile.h",
    "source/ti/ti_wisunfan/ncp_interface/src/ncp/ncp_base_mtd.cpp",
    "mbedtls/src/aes.c",
    "nanostack/sal-stack-nanostack/nanostack/mac_api.h",
)

INIT_HINT = "Fetch it with:  git submodule update --init third_party/ti-wisun-nanostack"


def _git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True, check=False)


def nanostack_root(repo_root, override=None):
    """Directory of the ti-wisun-nanostack sources, checked. Raises ValueError with the fix."""
    path = Path(override).resolve() if override else (Path(repo_root) / SUBMODULE).resolve()
    if not path.is_dir() or not any(path.iterdir()):
        raise ValueError(f"The ti-wisun-nanostack sources are missing: {path} is empty or absent. {INIT_HINT}")
    for suffix in REQUIRED_FILES:
        if not (path / suffix).is_file():
            raise ValueError(f"ti-wisun-nanostack is incomplete: {path / suffix} is missing. "
                             f"The submodule may be at the wrong commit. {INIT_HINT}")
    notifications = (path / "source/ti/ti_wisunfan/ncp_interface/src/ncp/ncp_base_mtd.cpp").read_text()
    if any(symbol not in notifications for symbol in ("ncp_notify_tcp_rx", "ncp_notify_tcp_event")):
        raise ValueError("ti-wisun-nanostack is incompatible with this host: the NCP TCP notifications are missing. "
                         f"Update the submodule to the commit this repository records. {INIT_HINT}")
    if "ofdm_option" not in (path / "source/ti/ti_wisunfan/rcp/rcp_types.h").read_text():
        raise ValueError("ti-wisun-nanostack has no SUN OFDM changes (ofdm_option is missing in rcp_types.h). "
                         f"Update the submodule to the commit this repository records. {INIT_HINT}")
    return path


def phy_profile_names(root):
    """Profile names that `wfanctl set NCP:PhyProfile` accepts, read from phy_profile.h."""
    import re
    text = (root / "source/ti/ti_wisunfan/apps/common/include/phy_profile.h").read_text()
    names = ["fsk"] + re.findall(r'"(ofdm-o[0-9]+-mcs[0-9]+)"', text)
    return list(dict.fromkeys(names))


def source_files(directory):
    """Source files under directory in a stable order."""
    found = []
    for base, _dirs, names in os.walk(directory, followlinks=True):
        found.extend(Path(base) / name for name in names)
    return sorted(found)


def revision(root):
    """What was built: the commit of the sources, and whether tracked files differ from it."""
    head = _git(root, "rev-parse", "HEAD")
    if head.returncode != 0:
        return {"commit": "unknown (not a git checkout)", "dirty": None}
    dirty = bool(_git(root, "status", "--porcelain", "--untracked-files=no").stdout.strip())
    return {"commit": head.stdout.strip(), "dirty": dirty}
