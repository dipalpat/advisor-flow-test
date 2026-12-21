# Sourced by the other scripts. Resolves JAVA8_HOME, JAVA11_HOME, JAVA17_HOME, JAVA21_HOME and JAVA25_HOME.
# Each can be set in the environment; otherwise it is looked up (macOS java_home, then SDKMAN's candidates).
resolve_jdk() {  # resolve_jdk <major>
  local major=$1 var="JAVA${1}_HOME" found=""
  if [ -n "${!var:-}" ]; then echo "${!var}"; return; fi
  if [ -x /usr/libexec/java_home ]; then found=$(/usr/libexec/java_home -v "$major" 2>/dev/null || true); fi
  if [ -z "$found" ]; then
    local sdk="${SDKMAN_DIR:-$HOME/.sdkman}/candidates/java"
    [ -d "$sdk" ] || sdk=/opt/homebrew/opt/sdkman-cli/libexec/candidates/java
    found=$(ls -d "$sdk"/${major}.* "$sdk"/${major}-* 2>/dev/null | sort | tail -1 || true)
  fi
  echo "$found"
}
for v in 8 11 17 21 25; do declare "JAVA${v}_HOME=$(resolve_jdk $v)"; done
require_jdk() {  # require_jdk <major>...
  for v in "$@"; do
    local var="JAVA${v}_HOME"
    if [ -z "${!var}" ] || [ ! -x "${!var}/bin/java" ]; then echo "JDK $v not found: set $var" >&2; exit 2; fi
  done
}
