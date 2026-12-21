# advisor-flow-test: validating the Gradle platform version-range fix

## What this proves

A Gradle platform declared with a version range (`platform("…:[5.0.0,5.1.0)")`) breaks `AddJaxwsRuntime` in
Advisor's flow. This kit runs the same Gradle command Advisor builds (see `advisor upgrade-plan apply -d`) against a
small test app, in three modes:

| Mode | Rewrite used | Expected result |
|---|---|---|
| `stock` | 8.87.0, bundled in Gradle plugin 7.37.0 (Advisor CLI 1.7.2) | **Build fails**: `IllegalArgumentException: Illegal character in path … [5.0.0,5.1.0)` |
| `nofix` | `main` without the fix, through a `rewriteVersion` override | Builds, but Rewrite requests `…/%5B5.0.0,5.1.0)/…pom` and gets a 404 |
| `fix` | `main` with the fix, through a `rewriteVersion` override | Builds. Rewrite reads `maven-metadata.xml` and fetches the 5.0.3 POM, with no range request |

The fix is on the branch `fix-gradle-platform-version-range` of `https://github.com/dipalpat/rewrite`.

## What is in this folder

| Path | Purpose |
|---|---|
| `app/` | The test app: a platform declared as `[5.0.0,5.1.0)`, a library that brings in `jakarta.xml.ws-api` transitively, and `commons-lang3:3.0` for the upgrade recipe |
| `app/rewrite.yml` | Recipe `repro.AdvisorLike`: `UpgradeDependencyVersion`, then `AddJaxwsRuntime` (the order that triggers the failure) |
| `advisor-init.gradle` | Advisor's `rewrite.gradle` init script with its placeholders filled in, plus a `rewriteVersion` override |
| `serve-repo.py`, `bom-repo/` | A local Maven repo on `localhost:8099` that logs every request, so Rewrite's own requests can be told from Gradle's |
| `publish-rewrite.sh` | Publishes the modules the Gradle plugin pins from a `rewrite` checkout into a local repo |
| `run-advisor-flow.sh` | Runs the flow: `stock`, `nofix` or `fix` |
| `java-env.sh` | Finds the JDKs (see the environment variables below) |

Generated files (not to be copied or committed): `m2-fix/`, `m2-nofix/`, `requests.log`, `last-run-*.log`,
`publish-*.log`.

## 1. Prerequisites

1. **macOS or Linux** with `git`, `curl` and `python3` (3.8 or newer).
2. **JDKs 8, 11, 17, 21 and 25.** Building `rewrite` needs 25 as the main JDK, with the others as Gradle toolchains.
   Running `stock`, `nofix` and `fix` needs only JDK 17.
3. **Code Genome Project credentials.** This is the only source of `org.openrewrite` and `io.moderne` artifacts. Add
   them to `~/.gradle/gradle.properties`:
   ```
   codegenomeUsername=<your username>
   codegenomePassword=<your token>
   ```
4. **Advisor's recipe jars at version 1.7.7** under `~/.m2/repository/`:
   `com/vmware/tanzu/spring/recipes/rewrite-migrate-java/1.7.7` and the `org/openrewrite/recipe/` artifacts it depends
   on. They are not on a public repository. Either install Advisor CLI 1.7.2 and run any `advisor upgrade-plan apply`
   once, which extracts them into `~/.m2`, or copy those directories from a machine that has them.
5. **Network access** to `artifacts.codegenomeproject.org`, `repo.maven.apache.org` and `plugins.gradle.org`.
6. **Port 8099** free on localhost.

### JDK environment variables

The scripts look for each JDK in this order: the environment variable, then macOS `java_home`, then SDKMAN
(`$SDKMAN_DIR/candidates/java`, or `~/.sdkman`). Set a variable if your JDKs live elsewhere:

```
export JAVA8_HOME=/path/to/jdk8
export JAVA11_HOME=/path/to/jdk11
export JAVA17_HOME=/path/to/jdk17
export JAVA21_HOME=/path/to/jdk21
export JAVA25_HOME=/path/to/jdk25
```

A script stops with `JDK <n> not found: set JAVA<n>_HOME` if one is missing.

## 2. Get the files

Copy this folder to the new machine. It is not in a git repository today, so zip it, or commit it somewhere first.
Leave out the generated files listed above.

## 3. Run the baseline (no build needed)

```
cd advisor-flow-test
./run-advisor-flow.sh stock
```

Expected: `BUILD FAILED` with `IllegalArgumentException: Illegal character in path …[5.0.0,5.1.0)…`, in frames through
`MavenPomDownloader.download` and `AddJaxwsRuntime…getTransitiveDependencyConfiguration`.

If this passes, the setup differs from the failing build. Stop and see Troubleshooting.

## 4. Build the two `rewrite` variants

1. Clone the fix. `<path-to-rewrite>` in the steps below means the folder this creates: a local clone of the fork
   with the fix branch checked out.

   | | |
   |---|---|
   | Repository | `https://github.com/dipalpat/rewrite` (a fork of `openrewrite/rewrite`) |
   | Branch | `fix-gradle-platform-version-range` |
   | Fix commit | `dc6df24` ("Resolve version ranges on Gradle platform BOMs before downloading their POM") |

   ```
   git clone https://github.com/dipalpat/rewrite.git
   cd rewrite
   git checkout fix-gradle-platform-version-range
   pwd        # this is <path-to-rewrite>, for example ~/rewrite
   ```
2. In `rewrite-javascript/build.gradle.kts`, change `id("com.github.node-gradle.node") version "latest.release"` to
   `version "7.1.0"`. This is a local edit only. Do not commit it. Without it the build can't resolve that plugin.
3. Publish the fixed build:
   ```
   ./publish-rewrite.sh <path-to-rewrite> "$PWD/m2-fix"
   ```
   The first run takes several minutes.
4. Remove the fix, so the second build has none. The fix is the branch's one commit, so use its parent for the file:
   ```
   cd <path-to-rewrite>
   git checkout HEAD~1 -- rewrite-gradle/src/main/java/org/openrewrite/gradle/marker/GradleDependencyConfiguration.java
   ```
   Check you are on the fix commit first: `git log -1 --oneline` must show `dc6df24`, so that `HEAD~1` is the commit
   before the fix.
5. Publish that build:
   ```
   ./publish-rewrite.sh <path-to-rewrite> "$PWD/m2-nofix"
   ```
6. Restore the fix: `git checkout HEAD -- rewrite-gradle/src/main/java/org/openrewrite/gradle/marker/GradleDependencyConfiguration.java`
   (or `git checkout <fix-commit> -- <same file>`).

Both builds come out as version `8.140.0-SNAPSHOT`, which is why they go into separate repos. The version is inferred
from the checkout, so if `main` has moved on it may differ. If so, change `8.140.0-SNAPSHOT` in
`run-advisor-flow.sh` to the directory name under `m2-fix/org/openrewrite/rewrite-gradle/`.

Optional check that the two builds differ. Only the fixed class compares the version against `[` in
`isGradleDynamicVersion`, so the count is 1 for `m2-fix` and 0 for `m2-nofix`:

```
for d in m2-nofix m2-fix; do
  unzip -p $d/org/openrewrite/rewrite-gradle/8.140.0-SNAPSHOT/rewrite-gradle-8.140.0-SNAPSHOT.jar \
    org/openrewrite/gradle/marker/GradleDependencyConfiguration.class > /tmp/gdc-$d.class
  echo "$d: $(javap -c -p /tmp/gdc-$d.class | grep -A22 'boolean isGradleDynamicVersion' | grep -c 'ldc.*String \[')"
done
```

## 5. Compare the two builds

```
./run-advisor-flow.sh nofix 7.44.1
./run-advisor-flow.sh fix   7.44.1
```

`7.44.1` is the Gradle plugin version. A plugin built for `rewrite` 8.87 doesn't work with a `main` build, so the
override modes use a newer one. The init script also moves the plugin's separately pinned tooling-model version to the
override, or you get `NoSuchMethodError: GradleProject.<init>`.

After each run the script prints the requests that Rewrite itself made (client `Java/17…`). Compare with the table at the
top:

- `nofix`: a `GET` for `…/%5B5.0.0,5.1.0)/…pom` returning `404`.
- `fix`: `maven-metadata.xml` and the `5.0.3` POM returning `200`, and `(none)` under "requests containing the range".

The two `None - 400 -` lines the server may log are malformed probes and can be ignored.

## 6. Troubleshooting

- **`Could not find org.openrewrite:plugin:7.37.0`**: the init script resolves the plugin from the Gradle Plugin Portal.
  Check network access to `plugins.gradle.org`.
- **`NoSuchMethodError: GradleProject.<init>`**: the tooling-model version isn't being overridden. Keep
  `advisor-init.gradle` as shipped, and use plugin 7.44.1 or newer for `nofix` and `fix`.
- **Server hangs, or `Connection refused` on 8099**: check that nothing else uses port 8099.
- **`zip END header not found` for `soap-lib`**: remove `~/.gradle/caches/modules-2/files-2.1/com.example/soap-lib` and
  re-run.
- **`stock` passes**: check that the Advisor recipe jars are 1.7.7 (`-PrecipeArtifactCoordinates` in
  `run-advisor-flow.sh`), and that `app/rewrite.yml` lists `UpgradeDependencyVersion` before `AddJaxwsRuntime`. Order
  matters: some recipes mark configurations for re-resolution and some don't.
- **`Could not resolve` for `org.openrewrite` artifacts**: check the credentials in `~/.gradle/gradle.properties`.
- **The `rewrite` build fails to configure** with an unresolved `latest.release` plugin or dependency: pin the version
  locally, as in step 4.2. Floating versions drift over time.

## 7. Cleanup

Delete `m2-fix`, `m2-nofix` and `requests.log`. If you used git worktrees for the `rewrite` checkout, remove them with
`git worktree remove --force <path>`.

## Notes and limits

- The `nofix` and `fix` runs pair plugin 7.44.1 with recipe jars 1.7.7. That isn't a combination any Advisor release
  ships. It is a way to run `main`'s `rewrite` through Advisor's real recipe.
- The test app uses a local fixture BOM (`com.example.platform:example-bom`), not a real artifact repository.
- `stock` reproduces the failure on the release Advisor 1.7.2 uses. It does not show whether other Advisor releases are
  affected.
