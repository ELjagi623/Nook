# 正式素材库

初始范围为当前 Nook 1.0 已接入的 48 张静态 Pose，不混入历史不同处理版本或 2.0 实验。入库不等于画稿质量问题已修复：14 张历史质量标记保留。

- `图片/`：仅有 48 张 PNG，统一平铺，沿用 lie_04.png 等原始编号，方便选择和拖入。
- `图片描述/<图片编号>/`：每张图一个文件夹，其中只有对应 PNG 和 描述.md。
- `索引.json`：准确 Pose ID、App Asset、SHA-256、描述路径及质量标记。`source` 保留历史兼容路径；`originalSource` 是物理车间 provenance；`productionSource` 是项目相对的当前接入来源。

两种视图各自保存真实 PNG 副本，均与既有来源及 App 生产 PNG 字节一致；不是链接，也不是重新导出。现有 lie_06 的正式语义仍是 fallen/interaction，不凭文件名改分类。

新素材先在生产车间完成。入库必须同时提供平铺图、逐图文件夹与描述、索引和一致的 SHA-256。未来名称可能冲突时用唯一素材 ID；同一 ID 的新处理版本必须先归档旧版并经核对，不能单边更新两份图片。未经批准不覆盖原始输入或自动修改 Nook/Assets.xcassets。

本轮仅整理资料；build 与验收报告见 [整理报告](../../docs/assets/MATERIAL_LIBRARY_ORGANIZATION.md)。

## 当前 App 接入入口

后续生产图片接入统一从本库 `图片/` 读取，按索引的 `asset` 映射发布到 `Nook/Assets.xcassets/<Asset>.imageset/<Asset>.png`，不按 angry_01 等原编号作为运行时资源名。

在项目根目录运行 `python3 scripts/sync_assets.py --check`（只读）；确认入库/索引/描述副本后运行 `python3 scripts/sync_assets.py --sync`（显式同步）。完整预检失败不更新任何 production PNG；通过后原子交换整个 catalog，保留 fallback 与其他资源。缺失 Image Set 不自动创建，新增 Pose 仍需单独审核 CharacterCatalog 与显示参数。描述语义冲突交 Commander，脚本不写 描述.md。

本地与 Xcode 构建均调用只读校验，不自动修复或同步。正式库不加入 App target，运行时继续加载 bundle / Asset Catalog。旧整理结果保留历史意义；当前规则见 [接入说明](../../docs/assets/ASSET_INTEGRATION.md)。
