#!/usr/bin/env python3
"""Render README screenshots from the current views with sample data."""
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]

with tempfile.TemporaryDirectory(prefix="mileage-screenshots-") as scratch:
    package = Path(scratch)
    target = package / "Sources" / "Screenshots"
    target.mkdir(parents=True)
    shutil.copytree(ROOT / "Sources" / "MileageCore", package / "Sources" / "MileageCore")

    shutil.copytree(ROOT / "Sources" / "Mileage" / "Dividers", target / "Dividers")
    shutil.copytree(ROOT / "Sources" / "Mileage" / "Brand", target / "Brand")
    shutil.copytree(Path(__file__).with_name("Controls"), target / "Controls")

    # Copy the actual views. The fixture store replaces credential discovery and polling.
    views = [ROOT / "Sources" / "Mileage" / name for name in ("PopoverView.swift", "SeverityColor.swift", "WindowStyle.swift", "MileageBrand.swift")]
    views.extend(sorted((ROOT / "Sources" / "Mileage" / "Accounts").glob("*.swift")))
    for path in views:
        shutil.copyfile(path, target / path.name)
    shutil.copyfile(Path(__file__).with_name("Fixtures.swift"), target / "main.swift")

    (package / "Package.swift").write_text('''// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MileageScreenshots",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MileageCore"),
        .executableTarget(name: "Screenshots", dependencies: ["MileageCore"],
                          resources: [.process("Dividers"), .process("Controls"), .process("Brand")],
                          swiftSettings: [.define("MILEAGE_OFFSCREEN")]),
    ]
)
''')
    subprocess.run([
        "swift", "run", "--package-path", str(package),
        "--scratch-path", str(package / ".build"),
        "Screenshots", str(ROOT / "docs" / "images"),
    ], check=True)
