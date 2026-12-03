#!/usr/bin/env bash
# Build automobility-xaerofix without Gradle.
#
# Usage:
#   MC_DIR=/path/to/.minecraft ./build.sh
#   NF_VER=21.1.265 FML_VER=4.0.45 MC_DIR=... ./build.sh
#
# The script compiles against the jars your launcher already downloaded, verifies that the
# injection selector still matches the installed Automobility jar, and writes
# dist/automobility-xaerofix-<version>.jar
set -euo pipefail

cd "$(dirname "$0")"

MC_DIR="${MC_DIR:-$HOME/.minecraft}"
MODS_DIR="${MODS_DIR:-$MC_DIR/mods}"
NF_VER="${NF_VER:-21.1.265}"
FML_VER="${FML_VER:-4.0.45}"

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) SEP=';' ;;
  *)                    SEP=':' ;;
esac

if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/javac" ]; then
  JAVAC="$JAVA_HOME/bin/javac"; JAR="$JAVA_HOME/bin/jar"; JAVAP="$JAVA_HOME/bin/javap"
else
  JAVAC="javac"; JAR="jar"; JAVAP="javap"
fi

LIB="$MC_DIR/libraries"
CLIENT_JAR="$LIB/net/neoforged/neoforge/$NF_VER/neoforge-$NF_VER-client.jar"
UNIVERSAL_JAR="$LIB/net/neoforged/neoforge/$NF_VER/neoforge-$NF_VER-universal.jar"
LOADER_JAR="$LIB/net/neoforged/fancymodloader/loader/$FML_VER/loader-$FML_VER.jar"
MIXIN_JAR="$(find "$LIB/net/fabricmc/sponge-mixin" -name '*.jar' 2>/dev/null | sort -V | tail -1)"

if [ -z "${AUTOMOBILITY_JAR:-}" ]; then
  AUTOMOBILITY_JAR="$(find "$MODS_DIR" -maxdepth 1 -name 'automobility-*neoforge*.jar' -print -quit 2>/dev/null || true)"
fi

for f in "$CLIENT_JAR" "$UNIVERSAL_JAR" "$LOADER_JAR" "$MIXIN_JAR" "${AUTOMOBILITY_JAR:-}"; do
  [ -f "$f" ] || { echo "missing dependency: $f" >&2; exit 1; }
done

MOD_VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' src/main/resources/META-INF/neoforge.mods.toml | head -1)"
CP="$CLIENT_JAR$SEP$UNIVERSAL_JAR$SEP$LOADER_JAR$SEP$MIXIN_JAR$SEP$AUTOMOBILITY_JAR"

echo "==> compiling"
rm -rf out
mkdir -p out
"$JAVAC" -encoding UTF-8 --release 21 -proc:none -nowarn \
  -d out -cp "$CP" $(find src/main/java -name '*.java')

# --- verify the injection selector still matches the target -------------------------------
EXPECTED='(Lnet/minecraft/world/level/block/state/BlockState;Lnet/minecraft/core/Direction;Lnet/minecraft/util/RandomSource;Lnet/neoforged/neoforge/client/model/data/ModelData;Lnet/minecraft/client/renderer/RenderType;)Ljava/util/List;'
ACTUAL="$("$JAVAP" -s -p -classpath "$AUTOMOBILITY_JAR" \
  io.github.foundationgames.automobility.neoforge.block.render.NeoForgeSlopeBakedModel \
  | awk '/ getQuads\(/{f=1; next} f && /descriptor:/{print $2; exit}')"

if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "injection selector mismatch — Automobility changed its signature" >&2
  echo "  expected: $EXPECTED" >&2
  echo "  actual:   $ACTUAL" >&2
  exit 1
fi
echo "==> selector ok"

echo "==> packaging"
cp -r src/main/resources/. out/
mkdir -p dist
"$JAR" cf "dist/automobility-xaerofix-$MOD_VERSION.jar" -C out .
ls -l "dist/automobility-xaerofix-$MOD_VERSION.jar"
