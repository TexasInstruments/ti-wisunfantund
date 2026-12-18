"""Names of the build folders of the BeagleBone Black and PocketBeagle 2 builds.

A build folder is called  <prefix>-<N>  for example  beagleboneblack-build-1.  N is one more than the
highest number that is already in use in the output directory, and 1 when there is none. So the numbers
go up as you build, and start again at 1 once every build folder has been deleted.

Only folders whose whole name is  <prefix>-<digits>  are counted. Other entries of the output directory
(compile-*, package-*, dependencies, builds named with --release) are ignored.
"""

import re
from pathlib import Path


def used_numbers(output_root, prefix):
    """Numbers of the build folders that exist in output_root."""
    root = Path(output_root)
    if not root.is_dir():
        return []
    pattern = re.compile(re.escape(prefix) + r"-([0-9]+)")
    return sorted(int(m.group(1)) for item in root.iterdir()
                  if item.is_dir() and (m := pattern.fullmatch(item.name)))


def next_build_dir(output_root, prefix):
    """Path of the next build folder: highest used number + 1, or 1 when there is none."""
    numbers = used_numbers(output_root, prefix)
    return Path(output_root) / f"{prefix}-{(numbers[-1] + 1) if numbers else 1}"
