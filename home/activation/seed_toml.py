"""Add missing application defaults without taking ownership of user settings."""

import json
import os
import stat
import sys
import tomllib
from pathlib import Path
from tempfile import NamedTemporaryFile

import tomlkit


def fill_missing(table, defaults: dict) -> None:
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


def seed(path: Path, defaults: dict) -> None:
    """Update a writable TOML file atomically, preserving comments and permissions.

    Args:
        path: Application config path. Externally managed links are left alone.
        defaults: Keys to supply only when absent.

    Raises:
        ValueError: The original or updated document is invalid.
        OSError: The directory or file cannot be read or written.
    """
    if path.is_symlink() or (path.exists() and not os.access(path, os.W_OK)):
        print(f"Skipping externally managed config {path}", file=sys.stderr)
        return

    path.parent.mkdir(parents=True, exist_ok=True)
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
    try:
        seed(Path(sys.argv[1]), json.loads(sys.argv[2]))
    except ValueError as error:
        sys.exit(f"Cannot seed {sys.argv[1]}: {error}")
