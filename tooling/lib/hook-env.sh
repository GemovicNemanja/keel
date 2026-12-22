# Sourced by the pre-commit hooks, which call leave_commit_env <root> just before they run
# `make check` in <root>, the work tree being committed.
#
# git runs a hook with GIT_DIR, GIT_INDEX_FILE and the rest of `git rev-parse --local-env-vars` set
# for the commit in progress, and every process the hook starts inherits them. `make check` runs
# tools that keep git repositories of their own, such as SwiftPM's dependency clones under .build,
# and git there would act on the repository being committed instead: a resolve fails to read the
# pinned tree, or a checkout writes the dependency's tree into the index being committed. So the
# hook drops them, and `make check` runs as it does by hand, with git finding the repository from
# its folder. Its checks read the files in the work tree, which `git commit -a` and
# `git commit <path>` leave as they are, and list them from the repository's own index rather than
# the temporary one those commits build: a path the two disagree on is one missing from the work
# tree, which the checks skip, or an ignored file, so the checks see what they would see by hand.
#
# A commit whose repository git finds only through GIT_DIR, such as one made with --git-dir, is
# refused: `make check` would check another repository, or none.
leave_commit_env() {
  local root="$1" in_use found=""
  in_use="$(cd "$(git rev-parse --absolute-git-dir)" && pwd -P)"
  unset $(git rev-parse --local-env-vars)
  if found="$(cd "$root" && git rev-parse --absolute-git-dir 2>/dev/null)"; then
    found="$(cd "$found" && pwd -P)"
  fi
  if [ "$found" != "$in_use" ]; then
    echo "pre-commit: make check runs without GIT_DIR, and from $root git finds ${found:-no repository}, not $in_use, the repository being committed; commit from a work tree that leads git to its repository" >&2
    return 1
  fi
}
