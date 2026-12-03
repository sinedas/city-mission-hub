#!/usr/bin/env python3
"""Compare a repo's working files with its remote branch, and optionally take the remote.

Usage:
  sync_remote.py <repo> [--branch <name>] [--no-fetch]   compare only, changes nothing
  sync_remote.py <repo> [--branch <name>] --align        if the files match, point the local
                                                         branch at the remote (files untouched)

Exit: 0 files match the remote, 3 they differ, 4 --align refused, 1 error.
"""
import argparse
import os
import subprocess
import sys

LIST_LIMIT = 40


def git(repo, *args, check=True, input_bytes=None):
    result = subprocess.run(["git", "-C", repo, *args], capture_output=True, input=input_bytes)
    if check and result.returncode != 0:
        sys.exit(f"git {' '.join(args)} failed: {result.stderr.decode().strip()}")
    return result


def out(repo, *args, check=True):
    return git(repo, *args, check=check).stdout.decode().strip()


def current_branch(repo):
    name = out(repo, "symbolic-ref", "--short", "-q", "HEAD", check=False)
    if name:
        return name
    default = out(repo, "symbolic-ref", "--short", "-q", "refs/remotes/origin/HEAD", check=False)
    return default.split("/", 1)[1] if default else "main"


def remote_tree(repo, ref):
    tree = {}
    raw = git(repo, "ls-tree", "-r", "-z", ref).stdout.decode()
    for entry in filter(None, raw.split("\0")):
        meta, path = entry.split("\t", 1)
        mode, kind, sha = meta.split()
        tree[path] = (mode, kind, sha)
    return tree


def local_files(repo):
    raw = git(repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard").stdout.decode()
    return {path for path in filter(None, raw.split("\0")) if os.path.lexists(os.path.join(repo, path))}


def local_blobs(repo, paths):
    """Blob id and mode of each local path, as git would store it."""
    result = {}
    regular = [p for p in paths if not os.path.islink(os.path.join(repo, p))]
    if regular:
        shas = git(repo, "hash-object", "--stdin-paths", input_bytes="\n".join(regular).encode()).stdout.decode().split()
        for path, sha in zip(regular, shas):
            mode = "100755" if os.access(os.path.join(repo, path), os.X_OK) else "100644"
            result[path] = (mode, sha)
    for path in paths:
        full = os.path.join(repo, path)
        if os.path.islink(full):
            sha = git(repo, "hash-object", "--stdin", input_bytes=os.readlink(full).encode()).stdout.decode().strip()
            result[path] = ("120000", sha)
    return result


def show(title, items):
    if not items:
        return
    print(f"{title} ({len(items)}):")
    for item in items[:LIST_LIMIT]:
        print(f"  {item}")
    if len(items) > LIST_LIMIT:
        print(f"  … {len(items) - LIST_LIMIT} more")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("repo")
    parser.add_argument("--branch")
    parser.add_argument("--no-fetch", action="store_true")
    parser.add_argument("--align", action="store_true")
    args = parser.parse_args()
    repo = out(os.path.abspath(args.repo), "rev-parse", "--show-toplevel")

    branch = args.branch or current_branch(repo)
    if not args.no_fetch:
        git(repo, "fetch", "--quiet", "origin")
    ref = f"origin/{branch}"
    if git(repo, "rev-parse", "--verify", "-q", ref, check=False).returncode != 0:
        sys.exit(f"No remote branch {ref}")

    tree = remote_tree(repo, ref)
    local = local_files(repo)
    present = [p for p in tree if p in local and tree[p][1] == "blob"]
    blobs = local_blobs(repo, present)

    only_remote = sorted(p for p in tree if p not in local and tree[p][1] == "blob")
    only_local = sorted(p for p in local if p not in tree)
    content = sorted(p for p in present if blobs[p][1] != tree[p][2])
    mode = sorted(f"{p}: remote {tree[p][0]}, local {blobs[p][0]}" for p in present
                  if blobs[p][1] == tree[p][2] and blobs[p][0] != tree[p][0])
    submodules = sorted(p for p in tree if tree[p][1] == "commit")

    head = git(repo, "rev-parse", "--verify", "-q", "HEAD", check=False).returncode == 0
    ahead = int(out(repo, "rev-list", "--count", f"{ref}..HEAD")) if head else 0
    behind = int(out(repo, "rev-list", "--count", f"HEAD..{ref}")) if head else None
    remote_commit = out(repo, "log", "-1", "--format=%h %s (%cr)", ref)

    print(f"Repo:    {os.path.basename(repo)}")
    print(f"Remote:  {ref} = {remote_commit}")
    if head:
        print(f"Local:   {out(repo, 'log', '-1', '--format=%h %s', 'HEAD')} · {ahead} ahead, {behind} behind")
    else:
        print("Local:   no commits yet")
    print(f"Files:   {len(tree)} in remote, {len(present) - len(content)} identical")
    show("Content differs", content)
    show("Only in remote (missing locally)", only_remote)
    show("Only local (not in remote, not ignored)", only_local)
    show("Permission bit differs (content same)", mode)
    show("Submodules (not compared)", submodules)
    ignored = out(repo, "ls-files", "--others", "--ignored", "--exclude-standard", "--directory")
    if ignored:
        show("Ignored, left as they are", ignored.splitlines())

    matches = not (content or only_remote or only_local)
    print("Result:  " + ("files match the remote" if matches else "files differ from the remote"))

    if not args.align:
        sys.exit(0 if matches else 3)

    on_branch = out(repo, "symbolic-ref", "--short", "-q", "HEAD", check=False)
    if not matches:
        print("Align:   refused, the files differ. Nothing changed.")
        sys.exit(4)
    if ahead:
        print(f"Align:   refused, {ahead} local commit(s) not in {ref}. Nothing changed.")
        sys.exit(4)
    if on_branch and on_branch != branch:
        print(f"Align:   refused, checked out {on_branch}, not {branch}. Nothing changed.")
        sys.exit(4)
    git(repo, "update-ref", f"refs/heads/{branch}", ref)
    if not on_branch:
        git(repo, "symbolic-ref", "HEAD", f"refs/heads/{branch}")
    git(repo, "reset", "--quiet")
    git(repo, "branch", f"--set-upstream-to={ref}", branch)
    status = out(repo, "status", "--short", "--branch")
    print(f"Align:   {branch} -> {ref}; working files untouched")
    print(status)
    sys.exit(0)


if __name__ == "__main__":
    main()
