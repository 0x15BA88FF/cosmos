#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
err() { echo "FAIL: $*" >&2; fail=1; }

# 1. Flat modules/, profiles/, users/.
for d in modules profiles users; do
  if [ -d "$d" ]; then
    while IFS= read -r sub; do
      err "subdirectory in $d: $sub"
    done < <(find "$d" -mindepth 1 -type d)
  fi
done

# 2. Every module except core.nix/default.nix/_* calls mkFeature.
for f in modules/*.nix; do
  base=$(basename "$f")
  case "$base" in
    default.nix|core.nix|_*) continue ;;
  esac
  grep -q 'mkFeature' "$f" || err "module does not call mkFeature: $f"
done

# 3. No Home Manager references outside flake.lock and MIGRATION.md.
hm="home-man""ager"
matches=$(grep -rIl --exclude-dir=.git --exclude=flake.lock --exclude=MIGRATION.md \
  --exclude=audit.sh "$hm" . || true)
if [ -n "$matches" ]; then
  err "Home Manager reference outside flake.lock/MIGRATION.md:"
  printf '%s\n' "$matches" >&2
fi

# 4. Modules never mention networking.hostName or a user name as a string.
for f in modules/*.nix; do
  if grep -q 'networking\.hostName' "$f"; then
    err "module mentions networking.hostName: $f"
  fi
  for u in users/*.nix; do
    name=$(basename "$u" .nix)
    if grep -q "\"$name\"" "$f"; then
      err "module mentions user '$name': $f"
    fi
  done
done

# 5. Hosts are at most 30 non-blank, non-comment lines.
for f in hosts/*/default.nix; do
  n=$(awk '
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    { c++ }
    END { print c + 0 }
  ' "$f")
  if [ "$n" -gt 30 ]; then
    err "$f has $n non-blank, non-comment lines (max 30)"
  fi
done

# 6. Files targets are relative to $HOME: no leading slash and no ...
targets=$(
  awk '
    /files[[:space:]]*=[[:space:]]*\{/ { infiles=1; next }
    infiles && /^[[:space:]]*\}/ { infiles=0; next }
    infiles { print FILENAME ":" FNR ":" $0 }
  ' modules/*.nix
  grep -nE 'files\.[[:space:]]*"' modules/*.nix || true
)
if printf '%s\n' "$targets" | grep -E '"(/|\.\.)' >/dev/null; then
  err "files target with leading slash or ..:"
  printf '%s\n' "$targets" | grep -E '"(/|\.\.)' >&2
fi

# 7. Every files/<dir> is referenced by a module.
for d in files/*/; do
  name=$(basename "$d")
  if ! grep -rq "files/$name" modules; then
    err "files/$name is not referenced by any module"
  fi
done

if [ "$fail" -ne 0 ]; then
  echo "audit: FAILED" >&2
  exit 1
fi

echo "audit: OK"
