#!/bin/bash
# Publishes the modules the OpenRewrite Gradle plugin pins (see plugin versions.properties) from a rewrite checkout
# into a dedicated local Maven repo, under a version of your choice.
#   usage: publish-rewrite.sh <rewrite-checkout> <local-repo-dir>   (version is inferred by the build: a snapshot, which is not signed)
set -euo pipefail
SRC=$1; REPO=$2
. "$(dirname "$0")/java-env.sh"
require_jdk 8 11 17 21 25
MODULES="rewrite-bom rewrite-core rewrite-docker rewrite-gradle rewrite-groovy rewrite-hcl rewrite-java rewrite-java-8 rewrite-java-11 rewrite-java-17 rewrite-java-21 rewrite-java-25 rewrite-java-lombok rewrite-json rewrite-kotlin rewrite-maven rewrite-properties rewrite-protobuf rewrite-toml rewrite-xml rewrite-yaml"
TASKS=""
for m in $MODULES; do TASKS="$TASKS :$m:publishToMavenLocal"; done
TASKS="$TASKS :rewrite-gradle-tooling-model:model:publishToMavenLocal"
cd "$SRC"
JAVA_HOME=$JAVA25_HOME ./gradlew $TASKS -x test \
  -Dmaven.repo.local="$REPO" --no-daemon \
  -Dorg.gradle.java.installations.paths=$JAVA8_HOME,$JAVA11_HOME,$JAVA17_HOME,$JAVA21_HOME,$JAVA25_HOME
