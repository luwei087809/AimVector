# 本地构建与安装

## 运行工程

使用 Godot 4.7.2 stable 标准版，导入根目录的 project.godot。首次导入会生成 .godot 缓存。中文字体、图形与脚本均已随源码提供。编辑器运行主场景即可查看界面。桌面默认首选 Mobile，无 Vulkan 时可从命令行切换。

```bash
godot --headless --editor --import
godot --rendering-method gl_compatibility
```

## Linux 上导出两个 Debug APK

1. 安装 Godot 4.7.2、同版本官方导出模板、JDK 21、Android SDK 命令行工具、Python 3、Bash、GNU coreutils、sed、awk 和 unzip。可在编辑器「管理导出模板」中安装模板。非 Gradle 导出需要 Android 的 debug 和 release 模板。
2. 设置本机 JAVA_HOME、ANDROID_HOME，将 Godot 和 Android 工具加入 PATH。下列目录需与电脑上的实际位置对应。

```bash
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"
godot --version
```

3. 首次运行时检查 Godot 的编辑器设置「导出 → Android」中 Java SDK 和 Android SDK 路径。编辑器会生成本机调试密钥。密钥只保存在开发机，禁止放入仓库。
4. 从工程根目录执行以下命令。Godot 的命令名不同时，可设置环境变量 GODOT 为可执行文件绝对路径。

```bash
bash tools/test.sh
bash tools/build.sh
```

导出脚本在 build 目录下临时复制运行所需文件，不修改源工程。Compatibility 步骤会同时切换工程和 mobile 覆盖值，保证 Android 清单、启动参数、渲染器一致。脚本通过 JDK 和 Android SDK 36 的 d8 编译 platform/mobile/Refresh.java，运行 7 项显示模式选择检查，并将生成的 DEX 加入官方模板的临时副本。可通过 GODOT_ANDROID_TEMPLATE 指定 android_debug.apk 的绝对路径。原模板保持不变。无需 Gradle 或 NDK。直接在编辑器使用标准模板导出时只保留 Surface 请求，完整的窗口选模、刷新率上限诊断与 Surface 重建处理需要运行构建脚本。

若仅需移动版可执行 `bash tools/build.sh Mobile`。默认完整构建生成 `build/AimVector-Mobile-debug.apk` 和 `build/AimVector-Compatibility-debug.apk`。脚本检查签名、16 KB ZIP 对齐、包名、横屏、渲染器、ARM64 ABI、权限请求并打印 SHA-256。

## 安装

开启手机的开发者选项和 USB 调试，连接后在手机上确认调试授权。先检查设备列表，然后只安装一款。

```bash
adb devices -l
adb install -r build/AimVector-Mobile-debug.apk
```

如有图形兼容性问题，可用同批次兼容包覆盖。

```bash
adb install -r build/AimVector-Compatibility-debug.apk
```

也可直接在设备文件管理器中打开可信 APK。应用包名 `org.aimbridge.trainer`，版本 0.2.1-alpha，版本号 7，最低 API 24，目标 API 36。不同电脑或不同 CI 构建通常使用不同调试密钥，无法直接覆盖安装。卸载会清除本地配置和成绩，操作前请先核对需要保留的内容。

## 自动化

`.github/workflows/android.yml` 面向 Ubuntu 24.04，支持手动触发、main 推送和拉取请求。工作流校验编辑器与模板 SHA-512，运行相同的测试和构建脚本，仅上传两个调试 APK 作为保留七天的工作流产物。CI 使用临时调试密钥，产物仅用于测试，不能保证覆盖原签名的安装包。没有发布 Release、部署仓库或上传私钥的步骤。首次下载开发工具需要联网，运行应用全程离线。
