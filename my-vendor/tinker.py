#!/usr/bin/env python3
# spellchecker: ignore

"""
builds etcd using custom vendoring
"""

import csv
import subprocess as sub
import logging
import os
import shlex
from pathlib import Path
import signal
import shutil
import tempfile
import dataclasses
from concurrent.futures import ThreadPoolExecutor, as_completed
import re
import sys

GIT_PATH = os.environ.get("GIT_PATH", "git")


class GitError(Exception):
    pass


def git(
    *command: str,
    cwd: "str | Path | None" = None,
) -> "tuple[str | None, str | None]":
    """Run a git command and return the output."""
    stderr = sub.PIPE  # cap stderr and log on errors
    cwd = Path.cwd() if cwd is None else Path(cwd)
    logging.debug(
        "Running git command: %s in %s", shlex.join([GIT_PATH, *command]), cwd
    )
    env = os.environ.copy()
    try:
        out = sub.check_output(
            [GIT_PATH, *command],
            cwd=str(cwd),
            stderr=stderr,
            env=env,
        )
        return out.decode("utf-8").strip(), None
    except sub.CalledProcessError as e:
        if e.returncode == -signal.SIGINT:
            raise KeyboardInterrupt("Interrupted during git command") from None
        stderr_str = e.stderr.decode("utf-8").strip() if e.stderr else ""
        return None, stderr_str


def git_panic(
    *command: str,
    cwd: "str | Path | None" = None,
) -> str:
    """Run a git command and exit on error."""
    out, err = git(*command, cwd=cwd)
    if err:
        logging.critical("Git command which must succeed failed.")
        logging.critical("Git command: %s", shlex.join([GIT_PATH, *command]))
        logging.critical("Error: %s", err)
        raise GitError(err)
    assert out is not None
    return out


@dataclasses.dataclass
class Dep:
    name: str
    version: str
    url: str
    subdir: str | None


def load_deps(path: Path) -> list[Dep]:
    deps = []
    with open(path) as f:
        reader = csv.DictReader(f)
        for row in reader:
            dep = Dep(
                name=row["name"],
                version=row["version"],
                url=row["repository"],
                subdir=row["subdirectory"] or None,
            )
            deps.append(dep)

    # make sure all the deps have unique names
    names = set()
    for dep in deps:
        if dep.name in names:
            logging.critical("Duplicate dependency name: %s", dep.name)
            sys.exit(1)
        names.add(dep.name)

    if len(deps) == 0:
        logging.warning("No dependencies found in %s", path)

    return deps


def maybe_to_sha(version: str) -> str | None:
    if not version.count("-") == 2:
        return None
    prefix, _, sha = version.rsplit("-", 2)
    # prefix should look like a version
    if not re.match(r"^v\d+\.\d+\.\d+$", prefix):
        return None
    return sha


def clone_dep(dep: Dep, my_vendor: Path) -> None:
    dest = my_vendor / dep.name.replace("/", "-")
    sha = maybe_to_sha(dep.version)
    if sha:
        logging.info("Checking out sha %s for dependency %s...", sha, dep.name)
        git_panic("clone", dep.url, str(dest))
        git_panic("checkout", sha, cwd=dest)
    elif dep.subdir:
        checkout_tag = dep.subdir + "/" + dep.version
        logging.info(
            "Checking out subdir %s at tag %s for dependency %s...",
            dep.subdir,
            checkout_tag,
            dep.name,
        )
        git_panic("clone", "--depth", "1", "--branch", checkout_tag, dep.url, str(dest))
    else:
        checkout_tag = dep.version
        logging.info("Checking out tag %s for dependency %s...", checkout_tag, dep.name)
        git_panic("clone", "--depth", "1", "--branch", checkout_tag, dep.url, str(dest))

    # remove .git directory
    git_dir = dest / ".git"
    if git_dir.exists():
        logging.info("Removing .git directory from dependency %s...", dep.name)
        shutil.rmtree(git_dir)


def finalize_dep(
    dep: Dep, my_vendor: Path, patch_go_version: str | None = None
) -> None:
    dest = my_vendor / dep.name.replace("/", "-")
    if dep.subdir:
        # move subdir to dest
        logging.info("Moving subdir %s to %s...", dep.subdir, dest)
        with tempfile.TemporaryDirectory() as tmpdir:
            tmpdir_path = Path(tmpdir)
            shutil.move(dest / dep.subdir, tmpdir_path / dep.name.replace("/", "-"))
            shutil.rmtree(dest)
            shutil.move(tmpdir_path / dep.name.replace("/", "-"), dest)

    # crawl through the subdirs and remove any subtrees which have go.mod
    to_remove = []
    for root, dirs, files in os.walk(dest):
        if "go.mod" in files:
            path = Path(root)
            if path != dest:
                to_remove.append(path)
    for path in to_remove:
        logging.info("Removing subtree %s which contains go.mod...", path)
        shutil.rmtree(path, ignore_errors=True)

    # remove go.mod if it exists
    go_mod = dest / "go.mod"
    if go_mod.exists():
        logging.info("Removing go.mod from dependency %s...", dep.name)
        go_mod.unlink()

    # if there is no go.mod in the root, add one with module name dep.name and version v0.0.0-my-vendor
    logging.info("Adding go.mod for dependency %s...", dep.name)
    module_name = dep.name
    if (
        dep.name.endswith("/v2")
        or dep.name.endswith("/v3")
        or re.match(r".*\.v\d+$", dep.name)
    ):
        module_name = dep.name.rsplit("/", 1)[0]
    with open(dest / "go.mod", "w") as f:
        f.write(f"module {module_name}\n\n")
        if patch_go_version:
            f.write(f"go {patch_go_version}\n\n")

    # remove vendor from the root of the dep
    vendor_dir = dest / "vendor"
    if vendor_dir.exists():
        logging.info("Removing vendor directory from dependency %s...", dep.name)
        shutil.rmtree(vendor_dir, ignore_errors=True)

    # remove go.sum if it exists
    go_sum = dest / "go.sum"
    if go_sum.exists():
        logging.info("Removing go.sum from dependency %s...", dep.name)
        go_sum.unlink()


def patch_go_mod_with_local_deps(
    work: Path, deps: list[Dep], my_vendor_root: Path
) -> None:
    go_mod_path = work / "go.mod"
    with open(go_mod_path, "a") as f:
        f.write("\nreplace (\n")
        for dep in deps:
            vendor_dest = my_vendor_root / dep.name.replace("/", "-")
            rel_path = os.path.relpath(vendor_dest, start=work)
            rel_path = Path(rel_path).as_posix()
            if not rel_path.startswith("."):
                rel_path = "./" + rel_path
            f.write(f"    {dep.name} => {rel_path}\n")
        f.write(")\n")

    with open(go_mod_path) as f:
        lines = f.readlines()

    in_require = False
    with open(go_mod_path, "w") as f:
        for line in lines:
            if line.startswith("require ("):
                in_require = True
                f.write(line)
                continue
            if in_require and line.startswith(")"):
                in_require = False
                f.write(line)
                continue
            if in_require:
                replaced = False
                for dep in deps:
                    if line.strip().startswith(dep.name + " "):
                        my_version = "v0.0.0-my-vendor"
                        m = re.match(r".*\.v\d+$", dep.name)
                        if m:
                            my_version = (
                                "v"
                                + dep.version.lstrip("v").split(".")[0]
                                + ".0.0-my-vendor"
                            )
                        m = re.match(r".*/v\d+$", dep.name)
                        if m:
                            my_version = (
                                "v"
                                + dep.version.lstrip("v").split(".")[0]
                                + ".0.0-my-vendor"
                            )
                        line = "    " + dep.name + " " + my_version + "\n"
                        replaced = True
                        break
                if not replaced:
                    logging.warning(
                        "Could not find dependency %s in go.mod require block.",
                        line.strip(),
                    )
            f.write(line)


DEPS = Path("deps.csv")
ETCD_URL = "https://github.com/etcd-io/etcd"
ETCD_VERSION = "v3.5.22"
WORK = Path("work")
SUBDIRS_TO_PATCH = [
    "api",
    "client/pkg",
    "client/v2",
    "client/v3",
    "etcdctl",
    "etcdutl",
    "pkg",
    "raft",
    "server",
    "tests",
    "tools/mod",
]


def main() -> None:
    deps = load_deps(DEPS)

    if WORK.exists():
        logging.info("working directory %s already exists", WORK)
        sys.exit(0)

    logging.info("Cloning etcd repository...")
    git_panic("clone", "--depth", "1", "--branch", ETCD_VERSION, ETCD_URL, str(WORK))

    # remove .git directory
    git_dir = WORK / ".git"
    if git_dir.exists():
        logging.info("Removing .git directory...")
        shutil.rmtree(git_dir)

    # remove vendor directory
    _vendor = WORK / "vendor"
    if _vendor.exists():
        logging.info("Removing vendor directory...")
        shutil.rmtree(_vendor)

    # make my-vendor directory
    my_vendor = WORK / "my-vendor"
    my_vendor.mkdir()

    # read top-level 'go' directive from go.mod and add it to the deps if it exists
    go_mod_path = WORK / "go.mod"
    if go_mod_path.exists():
        with open(go_mod_path) as f:
            for line in f:
                if line.startswith("go "):
                    go_version = line.strip().split()[1]
                    logging.info(
                        "Found Go version %s in root go.mod, adding it to deps...",
                        go_version,
                    )
                    break

    logging.info("top-level go version: %s", go_version)

    # clone dependencies into my-vendor
    with ThreadPoolExecutor() as executor:
        futures = []
        for dep in deps:
            logging.info("Cloning dependency %s...", dep.name)
            futures.append(executor.submit(clone_dep, dep, my_vendor))
        for future in as_completed(futures):
            future.result()

    for dep in deps:
        finalize_dep(dep, my_vendor, patch_go_version=go_version)

    # preserve the original go.mod
    shutil.copy(WORK / "go.mod", WORK / "go.mod.orig")

    patch_go_mod_with_local_deps(WORK, deps, my_vendor)

    # patch subdirs
    for subdir in SUBDIRS_TO_PATCH:
        subdir_path = WORK / subdir
        if not subdir_path.exists():
            logging.warning("Subdir %s does not exist, skipping patching.", subdir)
            continue
        patch_go_mod_with_local_deps(subdir_path, deps, my_vendor)

    # remove go.sum if it exists
    go_sum = WORK / "go.sum"
    if go_sum.exists():
        logging.info("Removing go.sum from root directory...")

    for subdir in SUBDIRS_TO_PATCH:
        go_sum = WORK / subdir / "go.sum"
        if go_sum.exists():
            logging.info("Removing go.sum from subdir %s...", subdir)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

    try:
        import colorlog

        handler = colorlog.StreamHandler()
        handler.setFormatter(
            colorlog.ColoredFormatter("%(log_color)s%(levelname)s: %(message)s")
        )
        logging.getLogger().handlers = [handler]
    except ImportError:
        pass
    main()
