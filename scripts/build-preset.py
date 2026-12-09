#!/usr/bin/env python3
"""Compose enabled modular MTMR preset fragments into MTMR's items.json in-place.

Preserves the destination file's inode when updating an existing items.json so
MTMR's O_EVTONLY DispatchSource watcher triggers automatic hot-reload.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from typing import Any

DEFAULT_BASE_DIR = Path(
    os.environ.get("MTMR_TOUCHBAR_DIR", str(Path.home() / ".config" / "mtmr-touchbar"))
)
DEFAULT_MTMR_ITEMS = (
    Path.home() / "Library" / "Application Support" / "MTMR" / "items.json"
)

MODULE_ORDER = [
    ("system", "01-system.json"),
    ("cozyWorld", "02-cozy-world.json"),
    ("appSwitcher", "02-app-switcher.json"),
    ("activeApp", "02-active-app.json"),
    ("shortcuts", "03-shortcuts.json"),
    ("aiAgents", "04-ai-agent.json"),
    ("music", "05-music.json"),
]


def load_json(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def resolve_placeholders(obj: Any, replacements: dict[str, str]) -> Any:
    if isinstance(obj, str):
        out = obj
        for token, value in replacements.items():
            out = out.replace(token, value)
        return out
    if isinstance(obj, list):
        return [resolve_placeholders(x, replacements) for x in obj]
    if isinstance(obj, dict):
        return {k: resolve_placeholders(v, replacements) for k, v in obj.items()}
    return obj


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Compose enabled Cozy MTMR Touch Bar modules into an MTMR items.json file."
    )
    parser.add_argument(
        "--base-dir",
        type=Path,
        default=DEFAULT_BASE_DIR,
        help="Installation base directory (default: $MTMR_TOUCHBAR_DIR or ~/.config/mtmr-touchbar)",
    )
    parser.add_argument(
        "--config",
        type=Path,
        default=None,
        help="Path to config.json (default: <base-dir>/config.json)",
    )
    parser.add_argument(
        "--presets-dir",
        type=Path,
        default=None,
        help="Path to presets directory (default: <base-dir>/presets)",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_MTMR_ITEMS,
        help="Output MTMR items.json path (default: ~/Library/Application Support/MTMR/items.json)",
    )
    parser.add_argument(
        "--backup",
        type=Path,
        default=None,
        help="Safety backup path for existing output (default: <output-dir>/items.default.backup.json)",
    )
    parser.add_argument(
        "--install-home",
        type=str,
        default=str(Path.home()),
        help="Home directory path used to replace __HOME__ placeholders (default: current user home)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate and compose presets without writing any files",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)

    base_dir = args.base_dir.expanduser()
    config_path = (args.config or (base_dir / "config.json")).expanduser()
    presets_dir = (args.presets_dir or (base_dir / "presets")).expanduser()
    output_path = args.output.expanduser()
    backup_path = (
        args.backup or (output_path.parent / "items.default.backup.json")
    ).expanduser()

    if not config_path.exists():
        print(f"ERROR: Missing config file: {config_path}", file=sys.stderr)
        return 1

    config = load_json(config_path)
    modules = config.get("modules", {})
    default_install_dir = str(Path(args.install_home) / ".config" / "mtmr-touchbar")
    replacements = {
        "__HOME__/.config/mtmr-touchbar": str(base_dir)
        if str(base_dir) != default_install_dir
        else default_install_dir,
        "__HOME__": args.install_home,
    }

    left_items: list[Any] = []
    center_items: list[Any] = []
    right_items: list[Any] = []
    enabled_names: list[str] = []

    for key, filename in MODULE_ORDER:
        if not modules.get(key, False):
            continue
        fragment_path = presets_dir / filename
        if not fragment_path.exists():
            print(
                f"WARN: Module '{key}' enabled but missing {fragment_path}",
                file=sys.stderr,
            )
            continue
        fragment = resolve_placeholders(load_json(fragment_path), replacements)
        if not isinstance(fragment, list):
            print(f"ERROR: {fragment_path} must contain a JSON array", file=sys.stderr)
            return 1
        enabled_names.append(key)
        for item in fragment:
            align = item.get("align", "center")
            if align == "left":
                left_items.append(item)
            elif align == "right":
                right_items.append(item)
            else:
                center_items.append(item)

    composed = left_items + center_items + right_items
    rendered = json.dumps(composed, indent=2, ensure_ascii=False) + "\n"

    # Validate round-trip JSON before writing
    json.loads(rendered)

    if args.dry_run:
        print(
            f"[dry-run] Validated MTMR preset ({len(composed)} items) "
            f"from modules: {', '.join(enabled_names) or 'none'}"
        )
        print(f"[dry-run] Target output: {output_path}")
        return 0

    output_path.parent.mkdir(parents=True, exist_ok=True)
    if not backup_path.exists() and output_path.exists():
        backup_path.write_bytes(output_path.read_bytes())
        print(f"Created safety backup: {backup_path}")

    # Write in-place (preserving inode) so MTMR's O_EVTONLY DispatchSource triggers auto-reload.
    with output_path.open("w", encoding="utf-8") as f:
        f.write(rendered)
        f.flush()
        os.fsync(f.fileno())

    print(
        f"Built MTMR preset ({len(composed)} items) "
        f"from modules: {', '.join(enabled_names) or 'none'}"
    )
    print(f"Wrote in-place: {output_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
