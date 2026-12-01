# 移动姿势可见主体显示校准 — 2026-10-03

本轮用户明确授权修正 run_01、walk_02、jump_03 的渲染大小。Nook 1.0 静态 Pose；不改原 PNG、描述、来源、Asset/Pose ID 或分类，保留 [最终美术动作适配决定](ASSET_DESCRIPTION_CHANGE_RECORD.md) 的现有语义与baseline覆盖。

历史描述显示缩放均为1；当前工程scale分别为1.25、1.05、1.3。POSE_MAPPING.descriptionMetadataOverride显式登记previous/current；不将历史描述当作新参数，不写美术部描述。现有baseline808/1024、924/1024、769/1024保持，接触线仍距面板底24pt。

原渲染把整个PNG透明下缘限制在容器中，低baseline图受到额外缩小。改为基于缓存非零alpha轮廓限制可见内容，透明画布可越出但可见角色不被裁切；完整边界、爬墙、throw联合包络使用同一渲染布局重算。普通站坐参考的size未另做批量缩放。

测量前后、构建/运行证据见[点击升级与移动比例专项报告](../validation/CLICK_FLEE_MOVEMENT_SCALE_REPORT.md)。此决定只覆盖三项scale；其他历史语义override仍按前述美术决定记录解释。原图hash和45个runtime项不变。
