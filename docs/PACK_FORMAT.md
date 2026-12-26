# 资源包格式 aimbridge-pack/1

ZIP 根目录放 `pack.json`，其余文件用相对路径引用。示例见 `packs/example-pack.zip`（由 `tools/example_pack.py` 生成）。

```json
{"format":"aimbridge-pack/1","id":"my-pack","name":"名称","version":"1.0.0",
 "author":"作者","source":"来源","license":"授权",
 "skills":{"kite":{"model":"kite/bird.glb",
   "sounds":{"cast":"kite/cast.wav","burst":"kite/burst.ogg"},
   "params":{"scale":1.2,"fuse":0.2},"burst":"#7dffc0"}}}
```

- id：小写字母、数字、`-`、`_`，最长 40。name、version、author、source、license 必填。
- 技能键：kite ember shard grenade rift bloom ray eye wave（依次对应风翎至暮潮）。
- 声音事件：cast fly bounce charge burst sustain destroy hit。fly 与 sustain 循环播放。建议单声道，立体声会削弱方向感。
- 模型：GLB 或 glTF（外部 bin、纹理须在包内）。骨骼、动画、材质和 PNG/WebP 纹理随模型载入，播放第一段动画并循环。
- params 的键与范围见 `core/tuning.gd` 的 SKILL。优先级：内置估算 < 资源包 < 用户修改。
- burst：普通闪光的亮幕色调。
- 缺失的模型或声音回退到内置资源。

限制：ZIP ≤ 48 MB，解压合计 ≤ 96 MB，单文件 ≤ 16 MB，≤ 256 项，纹理 ≤ 2048×2048，模型 ≤ 60000 三角面且 ≤ 256 节点。扩展名白名单 json png webp wav ogg glb gltf bin md txt。拒绝脚本、绝对路径、`..` 和符号链接。

尚不支持：粒子与拖尾配置、独立于模型的纹理替换。
