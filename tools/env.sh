# Source this file: puts the project-local toolchain on PATH. Nothing global.
_PK_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export JAVA_HOME="$_PK_ROOT/toolchain/jdk"
export ANDROID_HOME="$_PK_ROOT/toolchain/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PUB_CACHE="$_PK_ROOT/toolchain/pub-cache"
export GRADLE_USER_HOME="$_PK_ROOT/toolchain/gradle-home"
export ANDROID_USER_HOME="$_PK_ROOT/toolchain/android-user"
export FLUTTER_SUPPRESS_ANALYTICS=true
export PATH="$_PK_ROOT/toolchain/flutter/bin:$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"
