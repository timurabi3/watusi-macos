#!/usr/bin/env python3
"""Audit replacement signing and capabilities without changing or launching an app."""

import argparse
from pathlib import Path
import plistlib
import subprocess
import sys


RECIPE = Path(__file__).with_name("entitlements.plist")
IDENTITY_ENTITLEMENTS = {
    "application-identifier",
    "com.apple.application-identifier",
    "com.apple.developer.team-identifier",
    "keychain-access-groups",
    "com.apple.security.application-groups",
}
SERVICE_ENTITLEMENTS = {
    "aps-environment",
    "com.apple.developer.aps-environment",
    "com.apple.developer.icloud-container-identifiers",
    "com.apple.developer.icloud-services",
    "com.apple.developer.ubiquity-container-identifiers",
    "com.apple.security.app-sandbox",
}


def entitlements(app):
    signature = subprocess.run(
        ["/usr/bin/codesign", "-d", "--entitlements", ":-", str(app)],
        check=True,
        capture_output=True,
    )
    return plistlib.loads(signature.stdout)


def compare_candidate(reference, candidate, installed):
    subprocess.run(
        ["/usr/bin/codesign", "--verify", "--strict", str(reference)],
        check=True,
        capture_output=True,
    )
    requirements = subprocess.run(
        ["/usr/bin/codesign", "-d", "-r-", str(reference)],
        check=True,
        capture_output=True,
        text=True,
    )
    requirement = next(
        (line.removeprefix("designated => ") for line in
         (requirements.stdout + "\n" + requirements.stderr).splitlines()
         if line.startswith("designated => ")),
        None,
    )
    if not requirement:
        raise ValueError("the reference app has no readable designated requirement")

    verification = subprocess.run(
        ["/usr/bin/codesign", "--verify", "--deep", "--strict",
         "-R", "=" + requirement, str(candidate)],
        capture_output=True,
    )
    if verification.returncode != 0:
        print("Candidate fails strict signature verification against the installed identity.", file=sys.stderr)
        return 1

    candidate_entitlements = entitlements(candidate)
    changed = sorted(name for name in installed.keys() | candidate_entitlements.keys()
                     if installed.get(name) != candidate_entitlements.get(name))
    if changed:
        print("Candidate differs in these entitlement keys:", file=sys.stderr)
        for name in changed:
            print(f"  {name}", file=sys.stderr)
        return 1

    contents = candidate / "Contents"
    library = contents / "Frameworks" / "libwatusimac.dylib"
    if not library.is_file():
        print("Candidate retains the signed identity but has no embedded Watusi library.", file=sys.stderr)
        return 1

    info = plistlib.loads((contents / "Info.plist").read_bytes())
    executable = info.get("CFBundleExecutable")
    if not executable or Path(executable).name != executable:
        raise ValueError("the candidate bundle has an invalid executable name")
    linked = subprocess.run(
        ["/usr/bin/otool", "-arch", "arm64", "-L", str(contents / "MacOS" / executable)],
        check=True,
        capture_output=True,
        text=True,
    )
    load_path = "@executable_path/../Frameworks/libwatusimac.dylib"
    if not any(line.strip().startswith(load_path + " ") for line in linked.stdout.splitlines()):
        print("Candidate arm64 executable does not link the embedded Watusi library.", file=sys.stderr)
        return 1

    print("Candidate passed static signature, entitlement and arm64 load checks.")
    print("Live launch, account access, messaging and in-app settings still require validation.")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, nargs="?", default=Path("/Applications/WhatsApp.app"))
    parser.add_argument("--candidate", type=Path, help="audit a signed replacement bundle without launching it")
    args = parser.parse_args()
    try:
        info = plistlib.loads((args.app / "Contents" / "Info.plist").read_bytes())
        installed = entitlements(args.app)
        version = info.get("CFBundleShortVersionString", "unknown version")
        build = info.get("CFBundleVersion", "unknown build")
        print(f"{info.get('CFBundleIdentifier', args.app.name)} {version} ({build})", flush=True)
        if args.candidate is not None:
            return compare_candidate(args.app, args.candidate, installed)
        recipe = plistlib.loads(RECIPE.read_bytes())
    except (OSError, subprocess.CalledProcessError, plistlib.InvalidFileException, ValueError) as error:
        print(f"Cannot audit the app signature: {error}", file=sys.stderr)
        return 2

    changed = sorted(
        name for name in installed.keys() & (IDENTITY_ENTITLEMENTS | SERVICE_ENTITLEMENTS)
        if installed[name] != recipe.get(name)
    )
    if changed:
        print("The bundled ad-hoc signing recipe would change these signed capabilities:")
        for name in changed:
            print(f"  {name}")
        print("This recipe cannot preserve the installed app's signed identity and capabilities.", file=sys.stderr)
        return 1

    print("No changes to the checked entitlement keys. This comparison does not verify launch or sign-in.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
