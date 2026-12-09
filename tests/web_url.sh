#!/usr/bin/env bash
set -euo pipefail

web_url=$1

root="${TMPDIR:-/tmp}/dsh-web-url-check"
rm -rf "$root"
mkdir -p "$root"

assert_url() {
  local name=$1
  local expected=$2
  local input=$3
  shift 3

  local actual
  actual=$(printf '%s\n' "$input" | "$web_url" "$@")

  if [[ $actual != "$expected" ]]; then
    printf '%s: expected [%s], got [%s]\n' "$name" "$expected" "$actual" >&2
    exit 1
  fi
}

assert_url "a dsh web URL is printed" \
  'http://127.0.0.1:3080/?token=abc' \
  'dsh web: http://127.0.0.1:3080/?token=abc'

assert_url "a URL without a host flag keeps its host" \
  'http://127.0.0.1:3080/path?x=1' \
  'dsh web: http://127.0.0.1:3080/path?x=1'

assert_url "--host replaces only the host" \
  'http://example.com:3080/path?x=1' \
  'dsh web: http://127.0.0.1:3080/path?x=1' \
  --host example.com

assert_url "an https URL without a port is unchanged" \
  'https://dsh.example.com/?token=abc' \
  'dsh web: https://dsh.example.com/?token=abc'

assert_url "a query with an ampersand is kept" \
  'http://127.0.0.1:3080/?a=1&b=2' \
  'dsh web: http://127.0.0.1:3080/?a=1&b=2'

assert_url "--host keeps an ampersand query" \
  'http://example.com:3080/?a=1&b=2' \
  'dsh web: http://127.0.0.1:3080/?a=1&b=2' \
  --host example.com

assert_url "the last matching line wins" \
  'http://127.0.0.1:4000/second' \
  $'dsh web: http://127.0.0.1:3000/first\ndsh web: http://127.0.0.1:4000/second'

assert_url "an IPv6 authority is replaced by an IPv4 host" \
  'http://127.0.0.1:3080/x?y=1' \
  'dsh web: http://[::1]:3080/x?y=1' \
  --host 127.0.0.1

assert_url "an IPv6 host is bracketed" \
  'http://[::1]:3080/x' \
  'dsh web: http://127.0.0.1:3080/x' \
  --host ::1

assert_url "an IPv6 authority without a port is kept" \
  'http://[2001:db8::1]/x' \
  'dsh web: http://[2001:db8::1]/x'

assert_url "an IPv6 authority without a port is replaced" \
  'http://example.com/x' \
  'dsh web: http://[2001:db8::1]/x' \
  --host example.com

if printf '%s\n' 'no dsh web URL here' | "$web_url" > "$root/no-match.out" 2> "$root/no-match.err"; then
  printf 'a missing URL exits with status 1: expected a non-zero exit status\n' >&2
  exit 1
fi
if [[ -s $root/no-match.out ]]; then
  printf 'a missing URL prints nothing: got [%s]\n' "$(cat "$root/no-match.out")" >&2
  exit 1
fi

if printf '%s\n' 'dsh web: ftp://127.0.0.1/' | "$web_url" > "$root/non-http.out" 2>&1; then
  printf 'a non-http URL exits with status 1: expected a non-zero exit status\n' >&2
  exit 1
fi
if [[ -s $root/non-http.out ]]; then
  printf 'a non-http URL prints nothing: got [%s]\n' "$(cat "$root/non-http.out")" >&2
  exit 1
fi

expected='http://example.com:3080/?token=abc'
printf '%s\n' 'dsh web: http://127.0.0.1:3080/?token=abc' |
  "$web_url" --host example.com --output "$root/url.txt" > "$root/url.stdout"

if [[ $(cat "$root/url.txt") != "$expected" ]]; then
  printf '--output writes the URL: expected [%s], got [%s]\n' "$expected" "$(cat "$root/url.txt")" >&2
  exit 1
fi
if [[ $(cat "$root/url.stdout") != "$expected" ]]; then
  printf '--output still prints the URL: expected [%s], got [%s]\n' "$expected" "$(cat "$root/url.stdout")" >&2
  exit 1
fi

mode=$(stat -c '%a' "$root/url.txt" 2>/dev/null || stat -f '%Lp' "$root/url.txt")
if [[ $mode != 600 ]]; then
  printf '--output writes a 0600 file: expected 600, got %s\n' "$mode" >&2
  exit 1
fi

assert_url "a CRLF line is accepted" \
  'http://127.0.0.1:3080/' \
  $'dsh web: http://127.0.0.1:3080/\r'

assert_url "userinfo and a fragment are kept" \
  'http://user:pass@example.com:3080/x?y=1#z' \
  'dsh web: http://user:pass@127.0.0.1:3080/x?y=1#z' \
  --host example.com

actual=$(printf 'dsh web: http://127.0.0.1:3080/' | "$web_url")
if [[ $actual != 'http://127.0.0.1:3080/' ]]; then
  printf 'a line without a trailing newline is accepted: got [%s]\n' "$actual" >&2
  exit 1
fi

if printf '%s\n' 'no url here' | "$web_url" --output "$root/no-match-url" >/dev/null 2>&1; then
  printf 'a missing URL with --output exits with status 1: expected a non-zero exit status\n' >&2
  exit 1
fi
if [[ -e $root/no-match-url ]]; then
  printf 'a missing URL with --output writes no file\n' >&2
  exit 1
fi

mkdir -p "$root/output-dir"
if printf '%s\n' 'dsh web: http://127.0.0.1/' | "$web_url" --output "$root/output-dir" >/dev/null 2>&1; then
  printf -- '--output pointing at a directory fails: expected a non-zero exit status\n' >&2
  exit 1
fi

if printf '%s\n' 'dsh web: http://127.0.0.1/' | "$web_url" --host example.com:9000 >/dev/null 2>&1; then
  printf -- '--host with a port fails: expected a non-zero exit status\n' >&2
  exit 1
fi

"$web_url" --help > "$root/help.out" 2> "$root/help.err"
if [[ ! -s $root/help.out ]] || [[ -s $root/help.err ]]; then
  printf -- '--help prints usage on stdout only\n' >&2
  exit 1
fi
