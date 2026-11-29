#!/bin/sh
set -eu

compiler=$1
interface_dir=$2
shift 2
export LC_ALL=C

for fixture do
  if diagnostics=$("$compiler" -i -I "$interface_dir" "$fixture" 2>&1); then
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
