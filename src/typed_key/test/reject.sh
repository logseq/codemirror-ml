#!/bin/sh
set -eu

compiler=$1
shared_cmi_dir=$2
state_cmi_dir=$3
view_cmi_dir=$4
shift 4
export LC_ALL=C

for fixture do
  if diagnostics=$("$compiler" -i -I "$shared_cmi_dir" -I "$state_cmi_dir" \
    -I "$view_cmi_dir" "$fixture" 2>&1); then
    printf 'Expected a type error in %s\n' "$fixture" >&2
    exit 1
  fi
  case $diagnostics in
    *'but an expression was expected of type'*)
      printf 'Rejected %s\n' "$fixture"
      ;;
    *)
      printf 'Unexpected failure in %s\n%s\n' "$fixture" "$diagnostics" >&2
      exit 1
      ;;
  esac
done
