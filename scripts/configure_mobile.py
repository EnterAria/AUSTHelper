"""Configure an unsigned AUST Helper package locally before signing."""

import argparse
from pathlib import Path
import plistlib
import re
import shutil
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


CONFIG = Path(__file__).resolve().parents[1] / "common/core/src/main/ets/LocalJwConfig.ets"
PLIST = "Payload/AUSTHelper.app/Info.plist"
SETTING = "AUSTMobileJwKey"
ASSET = "assets/aust-jw.txt"


def read_key(config: Path) -> str:
    match = re.search(
        r"""(?m)^\s*export\s+const\s+MOBILE_JW_DEFAULT_SECRET\s*(?::\s*string)?\s*=\s*['"]([^'"\r\n]+)['"]""",
        config.read_text(encoding="utf-8-sig"),
    )
    if not match or not match[1].strip():
        raise SystemExit("LocalJwConfig.ets 缺少有效的教务接口配置。")
    return match[1].strip()


def configure_ios(package: Path, temp: Path, key: str) -> None:
    with ZipFile(package) as source:
        info = plistlib.loads(source.read(PLIST))
        if info.get(SETTING) != "":
            raise SystemExit("请使用支持教务配置的空白 IPA。")
        if any("/_CodeSignature/" in name or name.endswith("/embedded.mobileprovision")
               for name in source.namelist()):
            raise SystemExit("请在签名前配置 IPA。")
        info[SETTING] = key
        with ZipFile(temp, "w") as target:
            for entry in source.infolist():
                data = source.read(entry)
                if entry.filename == PLIST:
                    data = plistlib.dumps(info, fmt=plistlib.FMT_BINARY)
                target.writestr(entry, data)


def configure_android(package: Path, temp: Path, key: str) -> None:
    # Appending a compressed asset preserves all existing native library offsets.
    shutil.copyfile(package, temp)
    with ZipFile(temp, "a") as target:
        if "AndroidManifest.xml" not in target.namelist() or ASSET in target.namelist():
            raise SystemExit("请使用未配置的 Android 构建产物。")
        target.writestr(ASSET, key.encode("utf-8"), compress_type=ZIP_DEFLATED)


def configure(package: Path, directory: Path, config: Path) -> Path:
    output = directory / package.name
    if output.resolve() == package.resolve():
        raise SystemExit("请选择独立的输出目录。")
    key = read_key(config)
    directory.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=directory) as tmp:
        temp = Path(tmp) / package.name
        if package.name in ("AUSTHelper.ipa", "AUSTHelper-Widgets.ipa"):
            configure_ios(package, temp, key)
        elif package.name == "AUSTHelper-unsigned.apk":
            configure_android(package, temp, key)
        else:
            raise SystemExit("请选择安理助手未签名的 IPA 或 APK。")
        temp.replace(output)
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--config", type=Path, default=CONFIG)
    args = parser.parse_args()
    print(configure(args.package, args.directory, args.config))
