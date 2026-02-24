#!/usr/bin/env python3
#spellchecker: ignore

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
    logging.debug("Running git command: %s in %s", shlex.join([GIT_PATH, *command]), cwd)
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


def clone_dep(dep: Dep, my_vendor: Path) -> None:
    dest = my_vendor / dep.name.replace("/", "-")
    if dep.version.startswith("v0.0.0"):
        checkout_tag = dep.version.rsplit("-", 1)[-1]
        logging.info("Checking out sha %s for dependency %s...", checkout_tag, dep.name)
        git_panic("clone", dep.url, str(dest))
        git_panic("checkout", checkout_tag, cwd=dest)
    elif dep.subdir:
        checkout_tag = dep.subdir + "/" + dep.version
        logging.info("Checking out subdir %s at tag %s for dependency %s...", dep.subdir, checkout_tag, dep.name)
        git_panic("clone", "--depth", "1", "--branch", checkout_tag, dep.url, str(dest))
    else:
        checkout_tag = dep.version
        logging.info("Checking out tag %s for dependency %s...", checkout_tag, dep.name)
        git_panic("clone", "--depth", "1", "--branch", checkout_tag, dep.url, str(dest))


def finalize_dep(dep: Dep, my_vendor: Path) -> None:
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

    # # remove all te requires from the root go.mod
    # root_go_mod = dest / "go.mod"
    # if root_go_mod.exists():
    #     with open(root_go_mod) as f:
    #         lines = f.readlines()
    #     with open(root_go_mod, "w") as f:
    #         in_require = False
    #         for line in lines:
    #             if line.startswith("require ("):
    #                 in_require = True
    #                 f.write(line)
    #                 continue
    #             if in_require and line.startswith(")"):
    #                 in_require = False
    #                 f.write(line)
    #                 continue
    #             if not in_require:
    #                 f.write(line)

    # if there is no go.mod in the root, add one with module name dep.name and version v0.0.0-my-vendor
    if not (dest / "go.mod").exists():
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

    # remove vendor from the root of the dep
    vendor_dir = dest / "vendor"
    if vendor_dir.exists():
        logging.info("Removing vendor directory from dependency %s...", dep.name)
        shutil.rmtree(vendor_dir, ignore_errors=True)


DEPS = Path("deps.csv")
ETCD_URL = "https://github.com/etcd-io/etcd"
ETCD_VERSION = "v3.5.22"
WORK = Path("work")

def main() -> None:
    deps = load_deps(DEPS)

    if WORK.exists():
        logging.info("working directory %s already exists", WORK)
        sys.exit(0)

    logging.info("Cloning etcd repository...")
    git_panic("clone", "--depth", "1", "--branch", ETCD_VERSION, ETCD_URL, str(WORK))

    # remove vendor directory
    _vendor = WORK / "vendor"
    if _vendor.exists():
        logging.info("Removing vendor directory...")
        shutil.rmtree(_vendor)

    # make my-vendor directory
    my_vendor = WORK / "my-vendor"
    my_vendor.mkdir()

    # clone dependencies into my-vendor
    with ThreadPoolExecutor() as executor:
        futures = []
        for dep in deps:
            logging.info("Cloning dependency %s...", dep.name)
            futures.append(executor.submit(clone_dep, dep, my_vendor))
        for future in as_completed(futures):
            future.result()

    for dep in deps:
        finalize_dep(dep, my_vendor)

    # preserve the original go.mod
    shutil.copy(WORK / "go.mod", WORK / "go.mod.orig")

    # add a replace directive to the top-level go.mod
    go_mod_path = WORK / "go.mod"
    with open(go_mod_path, "a") as f:
        f.write("\nreplace (\n")
        for dep in deps:
            f.write(f"    {dep.name} => ./my-vendor/{dep.name.replace('/', '-')}\n")
        f.write(")\n")

    # for each dep, replace the version of the existing dep in the go.mod with v0.0.0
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
                        # if dep.name looks like github.com/foo/bar.vX, my-version should be vX.0.0-my-vendor
                        m = re.match(r".*\.v\d+$", dep.name)
                        if m:
                            my_version = "v" + dep.version.lstrip("v").split(".")[0] + ".0.0-my-vendor"
                        # same for github.com/foo/bar/vX
                        m = re.match(r".*/v\d+$", dep.name)
                        if m:
                            my_version = "v" + dep.version.lstrip("v").split(".")[0] + ".0.0-my-vendor"
                        line = "    " + dep.name + " " + my_version + "\n"
                        replaced = True
                        break
                if not replaced:
                    logging.warning("Could not find dependency %s in go.mod require block.", line.strip())
            f.write(line)
    
    




# require (
# 	github.com/bgentry/speakeasy v0.1.0
# 	github.com/dustin/go-humanize v1.0.0
# 	github.com/spf13/cobra v1.1.3
# 	go.etcd.io/bbolt v1.3.11
# 	go.etcd.io/etcd/api/v3 v3.5.22
# 	go.etcd.io/etcd/client/pkg/v3 v3.5.22
# 	go.etcd.io/etcd/client/v2 v2.305.22
# 	go.etcd.io/etcd/client/v3 v3.5.22
# 	go.etcd.io/etcd/etcdctl/v3 v3.5.22
# 	go.etcd.io/etcd/etcdutl/v3 v3.5.22
# 	go.etcd.io/etcd/pkg/v3 v3.5.22
# 	go.etcd.io/etcd/raft/v3 v3.5.22
# 	go.etcd.io/etcd/server/v3 v3.5.22
# 	go.etcd.io/etcd/tests/v3 v3.5.22
# 	go.uber.org/zap v1.17.0
# 	golang.org/x/time v0.0.0-20210220033141-f8bda1e9f3ba
# 	google.golang.org/grpc v1.71.1
# 	gopkg.in/cheggaaa/pb.v1 v1.0.28
# )

# require (
# 	github.com/beorn7/perks v1.0.1 // indirect
# 	github.com/cenkalti/backoff/v4 v4.2.1 // indirect
# 	github.com/cespare/xxhash/v2 v2.3.0 // indirect
# 	github.com/coreos/go-semver v0.3.0 // indirect
# 	github.com/coreos/go-systemd/v22 v22.3.2 // indirect
# 	github.com/go-logr/logr v1.4.2 // indirect
# 	github.com/go-logr/stdr v1.2.2 // indirect
# 	github.com/gogo/protobuf v1.3.2 // indirect
# 	github.com/golang-jwt/jwt/v4 v4.5.2 // indirect
# 	github.com/golang/groupcache v0.0.0-20210331224755-41bb18bfe9da // indirect
# 	github.com/golang/protobuf v1.5.4 // indirect
# 	github.com/google/btree v1.0.1 // indirect
# 	github.com/google/uuid v1.6.0 // indirect
# 	github.com/gorilla/websocket v1.4.2 // indirect
# 	github.com/grpc-ecosystem/go-grpc-middleware v1.3.0 // indirect
# 	github.com/grpc-ecosystem/go-grpc-prometheus v1.2.0 // indirect
# 	github.com/grpc-ecosystem/grpc-gateway v1.16.0 // indirect

if __name__ == "__main__":

    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

    try:
        import colorlog
        handler = colorlog.StreamHandler()
        handler.setFormatter(colorlog.ColoredFormatter("%(log_color)s%(levelname)s: %(message)s"))
        logging.getLogger().handlers = [handler]
    except ImportError:
        pass
    main()
