#!/usr/bin/env bash
# Shared helpers for the tests that stub aws, curl, zip and sleep. Source this file; it is not a test.
# make_stubs creates $STUB_DIR with a bin/ of stubs that record their arguments to $STUB_DIR/<tool>.log.
#   aws <service> <command> prints the file $STUB_DIR/resp/<service>_<command>; if $STUB_DIR/resp/<service>_<command>.seq exists, line N of it on call N (the last line repeats).
#   aws exits with the number in $STUB_DIR/resp/<service>_<command>.exit when that file exists.
#   curl prints line N of $STUB_DIR/resp/curl.seq on call N the same way, and exits with the number in $STUB_DIR/resp/curl.exit when it exists.
#   zip creates the archive named by its second argument; sleep returns at once.

make_stubs() {
  STUB_DIR="$(mktemp -d)"
  mkdir -p "$STUB_DIR/bin" "$STUB_DIR/resp"
  cat > "$STUB_DIR/bin/aws" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$STUB_DIR/aws.log"
key="$1_$2"
if [ -f "$STUB_DIR/resp/$key.seq" ]; then
  n=1
  [ -f "$STUB_DIR/count_$key" ] && n=$(($(cat "$STUB_DIR/count_$key") + 1))
  echo "$n" > "$STUB_DIR/count_$key"
  total=$(wc -l < "$STUB_DIR/resp/$key.seq")
  [ "$n" -le "$total" ] || n="$total"
  sed -n "${n}p" "$STUB_DIR/resp/$key.seq"
elif [ -f "$STUB_DIR/resp/$key" ]; then
  cat "$STUB_DIR/resp/$key"
fi
[ -f "$STUB_DIR/resp/$key.exit" ] && exit "$(cat "$STUB_DIR/resp/$key.exit")"
exit 0
STUB
  cat > "$STUB_DIR/bin/curl" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$STUB_DIR/curl.log"
key="curl"
if [ -f "$STUB_DIR/resp/$key.seq" ]; then
  n=1
  [ -f "$STUB_DIR/count_$key" ] && n=$(($(cat "$STUB_DIR/count_$key") + 1))
  echo "$n" > "$STUB_DIR/count_$key"
  total=$(wc -l < "$STUB_DIR/resp/$key.seq")
  [ "$n" -le "$total" ] || n="$total"
  sed -n "${n}p" "$STUB_DIR/resp/$key.seq"
fi
[ -f "$STUB_DIR/resp/$key.exit" ] && exit "$(cat "$STUB_DIR/resp/$key.exit")"
exit 0
STUB
  cat > "$STUB_DIR/bin/zip" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$STUB_DIR/zip.log"
: > "$2"
STUB
  cat > "$STUB_DIR/bin/sleep" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$STUB_DIR/sleep.log"
STUB
  chmod +x "$STUB_DIR"/bin/*
  export STUB_DIR
}

# clear_stub_state removes the logs, counters and canned responses of a previous case.
clear_stub_state() {
  rm -f "${STUB_DIR:?}"/*.log "${STUB_DIR:?}"/count_* "${STUB_DIR:?}"/github_output "${STUB_DIR:?}"/resp/*
}

# Counters shared by the test files.
fails=0
total=0

# record <name> <problems>: records one case; an empty problems string means it passed.
record() {
  total=$((total + 1))
  if [ -z "$2" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1:$2"
    fails=$((fails + 1))
  fi
}

finish() {
  echo "$((total - fails)) of $total passed"
  [ "$fails" -eq 0 ]
}
