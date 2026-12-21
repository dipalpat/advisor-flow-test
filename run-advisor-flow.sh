#!/bin/bash
# Runs the command Advisor builds (see `advisor upgrade-plan apply -d`) against the test app.
#   usage: run-advisor-flow.sh stock|nofix|fix [plugin-version]
#     stock  the plugin's bundled rewrite (7.37.0 bundles 8.87.0): the original failure
#     nofix  rewriteVersion=8.140.0-SNAPSHOT from m2-nofix  (main, without the fix)
#     fix    rewriteVersion=8.140.0-SNAPSHOT from m2-fix    (main, with the fix)
set -uo pipefail
MODE=${1:?stock|nofix|fix}; PLUGIN=${2:-7.37.0}
T=$(cd "$(dirname "$0")" && pwd)
RECIPES=com.vmware.tanzu.spring.recipes:rewrite-migrate-java:1.7.7
. "$T/java-env.sh"
require_jdk 17
EXTRA=()
case $MODE in
  stock) ;;
  nofix) EXTRA=(-PlocalRewriteRepo=file://$T/m2-nofix -PrewriteVersionOverride=8.140.0-SNAPSHOT) ;;
  fix)   EXTRA=(-PlocalRewriteRepo=file://$T/m2-fix -PrewriteVersionOverride=8.140.0-SNAPSHOT) ;;
  *) echo "unknown mode"; exit 2 ;;
esac
: > "$T/requests.log"
python3 -I "$T/serve-repo.py" & SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
sleep 1
cd "$T/app"
echo "=== mode=$MODE plugin=$PLUGIN ==="
# The same arguments Advisor passes (see the -d log), run in a copy so the app's sources stay untouched.
RUN=$(mktemp -d); cp -R "$T/app/." "$RUN"; cd "$RUN"
JAVA_HOME=$JAVA17_HOME ./gradlew -DgradlePlugin=org.openrewrite:plugin:$PLUGIN \
  -Prewrite.configFile="$RUN/rewrite.yml" -PrecipeArtifactCoordinates=$RECIPES \
  -Prewrite.activeRecipes=repro.AdvisorLike ${EXTRA[@]+"${EXTRA[@]}"} \
  --init-script "$T/advisor-init.gradle" rewriteDryRun --console=plain --stacktrace --no-daemon 2>&1 | tee "$T/last-run-$MODE.log" | \
  grep -E "Illegal character|BUILD|went wrong|IllegalArgument|MavenPomDownloader|NoSuchMethod|Could not|AddJaxwsRuntime|would make|jaxws" | head -20
echo "--- requests the repo saw that are NOT Gradle's own (rewrite's), and any with an unresolved range ---"
grep -v "Gradle/" "$T/requests.log" || true
echo "--- requests containing the range ---"
grep -E '\[|%5B' "$T/requests.log" || echo "(none)"
