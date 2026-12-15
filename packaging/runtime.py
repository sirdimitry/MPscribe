"""Copy a relocatable uv-managed CPython and its isolated packages into a fresh bundle."""
import shutil
import subprocess
import sys
from pathlib import Path

target = Path(sys.argv[1])
base = Path(sys.base_prefix)
version = f"python{sys.version_info.major}.{sys.version_info.minor}"
if version != "python3.12" or not (base / "lib/libpython3.12.dylib").is_file():
    sys.exit("Run setup.sh with uv-managed CPython 3.12 first.")

(target / "bin").mkdir(parents=True)
(target / "lib").mkdir()
shutil.copy2(base / "bin" / version, target / "bin/python")
shutil.copy2(base / "lib/libpython3.12.dylib", target / "lib")
shutil.copytree(base / "lib" / version, target / "lib" / version,
                ignore=shutil.ignore_patterns("__pycache__", "site-packages", "*.pyc", ".DS_Store"))
packages = Path(sys.prefix) / "lib" / version / "site-packages"
shutil.copytree(packages, target / "lib" / version / "site-packages",
                ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".DS_Store",
                                              "torch", "torch-*.dist-info", "torchgen", "functorch",
                                              "sympy", "sympy-*.dist-info", "mpmath", "mpmath-*.dist-info",
                                              "networkx", "networkx-*.dist-info", "torch_whisper.py",
                                              "tests", "idlelib", "tkinter", "turtledemo",
                                              "mlx", "mlx-*.dist-info", "mlx_metal-*.dist-info", "ffmpeg-macos-*", "_virtualenv.*", "direct_url.json"))
license_file = base / "LICENSE"
if license_file.exists():
    shutil.copy2(license_file, target)

for package in Path(sys.argv[2]).glob("mlx*"):
    if package.is_dir():
        shutil.copytree(package, target / "lib" / version / "site-packages" / package.name,
                        ignore=shutil.ignore_patterns("direct_url.json", "__pycache__", "*.pyc"))

# Keep the build machine's prefix out of redistributed Python metadata.
for config in (target / "lib" / version).glob("_sysconfigdata_*.py"):
    config.write_text(config.read_text().replace(str(base), "/usr/local"))
library = target / "lib/libpython3.12.dylib"
subprocess.run(["install_name_tool", "-id", "@rpath/" + library.name, library], check=True)
subprocess.run(["codesign", "--force", "--sign", "-", library], check=True)
