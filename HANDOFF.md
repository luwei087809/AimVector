# AimVector v0.2.2-alpha KITE 交接

基于用户上传的完整 v0.2.1 源码（含技能实验室、3D 声音、资源包），不是旧 GitHub v0.2.1 同名快照。保留旧数据路径与包名，并把已完成的签名候选构建流程带入。KITE 独立调校、测试与实际限制见 docs/KITE_V022.md 和 docs/TESTS.md。参考录屏只作私下分析，不放入工程和 APK。

# AimBridge v0.2.1-alpha 交接

## 已完成

- 斯凯：正式局只由 flash_lane 状态机按时间引爆。阅读 v0.2.0 源码未发现开火引爆路径，问题未能复现，若真机仍出现请附录屏。修复了相关隐患：来袭随机数与玩家打靶共用，开火会改变后续节奏；现用 lane.rng。支持随机引爆浮动。
- 凝视：按独立存续时间保留（原先引爆瞬间背身会直接消失），回看重新生效；中心固定清晰圆，外圈不透明深紫。
- 暮潮：只按波面横向偏移与玩家体积判定，与朝向无关。原地训练无法走位躲避，因此不计入总成功率。
- 资源包（core/packs.gd）、3D 音频（training/flash_sound.gd）、参数层（core/tuning.gd）、技能实验室与资源包页（ui/skill_pages.gd），入口在背闪设置页底部。
- 感知模式、间隔随机增加位于实验室“全局参数”。

## 未完成

- P2：九种技能仍是原创几何模型与合成占位音，未做手游级模型、动画、粒子。
- 反应时间按视觉/听觉拆分、提前背身单独统计、新增各项分项指标。
- 墙体间距与高度、墙角闪、脉冲弹碰撞与碰撞声、闪光颜色/恢复曲线/减少闪烁选项。
- 多技能同时在场；资源包粒子与拖尾配置；对象池之外的性能优化。
- 全部数值未经手游录屏校准；一加 Ace 6 未实测（含 ZIP 文件选择器、声像、延迟、帧率）。

# AimBridge v0.2.0-alpha 交接

基线为 5734585。继续使用 Godot 4.7.2、Android 包名 org.aimbridge.trainer、ARM64 与原工作区调试签名，versionCode 6。未对外发布。

## 本次改动

- 保留 0 至 6 的旧模式。新增编号 7，在 ui/screens.gd 的第八张卡片进入，原训练预设移至右上角。ui/flash_pages.gd 提供设置和分项报告。原输入、调校、相机和高刷请求保持不变。
- training/range.gd 按需创建一次 FlashLane。使用原来的六球池、相机中心射线、时钟和开火按钮。此模式只接受手动射击，其他模式自动命中偏好不变。普通靶在开口正前方，半径按视口与球径计算并限制在 0.84 场景单位内。若装置比目标更近，射线优先击毁可破坏装置。
- training/flash_rules.gd 集中管理估算表、弹道、碰撞与空间判定。training/flash_art.gd 以 SurfaceTool 烘焙刚性部件并重复使用，翅膀、鳍和花瓣独立旋转。training/flash_lane.gd 使用游戏有效时间调度发起、探测、空爆和恢复，声音由启动时预生成的 PCM 短音提供。training/flash_veil.gdshader 合成低亮度亮幕、电浆和收缩效果。training/flash_score.gd 分开统计每种来袭对象。
- 每局设置与历史沿用 core/profile.gd。现行 JSON 格式 AimBridge/5，兼容 AimBridge/3 与 AimBridge/4。本地配置缺失的新字段取默认值。成绩中的 flash_stats.types 使用整数类型编号。规则详见 docs/FLASH.md。
- bash tools/test.sh 会执行原四套脚本与 tests/v20.gd。桌面截图可运行 godot --rendering-method mobile --resolution 1584x720 --script tests/flash_capture.gd。截图写在 user://captures20/，测试控制时间仅用于绘制预览。构建命令为 bash tools/build.sh。
- 下一步先核验一加 Ace 6 上触控、文件选择器、温度、实际 FPS、遮罩显示及不同亮度体验。通过同一帧率的自有录屏估计时间和角度，记录样本与偏差后再调整规则表。禁止把估算值描述为实测或官方数值。

## 历史版本 AimBridge v0.1.4-alpha 交接

本地基线 ee21c32。Godot 4.7.2 stable，Android 包名 org.aimbridge.trainer，versionCode 5，ARM64。生成 Mobile 和 Compatibility 两个调试包，沿用本工作区的调试证书。没有上传仓库或发布 Release。

## 入口与规则

- main.tscn → ui/main.gd 保留原页面切换、输入与安全区计算。ui/screens.gd 绘制首页、模式选择、设置、训练和结算。ui/workshop.gd 保留调校场、预设、编辑和趋势。新增 ui/analysis_pages.gd 管理对比、回放及画质设置。
- 模式编号 0 是原视野内随机拉枪，1 精准微调，2 跟踪，3 Gridshot，4 世界坐标全向，5 反应速度，6 急停定位。旧版名字中的 360° 与其实际算法不符，因此保留 0 的算法和存档语义，新增编号 4。
- training/range.gd 的 aim 仍只调用原灵敏度积分一次。分段扫掠、轨迹记录和跟踪插值仅用于分析与判定。训练中的输入使用 screen_relative，调校场由 count 为零隔离射击路径。core/sensitivity.gd、core/input_trace.gd、core/turn_measure.gd、platform/mobile/Refresh.java 与基线一致。
- training/grid.gd 使用独立随机数生成器。core/experiment.gd 对每对轮次生成同一随机种子，使用固定单球、手动规则，排除不同击靶顺序引入的分支。每对可随机先后，参数显示可选。完成后清除活动状态，恢复常规设置，只有点选报告中的应用按钮才改动水平灵敏度。实验中断不保存未完成结果。
- core/trajectory.gd 用 PackedVector4Array 保存时间、展开偏航、俯仰和事件类型。最多 16384 个点，关闭后不采集。结算页读取有序快照，退出后不提供历史轨迹。连续旋转以展开角表示，球体标记映射到最近一圈。
- core/profile.gd 保存完整开局与结束配置及变化字段的首次检测时间。规则 4 区分模式、时间、自动与手动、球径、视野、宽高比、俯仰上限及每种模式附加参数。变更局保留记录，排除排名。近期记录上限 500。仍读取旧用户目录和 AimBridge/3 设置文件。AimBridge/4 新增 18 项字段，调整时同步维护 NEW_FIELDS、DEFAULTS 和 LIMITS。
- training/hall.gd 在主题或细节变化时重建静态表面。core/display_policy.gd 仅扩展渲染比例与抗锯齿控制。原窗口和 Surface 高刷请求未改。无网络权限、无广告、无在线服务。

## 验证和下一步

先读 docs/TESTS.md、docs/KNOWN_ISSUES.md、docs/ALGORITHM.md 和 docs/GRAPHICS.md。执行 bash tools/test.sh，再执行 bash tools/build.sh。中文界面修改后用 python tools/fonts.py 更新 OFL 字体子集。导出脚本使用干净的临时工程目录和本机 SDK。不要把签名文件放进项目。

优先在一加 Ace 6 上复核 Android 文件选择器、覆盖安装、真多指取消、挖孔屏与盲测遮蔽。记录不同目标 FPS 的引擎实际 FPS、系统 Hz、1% Low、温度及 CSV。建议后续用真机输入时间戳评估扫掠误差，再决定是否调整判定。不要改动实验增益来补偿帧率。
