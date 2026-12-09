#!/usr/bin/env bash
set -euo pipefail

host=""
output=""

usage() {
  printf 'usage: dsh-web-url [--host HOST] [--output FILE]\n'
}

error_usage() {
  usage >&2
  exit 2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --host)
      if [ "$#" -lt 2 ]; then
        error_usage
      fi
      host=$2
      shift 2
      ;;
    --host=*)
      host=${1#--host=}
      shift
      ;;
    --output)
      if [ "$#" -lt 2 ]; then
        error_usage
      fi
      output=$2
      shift 2
      ;;
    --output=*)
      output=${1#--output=}
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      error_usage
      ;;
  esac
done

case "$host" in
  "" | \[*\] | *:*:*) ;;
  *:*)
    printf 'dsh-web-url: --host must be a host without a port\n' >&2
    exit 2
    ;;
esac

replace_host() {
  local url=$1
  local new_host=$2
  local scheme remainder authority rest userinfo port

  scheme=${url%%://*}://
  remainder=${url#*://}
  authority=${remainder%%[/?#]*}
  rest=${remainder#"$authority"}

  userinfo=""
  case "$authority" in
    *@*)
      userinfo=${authority%@*}@
      authority=${authority##*@}
      ;;
  esac

  if [[ $authority =~ ^(\[[^]]*\]|[^:]*)(:.*)?$ ]]; then
    authority=${BASH_REMATCH[1]}
    port=${BASH_REMATCH[2]:-}
  else
    port=""
  fi

  if [[ $new_host == *:* && $new_host != \[*\] ]]; then
    new_host="[$new_host]"
  fi

  printf '%s%s%s%s%s\n' "$scheme" "$userinfo" "$new_host" "$port" "$rest"
}

url=""
while IFS= read -r line || [ -n "$line" ]; do
  line=${line%$'\r'}
  case "$line" in
    "dsh web: "*)
      candidate=${line#"dsh web: "}
      case "$candidate" in
        http://* | https://*) url=$candidate ;;
      esac
      ;;
  esac
done

if [ -z "$url" ]; then
  exit 1
fi

if [ -n "$host" ]; then
  url=$(replace_host "$url" "$host")
fi

if [ -n "$output" ]; then
  if [ -d "$output" ]; then
    printf 'dsh-web-url: --output is a directory: %s\n' "$output" >&2
    exit 2
  fi
  umask 077
  temporary=$(mktemp "${output}.XXXXXX")
  trap 'rm -f "$temporary"' EXIT
  printf '%s\n' "$url" > "$temporary"
  mv "$temporary" "$output"
  trap - EXIT
fi

printf '%s\n' "$url"
