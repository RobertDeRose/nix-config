"""Add missing application defaults without taking ownership of user settings.

Usage: seed_toml.py PATH JSON [--lock]
"""

import argparse
import fcntl
import json
import os
import stat
import sys
import tomllib
from collections.abc import Mapping, MutableMapping
from contextlib import ExitStack
from pathlib import Path
from tempfile import NamedTemporaryFile
from typing import Any

import tomlkit


def fill_missing(table: MutableMapping[str, Any], defaults: Mapping[str, Any]) -> None:
    """Insert missing values in their original table, including inline tables.

    Args:
        table: Mutable TOML document or table to update.
        defaults: Nested mapping of application defaults.
    """
    for key, value in defaults.items():
        if key not in table:
            table[key] = value
        elif isinstance(value, dict) and isinstance(table[key], dict):
            fill_missing(table[key], value)


def _skip_external(path: Path) -> bool:
    """Warn about a config that something else manages.

    Args:
        path: Application config path.

    Returns:
        Whether activation must leave the config alone, because it is a link
        or a read-only file.
    """
    if path.is_symlink() or (path.exists() and not os.access(path, os.W_OK)):
        print(f"Skipping externally managed config {path}", file=sys.stderr)
        return True
    return False


def seed(path: Path, defaults: Mapping[str, Any], *, lock: bool = False) -> None:
    """Update a writable TOML file atomically, preserving comments and permissions.

    Args:
        path: Application config path. Externally managed links are left alone.
        defaults: Keys to supply only when absent.
        lock: Hold the sibling .lock file that the application also locks.

    Raises:
        ValueError: The original or updated document is invalid.
        OSError: The directory or file cannot be read or written.
    """
    if _skip_external(path):
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with ExitStack() as stack:
        if lock:
            # Writers replace the config inode, so lock the stable sibling.
            lock_path = path.with_name(path.name + ".lock")
            guard = stack.enter_context(lock_path.open("a+b"))
            fcntl.flock(guard, fcntl.LOCK_EX)
            # A writer may have replaced the file while we waited.
            if _skip_external(path):
                return
        _seed_file(path, defaults)


def _seed_file(path: Path, defaults: Mapping[str, Any]) -> None:
    """Read and replace the config while the caller holds any required lock.

    Args:
        path: Writable config path, which may not exist yet.
        defaults: Keys to supply only when absent.

    Raises:
        ValueError: The original or updated document is invalid.
        OSError: The file cannot be read or replaced.
    """
    original = path.read_bytes() if path.exists() else b""
    document = tomlkit.parse(original.decode("utf-8"))
    fill_missing(document, defaults)
    updated = document.as_string()
    if updated.encode("utf-8") == original:
        return

    # Validate before opening a replacement, even when the input was empty.
    tomllib.loads(updated)
    with NamedTemporaryFile(dir=path.parent, delete_on_close=False) as temp:
        temp.write(updated.encode("utf-8"))
        temp.close()
        if path.exists():
            os.chmod(temp.name, stat.S_IMODE(path.stat().st_mode))
        os.replace(temp.name, path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("path", type=Path)
    parser.add_argument("defaults", type=json.loads)
    parser.add_argument(
        "--lock", action="store_true", help="Hold the sibling .lock file"
    )
    args = parser.parse_args()
    try:
        seed(args.path, args.defaults, lock=args.lock)
    except (OSError, ValueError) as error:
        sys.exit(f"Cannot seed {args.path}: {error}")
