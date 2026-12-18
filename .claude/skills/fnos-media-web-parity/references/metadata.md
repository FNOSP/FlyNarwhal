# 案例：编辑和刷新元数据

这是把 [通用流程](../SKILL.md) 落到一个功能的例子。下列字段来自本次 Web 调查和项目实现，复用前按当前版本核实。真实双端写入验证覆盖标题、简介、评分和相应锁；图片、人员和重刮项是后续验收清单，不能当作已有真实写入结果。

## 先查资源差异

从 `lib/ui/shared/metadata_dialog.dart` 的 `metadataActions` 查权限与入口，从 `lib/providers/metadata.dart` 的 `MetadataDraft.fields` 查适用字段。核对管理员、非管理员、未知类型、直播及加载中的用户信息。逐个走首页海报、媒体库、收藏、目录、电影/分集详情、剧集和季菜单；验证传入的是当前目标而非父级。

| 类型 | 图片 | 文本、日期和其他字段 |
|---|---|---|
| Movie / Video | 封面、背景、Logo | 标题、简介、评分、上映日期、国家/地区、类型、分级、演职员 |
| TV | 封面、背景、Logo | 标题、简介、评分、首播/末播、国家/地区、类型、分级 |
| Season | 封面 | 标题、简介、评分、日期、演职员 |
| Episode | 剧照作为封面 | 标题、简介、日期 |
| Directory | 封面、Logo | 无普通文本表单 |

## 请求对照样例

相对 `/v/api/v1`，代码入口在 `lib/core/constants/app_constants.dart` 及 `lib/data/datasources/remote/`。以下是排查索引，不直接拼接请求操作真实资料。逐项区分 Network 实测、提交前序列化、代码推断及真实回读。

| 动作 | 方法和路径 | 核对点 |
|---|---|---|
| 打开编辑器 | POST `/item/getEditDetail` | `item_guid`；名称像 GET 实际为 POST；保留原始选项、锁和引用 |
| 保存 | POST `/item/saveEditDetail` | `item_guid` 加规定的全量文档，既非只发改动字段，也非原样回传所有响应键 |
| 保存后详情 | GET `/item/{guid}` | 网页观察到按目标读取；对照 `title`、`overview`、`vote_average` 和图片映射 |
| 刷新 | POST `/item/refresh` | `item_guid` 和数字 `refresh_mode`，0 全部替换，1 仅补缺；受理与完成分开 |
| 云端候选 | POST `/image/temp/getFromCloud` | `guid`、小写 `category`、`photo_type` 为 `posters`、`backdrops`、`logos` 或分集 `stills` |
| 上传与预览 | POST `/image/temp/upload`，GET `/image/temp/{filename}` | multipart 的 `file` 和单数 `image_type`：`poster`、`backdrop`、`logo`。临时预览使用 `filename`，最终字段提交 `hash_path` |
| 视频重新截帧 | POST `/image/temp/genScreenshot` | `item_guid`；这是生成业务封面，不是调试截图 |
| 演职员与类型 | POST `/person/search`、`/person/create`、`/tag/custom/genres/batch` | 搜索 `keyword/page/page_size`；新人物 `name` 和可选 `profile_path`；类型 `values` 转数字 ID。公共实体创建可能不可逆 |

核对 `MetadataDraft.payload()` 中的文本、`genres/credits/production_countries` 列表、对应 `*_locked` 布尔值、`is_official`、`trim_id`、`poster_type`、`poster_list`、`job_types_opts`、`content_rating_opts` 和数值 `rating`。适用字段控制 UI 与全锁范围，提交文档可能还需保留未显示的键。当前编辑器的新读可与保存前完整快照逐项比对，不要把某次样本的键数当成通用断言。

## 字段与影响检查表

每一行都按 [验证手册](verification.md) 对照两端。先单字段，再组合；每次先测取消，获准后再测确认、自动回显、重新读取、未改项和恢复。提交图片前先确认原图引用可恢复，否则用替身或一次性样本。

- [ ] **封面**：有图、无图、清除、搜索替换、上传裁剪、取消；看列表海报及详情，核对 `posters` 与列表 `poster`、`poster_list`、`poster_type`；区分目录拼图、视频截帧和分集剧照。
- [ ] **背景**：单独替换 `backdrops`；核对详情背景、裁剪、渐变、空图回退及缓存更新，封面和 Logo 不应误变。
- [ ] **Logo**：单独替换 `logos`；核对透明通道、原比例、详情实际展示及清除后标题回退。不能用临时预览证明最终生效。
- [ ] **三类图片交互**：分别悬停、移出和键盘聚焦；检查遮罩、三行说明、比例、工具顺序、清除/搜索/本地上传、Tooltip、命中区域和禁用态。核对 JPG/JPEG/PNG/WebP、5 MB 边界、损坏文件、裁剪移动和失败重试。
- [ ] **标题**：空白必填、首尾空格、清除、2000 字边界、长标题截断；分别从前台列表和已打开详情发起，重开编辑器核对。
- [ ] **简介**：多行、换行、空值、表情计数、5000 字边界、内外滚动条、长文滚动末尾；检查详情展开和重开，卡片不显示简介时记不适用。
- [ ] **评分**：空值清除提交数值 0；显式输入 0、0.1、8.3、10、超界和两位小数；失焦校验，列表与详情一位小数、无评分隐藏。不要混用 `rating` 与 `vote_average`。
- [ ] **锁**：修改单项自动锁、显式解锁、全锁/全解锁、逐项锁满、全锁后解一项。仅聚合适用字段；全锁后图片和文本锁图标均变蓝，解一项总开关关闭；锁定保护刷新，不直接推断输入应禁用。
- [ ] **日期与选择器**：日历、清空、未来日期、TV 首末顺序、国家/类型筛选和多选、分级单选、空结果、新类型 ID、焦点退出与错误定位。
- [ ] **演职员**：正常/空/失败头像，演员角色与其他职务，搜索、新增、头像裁剪、编辑、删除、取消；从头像、姓名、角色、手柄拖整卡，按钮不触发拖拽。检查反馈、让位、边缘自动滚动、取消、键盘、零基 `order` 及重开顺序。
- [ ] **弹窗**：与同主题其他弹窗并排核对背景、玻璃、边框、标题、主次按钮、底部开关。浅色、深色、绘画主题、窄窗口和高缩放下验证。清空按钮只在正确的悬停/焦点条件出现；可点击控件为手型，输入为文本，拖动为移动。
- [ ] **传播**：首页、收藏各缓存页、媒体库、子目录、已打开详情和之后进入的详情分别核对；不丢媒体流、播放入口、筛选、排序、分页、滚动和其他条目。失败不显示成功，不重复创建已完成的资源。

## 刷新要测什么

仅在单独授权且有可控样本时执行真实重刮。每个模式从相同基线开始，使用有可识别来源值的样本。**不要预设「全部替换」必定覆盖锁，也不要把一次延迟查询当作任务完成。** 对封面、背景、Logo、标题、简介、评分、日期、标签、演职员分别复制下表，在每格填 Web / Flutter 的前值、最终值和锁状态；没有来源值时注明无法判定。

| 用例 | 已有且锁定 | 已有未锁 | 缺失且锁定 | 缺失未锁 |
|---|---|---|---|---|
| 取消 | 无提交 | 无提交 | 无提交 | 无提交 |
| 全部替换 0 | 待测 | 待测 | 待测 | 待测 |
| 仅补缺 1 | 待测 | 待测 | 待测 | 待测 |

- [ ] 对照默认选项、说明、取消、确认、重复点击、失败提示、受理与最终状态。记录完成信号和等待上限，未完成就报未确认。
- [ ] 比较两端最终字段、所有锁、图片实际内容、人物顺序、列表和详情可见变化、其他条目及持久化。检查是否只是内存旧图或缓存未失效。
- [ ] 恢复前确认后台任务不会稍后覆盖恢复值。不可保证时只用获准的一次性夹具，并报告剩余影响。

## 这次踩过的坑与回归入口

| 现象 | 根因 | 修复与复测 |
|---|---|---|
| 弹窗看着像网页，悬停却缺说明、图标不对 | 只比对静态截图，用了近似图标 | 对照真实悬停 DOM 和 SVG，复用 `MetadataIcon`、已有 Semi 资源，分别检查三张卡片的文案和操作 |
| 全锁后部分图标颜色不变 | 只看总开关，未逐项检查图片和字段锁的派生状态 | `MetadataDraft.fields` 聚合适用锁；使用项目业务蓝色 `appDialogPrimaryColor`，对话框其余部分跟随主题 |
| 简介滚动条压字 | 外层表单和内部输入框各有滚动条，给外层留白解决不了内层 | 找到 `_OverviewScrollBehavior.buildScrollbar`，给其 child 右侧留 12 逻辑像素并协调输入框末端 padding；用长文真机检查 |
| 头像为空时样式错误 | 用通用联系人图标替代了项目人物资源 | 复用 `assets/images/person_placeholder.png`，覆盖空路径、加载失败和拖拽反馈，按像素比解码头像 |
| 只有手柄能拖，或拖动后不换位 | 可拖区域过窄；`onWillAcceptWithDetails` 可能早于 `onDragStarted` | 整卡拖动、独立按钮、列表级 `DragTarget`，进入时按类型和禁用态判断，放下时再核实来源。用固定槽位计算、边缘滚动后重新定位，取消不改顺序 |
| 鼠标测试找不到按钮或触发 MouseTracker 断言 | 操作只在悬停时构建；测试遗留前一个指针 | `createGesture(kind: PointerDeviceKind.mouse)` 后 `addPointer`、`moveTo`、pump、点击唯一键，结束 `removePointer`。检查命中区的 `debugDeviceActiveCursor`，不要只查包装组件 |
| 选择器、日期、清空和校验与网页不同 | 仅实现了能输入的文本框 | 用 `FlyoutTarget` 绑定控制器，真实点选日历和过滤项，核对失焦错误、首个无效项滚动定位、焦点与悬停退出 |
| 本地预览正确但保存链不完整 | 临时文件名、最终哈希、上传类型与候选类型不是同一字段 | 分开预览与提交；确认时处理待上传图片、头像和人物，已成功步骤保留 ID 供重试，不提交 `_pendingAvatar` 等本地对象 |
| 更新卡片可能丢流或让详情继续读旧值 | `MediaItem.toJson()` 的嵌套流仍为对象，解析需要 Map；详情另有缓存 | `ItemMetadataUpdate.apply` 显式序列化 `media_stream`；按 GUID 失效详情，检查 `GlobalRefreshManager` 的各消费者和新读 |
| 临时截图代码和业务截帧容易混淆 | 两者名称都有 screenshot | 检查调用链，保留正式的 `genScreenshot`；移除本次临时测试入口、绝对路径、调试脚本及样本标记，保留正式回归测试 |

相关测试在 `test/ui/shared/metadata_{dialog,images,credits,mouse,parity}_test.dart`。从项目根运行：

```bash
flutter test --no-pub test/ui/shared/metadata*test.dart test/ui/features/home/media_library_cover_test.dart -r expanded
```

这些测试覆盖本地行为和替身数据源。真实保存、回读、任务完成与恢复仍按双端手册单独记录。

## 管理版本复刻新增踩坑

以下是另一轮功能复刻经验，不改变上面的元数据案例；复用类名和接口前先核对当前代码。

| 现象 | 根因 | 解决办法与预防 |
|---|---|---|
| 管理版本主弹窗的按钮、布局和其他弹窗不一致 | 列表弹窗手写 `Row` 和 `AppButton`，未走统一按钮样式；`_primary`、`_secondary` 是私有构造，不能直接复用 | 在 `app_dialog.dart` 抽公开 `AppDialogActionButton` 和支持任意 Widget 内容的 `AppContentDialog`，迁移主弹窗并复用主题与玻璃效果；今后复合弹窗也先扩展公共组件，不单独手写一套 |
| 未选中版本时主按钮仍亮蓝，禁用次按钮文字也偏亮 | 只验证 `enabled` 和不可点击，未单独核对禁用态前景、背景和透明度 | 按亮色、暗色和玻璃主题分别核对禁用色，修复公共按钮并添加颜色回归测试；同时实机验证而非仅检查布尔状态 |
| 文件位置显示原始 `/volN/uid/...`，与网页可读路径不一致 | 服务端原始路径未经过授权目录映射 | 复用 `FnDataConvertor.formatFileLocation` 和 `authorizedDirsProvider`，对照网页展示及映射缺失情况；不要自行拼接路径前缀 |
| 选中搜索结果就误以为已匹配 | 内层搜索弹窗的确定只修改外层草稿，最终确认才发写请求 | 分别记录内层选择、取消、外层确认和实际请求；草稿与服务端状态隔离，测试两层取消均不写入 |
| 保存成功后列表或其他入口可能继续显示旧版本 | 版本成员关系发生变化，但详情缓存和列表刷新是独立环节；弹窗被提前关闭也可能遗漏刷新 | 按受影响 GUID 失效缓存并传播刷新；提交期间保护关闭路径，分别验证当前页自动回显、其他入口及新鲜服务端回读 |
| 长路径或多版本使弹窗内容溢出 | 文件列表和嵌套弹窗未限制高度或滚动范围 | 使用可滚动、受约束的内容区，验证小窗口、长路径和多行版本，按钮保持可见可操作 |
| 两个禁用按钮看似都不可点，却无法证明视觉一致 | 启用状态测试与实际渲染颜色是不同断言 | 同时覆盖 enabled、前景色、背景色、点击行为和主题变化；在真实桌面与网页对应状态比较 |

相关回归入口包括 `test/ui/shared/app_content_dialog_test.dart`、`test/ui/shared/manage_versions_dialog_test.dart`、`test/ui/manage_versions_match_dialog_test.dart` 和 `test/data/datasources/remote/media_item_file_test.dart`。这些测试不能替代真实服务器写入、回读和持久化验证。
