# Android 固定签名发行候选流程

普通 Debug CI 保留原测试与调试包，并用一次性本地测试密钥额外自检两种 release 导出（不上传此测试包）；现有公开 Release 不变。新增 Android Release Candidate 工作流仅用于构建经过固定签名与校验的 Android ARM64 候选包，不自动发布。不得将调试密钥、口令、keystore 或实际私钥提交到公开仓库。

## 一次性配置（由仓库所有者完成）

1. 使用可信的本地 JDK keytool 或 Android Studio 生成并备份长期签名密钥（别名、keystore 和密钥口令均须妥善保管；建议库和密钥条目口令一致）。如果希望覆盖现有 APK，必须先有该 APK 的原始签名私钥，证书或 APK 不能还原私钥。已发布的 CI 临时 debug 密钥不可假设可取得。
2. 在 GitHub 仓库 Settings → Environments 创建 `android-release`，限制部署分支为 `main`。不要把签名秘密放入公开文件或聊天；不要在未配置分支限制时运行签名。仅在该 environment 中添加以下 secrets 与 variable：
   - Secret `ANDROID_RELEASE_KEYSTORE_B64`：长期签名 keystore 的 Base64 内容（Base64 并非加密，应按密钥保护）。
   - Secret `ANDROID_RELEASE_KEYSTORE_USER`：别名。
   - Secret `ANDROID_RELEASE_KEYSTORE_PASSWORD`：口令。
   - Variable `AIMVECTOR_CERT_SHA256`：可信签名证书的 SHA-256 指纹（64 个十六进制字符，允许冒号分隔）。请从本地密钥库证书独立核对，不是 APK 文件哈希。
3. 保证签名主机和 GitHub environment / 受信任 main 分支由仓库所有者控制；限制可修改发布工作流的人员。密钥备份必须可恢复，勿在 Actions 日志中输出密钥或口令。

## 构建和验收

- 缺少或错配密钥、口令或证书指纹时，发行构建必须失败，不能回退到临时调试密钥。
- 新的发行候选流程只能在 main 手动运行。普通 PR 和 main debug 构建不访问发行秘密。候选 APK 使用 release 模板和 Godot 正式导出，两种渲染器均校验签名、非 debuggable、16 KB 对齐、权限与架构。
- 在正式新版本前，将两个 export presets 的 versionCode 同步递增，版本名称同步更新；包名保持 org.aimbridge.trainer。
- 核对每个候选 APK 的证书后，按 [真机验收](ANDROID_ACCEPTANCE.md) 使用无旧数据的测试机实测。候选 artifact 不等于已公开发布；手动发布须在验收通过后单独进行。
- 旧版异签覆盖不会通过；不要卸载已有记录的旧包。配置 JSON 不包括最近 500 局、最佳成绩及三个预设槽，现版本没有完整数据导入导出功能。首个固定签名版本只能建立升级基线；待下一同签名且版本号递增的 APK 实测覆盖保档。

官方参考：[Godot Android 导出](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html#environment-variables)、[Android apksigner](https://developer.android.com/tools/apksigner)、[GitHub Environments](https://docs.github.com/en/actions/deployment/targeting-different-environments/managing-environments-for-deployment)。
