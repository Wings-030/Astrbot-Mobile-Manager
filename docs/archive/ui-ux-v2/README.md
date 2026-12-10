# AstrBot Mobile Manager · UI/UX V2

> 归档记录（2026-12-10，v0.4.0-beta）：本目录保留 UI/UX V2 的实施计划、验收证据与历史待验范围；并非当前开发任务清单。现行 API 契约继续维护于 `docs/architecture/api/`。

Phase 1–7 已实施，Phase 7 已复验 Android 模拟器核心路径。各阶段的验证环境和待验项见[阶段路线图](phases/README.md)。

- [Phase 1 · 公共组件与导航基础修复](phases/PHASE_1.md)已通过代码级验证和 Android 模拟器受控验收。
- [Phase 2 · 四标签导航与一级页面重构](phases/PHASE_2.md)已通过隔离测试和 Android 打包，记录了四个一级页面的浅深色渲染。
- [Phase 3 · 日志控制台重构](phases/PHASE_3.md)已通过隔离测试、受控 Live 接口验证和 Android 打包，附浅深色控制台截图。真机交互、真实 AstrBot 服务端和系统文件保存待手动验收。
- [Phase 4 · 配置系统与快捷模型切换](phases/PHASE_4.md)接入配置翻译、分组规则和首页模型切换。设备与真实服务端待手动验收。
- [Phase 5 · 插件工作台与首页收藏](phases/PHASE_5.md)接入页面发现、收藏与置顶、概览常用插件和模块设置。真实插件及设备 WebUI 待手动验收。
- [Phase 6 · 连接表单与会话交互优化](phases/PHASE_6.md)统一三种连接入口的分组表单，并为 Demo 和 Live 会话提供列表编辑、下拉刷新与删除确认。设备与真实服务端待手动验收。
- [Phase 7 · 视觉打磨与最终整合](phases/PHASE_7.md)在 Android 模拟器操作 Demo 和受控 Live，打磨模型、日志和插件场景，复测 #13 连接恢复，并记录截图及待验范围。

## 文档入口

| 文档 | 内容 |
| --- | --- |
| [总体设计](DESIGN.md) | 产品定位、四标签信息架构、核心页面、Figma 对照与技术边界 |
| [阶段路线图](phases/README.md) | 七阶段顺序、依赖、专项计划与进度 |
| [关联 Issue](ISSUES.md) | GitHub 状态、源码线索、修复阶段与既有回归项 |
| [功能迁移清单](MIGRATION.md) | 旧入口、新归属、实际业务页面与待验证范围 |
| [验收标准](ACCEPTANCE.md) | 各阶段验收场景、运行验证边界及交付记录 |

## 需求来源与基线

- 需求来自随任务提供的《AstrBot Mobile Manager · UI/UX V2 分阶段改造方案》（`UI_UX_V2_PHASED_PLAN.md`）。本目录是面向实施的仓库内版本。2026-12-07 对照了仓库源码、GitHub Issue 和 Figma 画板。
- 归档时工作区的 `main` 为 [`3268c15`](https://github.com/Wings-030/Astrbot-Mobile-Manager/commit/3268c156f0235ed2edb0ed01bdd8498997fd3a05)，与需求整理基线一致。开始任一阶段前，按最新代码和 Issue 状态复核。
- 保留此前两套阶段记录的历史语境。旧 UI 的方案、覆盖与回归见 [原 UI 实施方案](../MOBILE_UI_PLAN.md)、[旧功能覆盖表](../MOBILE_UI_COVERAGE.md)、[旧 UI 回归记录](../MOBILE_UI_PHASE_7.md)。此前的架构 Phase 1–7 见 [架构重构归档](../architecture-refactor/ARCHITECTURE_PLAN.md)。现行上游契约与覆盖资料位于 [API 文档](../../architecture/api/)。
