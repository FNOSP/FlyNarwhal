// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get videoDownloadPaused => '已暂停';

  @override
  String get videoDownloadResume => '继续下载';

  @override
  String get videoDownloadSelect => '多选';

  @override
  String get videoDownloadSelectAll => '全选';

  @override
  String get videoDownloadUnselect => '取消全选';

  @override
  String get videoDownloadConfirm => '确认删除';

  @override
  String get videoDownloadRemoveHint => '未完成的下载将停止，已保存的文件会保留。';

  @override
  String get videoDownloadAction => '下载';

  @override
  String get videoDownloadDisclaimer => '免责声明';

  @override
  String get videoDownloadTerms =>
      '请注意，如果由于下载、分享或传播内容违反相关的版权法律和规定，您需自行承担全部责任。飞牛和飞鲸影视不对因使用本应用程序或下载的内容所引发的任何后果承担责任。\n请理解并同意此声明后，再继续下载内容。';

  @override
  String get videoDownloadAgree => '同意并继续';

  @override
  String get videoDownloadTitle => '下载视频';

  @override
  String get videoDownloadQuality => '下载分辨率';

  @override
  String get videoDownloadDirectory => '保存位置';

  @override
  String get videoDownloadInvalidDirectory => '请选择或输入有效的绝对目录路径。';

  @override
  String get videoDownloadPickerFailed => '无法打开目录选择器，请手动输入路径。';

  @override
  String get videoDownloadChooseFolder => '选择保存位置';

  @override
  String get videoDownloadChooseShort => '选择…';

  @override
  String get videoDownloadLoadFailed => '无法获取下载画质';

  @override
  String get videoDownloadError => '无法创建下载任务，请重试';

  @override
  String get videoDownloadAdded => '已添加下载，可在标题栏查看进度';

  @override
  String get videoDownloadDuplicate => '该画质已在下载中';

  @override
  String get videoDownloadTasks => '下载任务';

  @override
  String get videoDownloadActive => '下载中';

  @override
  String get videoDownloadCompleted => '已下载';

  @override
  String get videoDownloadEmpty => '暂无下载任务';

  @override
  String get videoDownloadEmptyCompleted => '暂无已下载的视频';

  @override
  String get videoDownloadPreparing => '准备中';

  @override
  String get videoDownloadWaitingForTranscode => '等待转码';

  @override
  String videoDownloadTranscoding(int percent) {
    return '转码中 $percent%';
  }

  @override
  String get videoDownloadFailed => '下载失败';

  @override
  String get videoDownloadCancelled => '已取消';

  @override
  String get videoDownloadRemove => '删除任务';

  @override
  String get videoDownloadDeleteTitle => '删除下载任务';

  @override
  String videoDownloadDeleteBody(String title) {
    return '确定要删除下载任务「$title」吗？';
  }

  @override
  String get videoDownloadDeleteFiles => '是否同时删除已下载的文件';

  @override
  String get videoDownloadDeleteFilesHint => '包含未下载完的临时文件和已下载完成的视频文件，删除后无法恢复。';

  @override
  String get videoDownloadDanmaku => '同时下载弹幕';

  @override
  String get videoDownloadDanmakuFailed => '弹幕下载失败，已仅下载视频';

  @override
  String get localPlayerAudio => '音频';

  @override
  String get localPlayerSubtitle => '字幕';

  @override
  String get localPlayerTrackOff => '关闭';

  @override
  String get localPlayerTrackAuto => '自动';

  @override
  String get localPlayerDanmakuUnavailable => '无可用弹幕';

  @override
  String get posterRematched => '已重新匹配';

  @override
  String get posterRefreshToView => '请刷新后再查看';

  @override
  String get manualMatchMovie => '手动匹配影片';

  @override
  String get manualMatchSearchHint => '请输入影片名称';

  @override
  String get manualMatchCollapse => '收起';

  @override
  String get manualMatchSearchTitle => '搜索要匹配的影片';

  @override
  String get manualMatchFailed => '匹配失败，请重试';

  @override
  String get manualMatchOptional => '选填';

  @override
  String get manualMatchSpecials => '（特别篇请填入“0”）';

  @override
  String get manageVersionsTitle => '管理版本';

  @override
  String manageVersionsCount(int count) {
    return '共 $count 个版本';
  }

  @override
  String get manageVersionsLoading => '正在加载版本';

  @override
  String get manageVersionsEmpty => '暂无版本';

  @override
  String get manageVersionsFailed => '加载版本失败';

  @override
  String get manageVersionsUnmatch => '解除与当前影片的匹配';

  @override
  String get manageVersionsMatch => '匹配为其他影片';

  @override
  String manageVersionsDeleteTitle(String title, int count) {
    return '删除 《$title》 的 $count 个版本';
  }

  @override
  String get manageVersionsDeleteDescription =>
      '从媒体库移除后，所选视频文件将不再被扫描添加到当前媒体库中。请确认是否同时删除关联的视频文件。';

  @override
  String get manageVersionsRemoveAndDelete => '移除并删除文件';

  @override
  String get manageVersionsRemoveOnly => '仅移除';

  @override
  String get manageVersionsUnmatchTitle => '解除影片匹配';

  @override
  String get manageVersionsUnmatchDescription =>
      '解除后视频将以文件形式展示，并出现在“其他”分类中。该视频将不再自动匹配影片，可手动重新匹配。';

  @override
  String get manageVersionsConfirmUnmatch => '确认解除';

  @override
  String get manageVersionsManualMatch => '手动匹配';

  @override
  String get manageVersionsLocation => '文件位置';

  @override
  String manageVersionsFileCount(int count) {
    return '共 $count 个';
  }

  @override
  String get manageVersionsViewAll => '查看全部';

  @override
  String get manageVersionsMatchInfo => '匹配影片信息';

  @override
  String get manageVersionsType => '类型';

  @override
  String get manageVersionsMovie => '电影';

  @override
  String get manageVersionsTv => '电视节目';

  @override
  String get manageVersionsName => '影片名称';

  @override
  String get manageVersionsNoResults => '暂无搜索结果';

  @override
  String get manageVersionsSeason => '季';

  @override
  String get manageVersionsEpisode => '集';

  @override
  String get manageVersionsSeasonHint => '请输入季数';

  @override
  String get manageVersionsEpisodeHint => '请输入集数';

  @override
  String get manageVersionsInvalidEpisode => '集数不能为 0';

  @override
  String manageVersionsAddedAt(String date) {
    return '添加于 $date';
  }

  @override
  String get appTitle => '飞鲸影视';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsScanDirectoriesSearch => '搜索扫描目录';

  @override
  String settingsScanDirectoriesCount(int count) {
    return '已选 $count 个目录';
  }

  @override
  String get settingsSearchPlaceholder => '查找设置';

  @override
  String get settingsSectionAccount => '账号';

  @override
  String get settingsSectionAppearance => '外观';

  @override
  String get settingsSectionGeneral => '通用';

  @override
  String get settingsLanguageTitle => '语言';

  @override
  String get settingsLanguageCaption => '选择应用界面的显示语言';

  @override
  String get settingsSectionServer => '服务器';

  @override
  String get settingsSectionPrivacy => '隐私与安全';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsAccountUnloaded => '未加载用户信息';

  @override
  String get settingsAccountUnloadedCaption => '登录后将在首页自动完成用户信息校验';

  @override
  String get settingsAccountAdminBadge => '管理员';

  @override
  String get settingsAccountSignOut => '退出登录';

  @override
  String get settingsAccountSignOutCaption => '退出当前账号';

  @override
  String get settingsAccountSignOutConfirm => '确认退出当前帐号？';

  @override
  String get settingsAppearanceThemeMode => '主题模式';

  @override
  String get settingsAppearanceThemeModeCaption => '切换浅色、深色，或跟随系统外观';

  @override
  String get settingsAppearanceFollowSystem => '跟随系统';

  @override
  String get settingsAppearanceManual => '手动设置';

  @override
  String get settingsAppearanceColor => '颜色';

  @override
  String get settingsAppearanceColorCaption => '请选择主题颜色';

  @override
  String get settingsAppearanceDark => '深色';

  @override
  String get settingsAppearanceLight => '浅色';

  @override
  String get settingsAppearanceNavStyle => '导航栏样式';

  @override
  String get settingsAppearanceNavStyleCaption => '请选择导航视图布局';

  @override
  String get settingsAppearanceShellFrostedGlass => '磨砂玻璃效果';

  @override
  String get settingsAppearanceShellFrostedGlassCaption => '让标题栏和侧边栏使用半透明磨砂背景';

  @override
  String get settingsAppearanceDetailsLiquidGlass => '播放详细信息面板启用液态玻璃效果';

  @override
  String get settingsAppearanceDetailsLiquidGlassCaption =>
      '开启后播放详细信息面板使用带动画的液态玻璃样式，关闭则使用静态毛玻璃样式';

  @override
  String get settingsGeneralFontSize => '字体大小';

  @override
  String get settingsGeneralFontSizeCaption => '调整应用整体文字大小';

  @override
  String get settingsGeneralShortcuts => '快捷键设置';

  @override
  String get settingsGeneralShortcutsCaption => '自定义快捷键';

  @override
  String get settingsGeneralCustomize => '自定义';

  @override
  String get settingsGeneralResetImageCache => '重置图片缓存';

  @override
  String get settingsGeneralResetImageCacheCaption => '清理已缓存的图片，浏览时将重新从服务端加载图片';

  @override
  String get settingsGeneralResetImageCacheButton => '重置';

  @override
  String get settingsGeneralResetImageCacheSuccess => '图片缓存已重置';

  @override
  String get settingsServerEnable => '启用飞鲸服务端';

  @override
  String get settingsServerEnableCaption => '启用后可连接飞鲸服务端实现智能识别片头/片尾、弹幕等功能支持';

  @override
  String get settingsServerAddress => '飞鲸服务端地址';

  @override
  String get settingsServerAddressHttpsRequired => '必须使用 HTTPS 地址';

  @override
  String get settingsServerAddressIncomplete => '请填写完整的服务端 URL';

  @override
  String get settingsServerAuthCode => '授权码';

  @override
  String get settingsServerAuthCodePlaceholder => '填写授权码';

  @override
  String get settingsServerAuthCodeFilled => '已填写飞鲸服务端授权码';

  @override
  String get settingsServerAuthCodePrompt => '填写飞鲸服务端授权码';

  @override
  String get settingsServerAuthCodeLabel => '请输入飞鲸服务端授权码：';

  @override
  String get settingsServerAuthCodeHint => '请点击飞鲸服务端页面的「授权码管理」，生成授权码后粘贴到此处。';

  @override
  String get settingsServerAuthCodeHelp =>
      '打开飞牛 OS 桌面中的「飞鲸影视」，点击「授权码管理」进入授权管理页，为这台客户端生成新授权码（只展示一次），复制后粘贴到此处。旧版授权码仍可连接，但弹幕、片头片尾与预览图能力需换用新授权码。\\n新授权码需要服务端版本 >= 2.1.0；更低版本的服务端请继续使用旧版授权码。';

  @override
  String get authCodeInvalid => '授权码无效，请检查后重新输入';

  @override
  String get authCodeExpired => '授权码已过期，请在服务端管理页重新生成';

  @override
  String get authCodeDisabled => '授权码已被停用，请联系服务端管理员';

  @override
  String get authCodeDeviceMismatch => '授权码已绑定其他设备，无法更换。请联系管理员为当前设备生成新的授权码';

  @override
  String get authCodeRateLimited => '失败次数过多，请稍后再试';

  @override
  String get authCodeReplayed => '请求已过期或重复，请重试';

  @override
  String get authCodeReadOnly => '当前授权码为只读权限，无法修改服务端配置';

  @override
  String get authCodeActivateSuccess => '授权码激活成功';

  @override
  String get authCodeActivateFailed => '授权码激活失败';

  @override
  String get authCodeServerTooOld => '当前服务端不支持新版授权码，请先升级服务端';

  @override
  String get settingsServerAuthCodeName => '授权码名称';

  @override
  String get settingsServerAuthCodeExpiry => '有效期';

  @override
  String get settingsServerAuthCodePermanent => '永久';

  @override
  String get settingsServerAuthCodeScope => '权限';

  @override
  String get settingsServerAuthCodeScopeReadOnly => '只读';

  @override
  String get settingsServerAuthCodeScopeReadWrite => '读写';

  @override
  String get settingsServerAuthCodeActivating => '正在激活授权码…';

  @override
  String get legacyAuthBannerTitle => '授权系统已更新';

  @override
  String get legacyAuthBannerBody => '请从服务端重新生成新的授权码才可正常使用服务端能力（弹幕、片头片尾、预览图）。';

  @override
  String get legacyAuthPromptTitle => '授权系统已更新';

  @override
  String get legacyAuthPromptBody =>
      '当前使用的旧版授权码已受限：弹幕、片头片尾识别与预览图能力已关闭。请在服务端管理页生成新的授权码，并在设置中替换，即可恢复全部能力。';

  @override
  String get legacyAuthPromptDismiss => '稍后处理';

  @override
  String get legacyAuthPromptGoSettings => '去设置';

  @override
  String get legacyAuthDeprecatingBannerTitle => '旧版授权方式即将停用';

  @override
  String get legacyAuthDeprecatingBannerBody =>
      '当前使用的旧版授权方式将在未来版本中停用。请尽快在服务端管理页生成新的授权码，并在设置中替换。';

  @override
  String get legacyAuthDeprecatingPromptTitle => '旧版授权方式即将停用';

  @override
  String get legacyAuthDeprecatingPromptBody =>
      '当前使用的旧版授权方式将在未来版本中停用。请尽快在服务端管理页生成新的授权码，并在设置中替换。';

  @override
  String get authCodeLegacyDisabled => '旧版授权方式已停用，请在服务端管理页生成新的授权码并在设置中替换。';

  @override
  String get settingsServerTest => '测试';

  @override
  String get settingsServerTesting => '测试中';

  @override
  String settingsServerTestSuccess(String version) {
    return '飞鲸服务端连接成功，当前服务端版本号：$version';
  }

  @override
  String settingsServerTestConnectFailed(String error) {
    return '飞鲸服务端连接失败：$error';
  }

  @override
  String get settingsServerUnreachable => '飞鲸服务端无法访问';

  @override
  String settingsServerUpdateAvailable(String version) {
    return '发现新的服务端版本「$version」，请到飞牛应用中心更新飞鲸影视服务端，如发现应用中心没有更新的版本，请耐心等待服务端审核通过';
  }

  @override
  String settingsServerVersionProbeFailed(String error) {
    return '获取飞鲸服务端版本失败：$error';
  }

  @override
  String get settingsPrivacySslTitle => 'SSL 证书信任列表';

  @override
  String get settingsPrivacySslCaption => '服务器证书校验失败时可加入信任，在此管理';

  @override
  String settingsPrivacySslTrustedCount(String count) {
    return '已信任 $count 张证书';
  }

  @override
  String get settingsPrivacyManage => '管理';

  @override
  String get settingsPrivacyDescription => '管理证书信任，了解设备信息的使用方式。';

  @override
  String get settingsPrivacyStatementCaption => '查看应用收集和使用硬件信息的说明';

  @override
  String get settingsPrivacyStatement => '隐私声明';

  @override
  String get settingsPrivacyStatementBody =>
      '为了改进软件性能，我们会收集部分硬件信息（如 CPU、GPU 型号等）作为参考依据。这些信息将仅用于优化软件，不会涉及个人隐私。';

  @override
  String get settingsPrivacyGitHubProxy => 'GitHub 资源代理';

  @override
  String get settingsPrivacyGitHubProxyCaption => '仅用于安装包下载';

  @override
  String get settingsPrivacyProxyAddress => '代理地址';

  @override
  String get settingsAboutVersion => '当前版本';

  @override
  String get settingsAboutCheckUpdate => '检查更新';

  @override
  String get settingsAboutChangelog => '更新日志';

  @override
  String get settingsAboutChangelogCaption => '查看各版本的更新内容';

  @override
  String get settingsAboutPrerelease => '接收预发布版本更新';

  @override
  String get settingsAboutPrereleaseEarly => '抢先体验';

  @override
  String get settingsAboutAutoDownload => '自动下载更新';

  @override
  String get settingsAboutAutoDownloadCaption => '发现更新后在后台下载并校验安装包';

  @override
  String get settingsAboutOpen => '开启';

  @override
  String get settingsAboutClose => '关闭';

  @override
  String get settingsAboutExportLogs => '导出报错日志';

  @override
  String get settingsAboutExportLogsCaption => '支持导出近三天的报错日志，方便开发者排查问题';

  @override
  String get settingsAboutExport => '导出';

  @override
  String get settingsAboutExportError => '导出错误';

  @override
  String get settingsAboutVersionLoading => '正在读取版本信息…';

  @override
  String get settingsAboutVersionUnavailable => '无法读取版本信息';

  @override
  String get commonLoading => '加载中';

  @override
  String get commonConfirm => '确定';

  @override
  String get commonCancel => '取消';

  @override
  String get commonGotIt => '我知道了';

  @override
  String get commonUserInfoLoadFailed => '加载用户信息失败';

  @override
  String get commonUserInfoLoading => '正在加载用户信息…';

  @override
  String get shortcutsTitle => '快捷键设置';

  @override
  String get shortcutsTabKeyboard => '快捷键';

  @override
  String get shortcutsTabPlayback => '播放';

  @override
  String get shortcutsTabHelp => '说明';

  @override
  String get shortcutsRestoreDefaults => '恢复默认';

  @override
  String get shortcutsSearch => '搜索';

  @override
  String get shortcutsPrompt => '请在键盘按下快捷键或组合';

  @override
  String get sslTrustedTitle => 'SSL 证书信任列表';

  @override
  String get sslTrustedEmpty => '暂无信任的证书。当服务器证书校验失败时，可以在提示中选择「信任此证书」。';

  @override
  String sslTrustedAddedAt(String time) {
    return '添加时间：$time';
  }

  @override
  String get sslTrustedRemove => '移除';

  @override
  String get sslTrustedRemoveAll => '全部清除';

  @override
  String get sslTrustedRemoveTitle => '移除信任的证书';

  @override
  String sslTrustedRemoveBody(String host) {
    return '移除后，再次访问「$host」时该证书会重新校验。';
  }

  @override
  String get sslTrustedClearTitle => '清除全部信任的证书';

  @override
  String get sslTrustedClearBody => '清除后，所有服务器的证书都会重新校验。';

  @override
  String get supportAuthorTitle => '支持作者';

  @override
  String get supportAuthorBody =>
      '您的支持就是我持续更新的动力，如果觉得这个软件做的不错的话，请给项目点一个 Star ⭐，也可以选择给开发者的蓝色大肥鱼打米，让她更加努力工作，谢谢！(^_−)☆';

  @override
  String get supportAuthorIssues =>
      '项目诚然还有很多地方需要完善，如果遇到软件问题或者 Bug 欢迎提交 Issue 或者 PR。';

  @override
  String get supportAuthorOpenRepo => '打开 Github 仓库';

  @override
  String get supportAuthorLater => '稍后再说';

  @override
  String get supportAuthorDonated => '我已赞赏';

  @override
  String get donationThanks => '谢谢老板';

  @override
  String get fontScaleSmall => '小';

  @override
  String get fontScaleMedium => '中';

  @override
  String get fontScaleLarge => '大';

  @override
  String get filterTitle => '筛选';

  @override
  String get filterReset => '重置';

  @override
  String get filterCollapse => '收起';

  @override
  String get filterOptionAll => '全部';

  @override
  String get filterOptionMovie => '电影';

  @override
  String get filterOptionTv => '电视剧';

  @override
  String get filterOptionWatched => '已观看';

  @override
  String get filterOptionUnwatched => '未观看';

  @override
  String get filterOptionMatched => '已匹配';

  @override
  String get filterOptionUnmatched => '未匹配';

  @override
  String get filterOptionNfoMatched => 'NFO匹配';

  @override
  String get filterOptionOthers => '其他';

  @override
  String get filterOptionThisYear => '今年';

  @override
  String filterOptionDecade(String decade) {
    return '$decade年代';
  }

  @override
  String get filterOptionDolbyVision => '杜比视界';

  @override
  String get filterOptionDolbySurround => '杜比环绕';

  @override
  String get filterOptionDolbyAtmos => '杜比全景声';

  @override
  String get filterOptionStereo => '立体声';

  @override
  String get filterRowMediaType => '影视类型';

  @override
  String get filterRowGenre => '类型';

  @override
  String get filterRowResolution => '分辨率';

  @override
  String get filterRowColorRange => '视频动态范围';

  @override
  String get filterRowAudioType => '音频规格';

  @override
  String get filterRowLocation => '国家和地区';

  @override
  String get filterRowDecade => '发行年份';

  @override
  String get filterRowRecognitionStatus => '匹配状态';

  @override
  String get filterRowWatched => '是否已观看';

  @override
  String get mediaInfoTitle => '文件媒体信息';

  @override
  String get mediaInfoEmpty => '暂无数据';

  @override
  String get mediaInfoSectionVideo => '视频';

  @override
  String get mediaInfoSectionAudio => '音频';

  @override
  String get mediaInfoSectionSubtitle => '字幕';

  @override
  String get mediaInfoFieldResolution => '分辨率';

  @override
  String get mediaInfoFieldDynamicRange => '视频动态范围';

  @override
  String get mediaInfoFieldCodec => '编码器';

  @override
  String get mediaInfoFieldProfile => '配置';

  @override
  String get mediaInfoFieldLevel => '等级';

  @override
  String get mediaInfoFieldFrameRate => '帧率';

  @override
  String get mediaInfoFieldBitRate => '码率';

  @override
  String get mediaInfoFieldAspectRatio => '宽高比';

  @override
  String get mediaInfoFieldPixelFormat => '像素格式';

  @override
  String get mediaInfoFieldBitDepth => '位深度';

  @override
  String get mediaInfoFieldColorSpace => '色彩空间';

  @override
  String get mediaInfoFieldColorPrimaries => '色彩原色';

  @override
  String get mediaInfoFieldColorTransfer => '色彩转换';

  @override
  String get mediaInfoFieldReferenceFrames => '参考帧';

  @override
  String get mediaInfoFieldInterlaced => '隔行扫描';

  @override
  String get mediaInfoFieldLayout => '布局';

  @override
  String get mediaInfoFieldChannels => '声道';

  @override
  String get mediaInfoFieldSampleRate => '采样率';

  @override
  String get mediaInfoFieldLanguage => '语言';

  @override
  String get mediaInfoFieldDefault => '默认';

  @override
  String get mediaInfoFieldForced => '强制';

  @override
  String get mediaInfoFieldExternal => '外部';

  @override
  String get mediaInfoYes => '是';

  @override
  String get mediaInfoNo => '否';

  @override
  String get subtitleUploadFileTypeName => '字幕文件';

  @override
  String get subtitleUploadSelect => '选择';

  @override
  String get subtitleUploadAdded => '添加字幕成功';

  @override
  String get subtitleUploadFailed => '添加字幕失败，请重试';

  @override
  String subtitleUploadPartial(String count) {
    return '部分字幕添加成功，其中 $count 个失败';
  }

  @override
  String subtitleUploadTooMany(String count) {
    return '最多选择 $count 个文件';
  }

  @override
  String get subtitleUploadMissingUser => '当前用户信息缺失，无法恢复文件选择器状态';

  @override
  String subtitleUploadPickerFailed(String error) {
    return '选择字幕文件失败: $error';
  }

  @override
  String subtitleUploadFormatSuffix(String formats) {
    return '$formats 格式的文件';
  }

  @override
  String get captionBack => '返回';

  @override
  String get captionRefresh => '刷新';

  @override
  String get captionToggleNav => '切换导航栏';

  @override
  String get captionAlwaysOnTop => '窗口置顶';

  @override
  String get captionUnpin => '取消置顶';

  @override
  String get toastInfo => '信息';

  @override
  String get toastSuccess => '成功';

  @override
  String get toastWarning => '警告';

  @override
  String get toastError => '错误';

  @override
  String get toastServerUrlRequired => '请填写飞鲸服务端 URL';

  @override
  String get toastServerAuthCodeRequired => '请填写飞鲸服务端授权码';

  @override
  String get toastServerCredentialsRequired => '请填写飞鲸服务端 URL 和授权码';

  @override
  String get sslPromptTitle => '证书校验失败';

  @override
  String sslPromptBody(String host) {
    return '「$host」的证书校验不通过，可能是证书过期、域名不匹配或自签名证书。';
  }

  @override
  String sslPromptFingerprint(String fingerprint) {
    return '证书指纹 SHA-256：$fingerprint';
  }

  @override
  String get sslPromptQuestion => '继续访问将绕过安全保护，是否继续访问？';

  @override
  String get sslPromptTrustPersistent => '信任此证书';

  @override
  String get sslPromptTrustOnce => '仅本次信任';

  @override
  String get sslPromptCancel => '取消访问';

  @override
  String get layoutTitle => '布局';

  @override
  String get layoutPosterWall => '海报墙';

  @override
  String get layoutVerticalPoster => '竖幅海报';

  @override
  String get layoutBannerPoster => '横幅海报';

  @override
  String get layoutList => '列表';

  @override
  String get castTitle => '演职人员';

  @override
  String get castRoleDirector => '导演';

  @override
  String get castRoleActor => '演员';

  @override
  String get castRoleWriter => '编剧';

  @override
  String get castRoleProducer => '制片人';

  @override
  String castCharacter(String role) {
    return '饰 $role';
  }

  @override
  String get sortTitle => '标题';

  @override
  String get sortAddedDate => '添加日期';

  @override
  String get sortReleaseYear => '发行年份';

  @override
  String get sortScore => '评分';

  @override
  String get sortAscending => '升序';

  @override
  String get sortDescending => '降序';

  @override
  String get nasSubtitleStorageLocation => '视频所在位置';

  @override
  String get nasSubtitleSelectStorage => '请选择存储空间';

  @override
  String nasSubtitleTooMany(String count) {
    return '最多选择 $count 个文件';
  }

  @override
  String get loadFailedTitle => '加载失败';

  @override
  String get loadFailedUnknown => '未知错误';

  @override
  String get loadFailedRetry => '重试';

  @override
  String get episodeViewCard => '切换为卡片视图';

  @override
  String get episodeViewButton => '切换为序号视图';

  @override
  String get nasBrowserEmpty => '空空如也';

  @override
  String get actionPlay => '播放';

  @override
  String get actionContinuePlay => '继续播放';

  @override
  String get actionFavoriteAdd => '加入收藏';

  @override
  String get actionFavoriteRemove => '取消收藏';

  @override
  String get actionMarkWatched => '标记为已看';

  @override
  String get actionMarkUnwatched => '标记为未看';

  @override
  String get actionMore => '更多操作';

  @override
  String get actionMore2 => '更多';

  @override
  String get toastFavoriteAdded => '已收藏';

  @override
  String get toastFavoriteRemoved => '已取消收藏';

  @override
  String get toastMarkedUnwatched => '标记为未观看';

  @override
  String get toastMarkedWatched => '标记为已观看';

  @override
  String get toastOperationFailed => '操作失败';

  @override
  String toastOperationFailedReason(String message) {
    return '操作失败，$message';
  }

  @override
  String get mediaInfoNoOverview => '暂无介绍';

  @override
  String get mediaInfoNoInfo => '暂无信息';

  @override
  String get mediaInfoNoContent => '无内容';

  @override
  String get mediaInfoFileInfo => '文件信息';

  @override
  String get mediaInfoFileLocation => '文件位置';

  @override
  String get mediaInfoFileSize => '文件大小';

  @override
  String get mediaInfoCreatedDate => '创建日期';

  @override
  String get mediaInfoAddedDate => '添加日期';

  @override
  String get mediaInfoStreamSection => '视频/音频信息';

  @override
  String get linkLabel => '链接:  ';

  @override
  String get imdbLinkLabel => 'IMDB链接';

  @override
  String defaultSuffix(String title) {
    return '$title - 默认';
  }

  @override
  String get actionViewAll => '查看全部';

  @override
  String get movieDetailNotFound => '未找到电影信息';

  @override
  String get movieDetailDescriptionTitle => '电影简介';

  @override
  String get movieDetailEpisodeDescriptionTitle => '剧集简介';

  @override
  String get movieDetailSubtitleAddTitle => '添加字幕';

  @override
  String get movieDetailSubtitleAlreadyAdded => '该文件已被添加为字幕';

  @override
  String get movieDetailSubtitleAddFailed => '添加字幕失败';

  @override
  String movieDetailSubtitleRetry(String error) {
    return '请稍后重试：$error';
  }

  @override
  String get movieDetailSubtitleSearchMissingFile => '当前文件信息缺失，无法搜索字幕';

  @override
  String get movieDetailSubtitleUploadMissingFile => '当前文件信息缺失，无法上传字幕';

  @override
  String get movieDetailSubtitleDownloadSuccess => '下载成功';

  @override
  String movieDetailSubtitleDownloadFailed(String error) {
    return '下载字幕失败: $error';
  }

  @override
  String get movieDetailSubtitleTaskCreated => '已创建字幕下载任务';

  @override
  String get movieDetailSubtitleTaskFailed => '创建字幕下载任务失败，请重试';

  @override
  String get movieDetailSubtitleExternalSuffix => ' - 外挂';

  @override
  String get movieDetailSubtitleDeleteTitle => '删除外挂字幕';

  @override
  String movieDetailSubtitleDeleteConfirm(String name) {
    return '确定要删除 $name 外挂字幕吗？';
  }

  @override
  String get movieDetailSubtitleDeleteSuccess => '删除字幕成功';

  @override
  String movieDetailSubtitleDeleteFailed(String error) {
    return '删除字幕失败: $error';
  }

  @override
  String get movieDetailSubtitleNone => '无字幕';

  @override
  String movieDetailSubtitleLanguageLabel(String language) {
    return '$language字幕';
  }

  @override
  String get movieDetailAudioLabel => '音频';

  @override
  String movieDetailAudioLanguageLabel(String language) {
    return '$language音频';
  }

  @override
  String get movieDetailAudioStereo => '立体声';

  @override
  String movieDetailRemaining(String time) {
    return '剩余 $time';
  }

  @override
  String movieDetailSmartAnalysisStatus(String status) {
    return '智能片头/片尾检测状态：$status';
  }

  @override
  String get movieDetailDolbyVision => '杜比视界';

  @override
  String get movieDetailSubtitleLabel => '字幕';

  @override
  String get tvDetailNotFound => '未找到剧集信息';

  @override
  String get tvDetailSeasonNotFound => '未找到分季信息';

  @override
  String get tvDetailDescriptionTitle => '剧集简介';

  @override
  String get tvDetailSmartAnalysis => '智能分析片头/片尾';

  @override
  String get tvDetailSeasonListTitle => '剧季列表';

  @override
  String tvDetailEpisodeNumber(String number) {
    return '第 $number 集';
  }

  @override
  String tvDetailSeasonNumber(String number) {
    return '第 $number 季';
  }

  @override
  String tvDetailSeasonEpisodeNumbers(String season, String episode) {
    return '第 $season 季 第 $episode 集';
  }

  @override
  String tvDetailEpisodeCount(String count) {
    return '共 $count 集';
  }

  @override
  String get tvDetailEpisodeSectionTitle => '选集';

  @override
  String get tvDetailSpecials => '特别篇';

  @override
  String get tvDetailUnknownSeason => '未知季';

  @override
  String tvDetailSeasonTitleSummary(String title, String count) {
    return '《$title》共 $count 季';
  }

  @override
  String get tvDetailEpisodeNoneOverview => '暂无剧集简介';

  @override
  String tvDetailEpisodeRuntime(String minutes) {
    return '$minutes 分钟';
  }

  @override
  String get tvDetailRuntimeUnknown => '时长未知';

  @override
  String tvDetailScore(String score) {
    return '$score 分';
  }

  @override
  String get tvDetailPlayEpisode => '播放本集';

  @override
  String tvDetailSmartAnalysisStatus(String status) {
    return '智能分析：$status';
  }

  @override
  String get tvDetailAnalysisFetching => '获取中';

  @override
  String get tvDetailAnalysisNotDetected => '未检测';

  @override
  String get tvDetailAnalysisFailed => '获取失败';

  @override
  String get tvDetailAnalysisPreparing => '准备中';

  @override
  String get tvDetailAnalysisPending => '等待中';

  @override
  String get tvDetailAnalysisInProgress => '分析中';

  @override
  String get tvDetailAnalysisPartialSuccess => '部分成功';

  @override
  String get tvDetailAnalysisCompleted => '已完成';

  @override
  String get tvDetailAnalysisStatusFailed => '失败';

  @override
  String get mediaTypeMovie => '电影';

  @override
  String get mediaTypeTv => '电视节目';

  @override
  String get mediaTypeDirectory => '目录';

  @override
  String get mediaTypeOther => '其他';

  @override
  String get mediaTypeLive => '电视直播';

  @override
  String get mediaTypeEpisode => '剧集';

  @override
  String get mediaTypeSeason => '季';

  @override
  String mediaSeasonCount(String count) {
    return '共 $count 季';
  }

  @override
  String mediaSeasonNumber(String number) {
    return '第 $number 季';
  }

  @override
  String mediaEpisodeCount(String count) {
    return '共 $count 集';
  }

  @override
  String mediaEpisodeDetail(String season, String episode) {
    return '第 $season 季 · 第 $episode 集';
  }

  @override
  String get cloudStorageBaiduPan => '百度网盘';

  @override
  String get cloudStorageAliyunDrive => '阿里云盘';

  @override
  String get cloudStorage115 => '115 生活';

  @override
  String get cloudStorageQuark => '夸克网盘';

  @override
  String get cloudStorage123 => '123 云盘';

  @override
  String get loginRememberPassword => '记住密码';

  @override
  String get loginWebViewInjectedPlaceholder => '登录页面';

  @override
  String get updateCurrentVersionLabel => '当前安装版本';

  @override
  String get updateManualDownloadOpenFailed => '无法打开手动下载页面，请稍后重试。';

  @override
  String get updateOpenLinkFailed => '无法打开链接，请稍后重试。';

  @override
  String updateBadgeSemanticLabel(String version) {
    return '发现新版本 $version，打开更新详情';
  }

  @override
  String get updateDialogTitleChecking => '检查更新';

  @override
  String get updateDialogTitleAvailable => '发现新版本';

  @override
  String get updateDialogTitleDownloading => '正在下载更新';

  @override
  String get updateDialogTitleDownloaded => '下载完成';

  @override
  String get updateDialogTitleVerifying => '正在校验更新';

  @override
  String get updateDialogTitleReadyToInstall => '更新已准备就绪';

  @override
  String get updateDialogTitleInstalling => '正在启动安装';

  @override
  String get updateDialogTitleCheckFailed => '检查更新失败';

  @override
  String get updateDialogTitleDownloadFailed => '下载更新失败';

  @override
  String get updateDialogTitleVerificationFailed => '更新包校验失败';

  @override
  String get updateDialogTitleInstallFailed => '启动安装失败';

  @override
  String get updateDialogTitleAutomaticDownloadExhausted => '自动下载未完成';

  @override
  String get updateDialogTitleNone => '应用更新';

  @override
  String get updateActionCheckInBackground => '后台检查';

  @override
  String get updateActionSkipVersion => '跳过此版本';

  @override
  String get updateActionLater => '稍后再说';

  @override
  String get updateActionDownload => '下载更新';

  @override
  String get updateActionDownloadInBackground => '后台下载';

  @override
  String get updateActionCancelDownload => '取消下载';

  @override
  String get updateActionInstallLater => '稍后安装';

  @override
  String get updateActionQuitAndInstall => '退出并安装';

  @override
  String get updateActionRunInBackground => '后台运行';

  @override
  String get updateActionRetryDownload => '重新下载';

  @override
  String get updateActionRetryInstall => '重试安装';

  @override
  String get updateActionManualDownload => '手动下载';

  @override
  String get updateActionClose => '关闭';

  @override
  String get updateStatusCheckingMessage => '正在从 GitHub Releases 获取更新信息…';

  @override
  String get updateStatusUpToDate => '当前已是最新版本。';

  @override
  String get updateStatusDownloadedMessage => '更新包已下载完成，可以稍后安装或立即退出并安装。';

  @override
  String get updateStatusReadyMessage => '已找到可用的已下载更新包。';

  @override
  String get updateStatusVerifyingMessage => '正在安全校验更新包，请稍候…';

  @override
  String get updateStatusInstallingMessage => '正在启动系统安装程序，请勿重复操作。';

  @override
  String get updateStatusIdleMessage => '尚未执行更新检查。';

  @override
  String updateVersionLine(String version, String current) {
    return '版本 $version（当前 $current）';
  }

  @override
  String updatePackageSize(String size) {
    return '安装包大小 $size';
  }

  @override
  String get updateReleaseNotesHeader => '更新内容';

  @override
  String get updateDownloadingPackage => '正在下载更新包';

  @override
  String updateDownloadedSize(String size) {
    return '已下载 $size';
  }

  @override
  String updateDownloadProgress(String received, String total) {
    return '$received / $total';
  }

  @override
  String get updateErrorRateLimited => 'GitHub 接口访问频率超限，通常稍后会自动恢复，请稍后再试。';

  @override
  String get updateErrorVerificationFailed => '更新包未通过安全校验，请重新下载。';

  @override
  String get updateErrorCheckFailed => '暂时无法获取更新信息，请检查网络后重试。';

  @override
  String get updateErrorDownloadFailed => '更新包下载未完成，请稍后重试。';

  @override
  String get updateErrorInstallFailed => '无法启动系统安装程序，请稍后重试。';

  @override
  String get updateErrorAutomaticDownloadExhausted =>
      '自动下载多次未完成，你可以稍后重试或前往发布页手动下载。';

  @override
  String get updateErrorGeneric => '更新操作未完成，请稍后重试。';

  @override
  String get updateMarkdownEmpty => '本次更新未提供更新说明';

  @override
  String get updateMarkdownRemoteImageAlt => '远程图片';

  @override
  String updateMarkdownRemoteImageBlocked(String alt) {
    return '远程图片已阻止：$alt';
  }

  @override
  String get updateMarkdownTruncatedSuffix => '\n\n更新说明过长，已截断显示。';

  @override
  String get loginHostOrFnIdPlaceholder => '请输入 IP:Port、域名或 FN ID';

  @override
  String get loginHostValidationMessage => '请输入正确的 IP、域名或 FN ID';

  @override
  String get loginHostRequiredMessage => '请输入 IP、域名或 FN ID';

  @override
  String get loginUsernameRequiredMessage => '请输入用户名';

  @override
  String get loginPasswordRequiredMessage => '请输入密码';

  @override
  String get loginWebViewInitFailed => '浏览器组件初始化失败，请稍后重试。';

  @override
  String get loginHostPlaceholder => '请输入 IP、域名或 FN ID';

  @override
  String get loginPortPlaceholder => '端口';

  @override
  String get loginUsernameLabel => '用户名';

  @override
  String get loginPasswordLabel => '密码';

  @override
  String get loginUseNasLogin => '使用 NAS 登录';

  @override
  String get loginHttpsSecureAccess => 'HTTPS 安全访问';

  @override
  String get loginNext => '下一步';

  @override
  String get loginSignIn => '登录';

  @override
  String get loginVerifyingServer => '正在验证服务器...';

  @override
  String get loginInvalidCredentials => '用户名或密码错误';

  @override
  String loginServerHttpError(String status) {
    return '服务器返回错误（HTTP $status），请检查服务状态。';
  }

  @override
  String get loginSslCertificateFailed => 'SSL 证书验证失败，请检查 HTTPS 设置或服务器证书。';

  @override
  String get loginConnectionTimeout => '连接服务器超时，请确认服务器地址或网络状态。';

  @override
  String get loginConnectionFailed => '无法连接到服务器，请检查地址、端口或网络。';

  @override
  String get loginRequestCancelled => '登录请求已取消。';

  @override
  String get loginFailedCheckServer => '登录失败，请检查服务器地址或稍后再试。';

  @override
  String get loginFailedCheckNetwork => '登录失败，请检查网络或服务器设置。';

  @override
  String get loginFailedTokenEmpty => '登录失败: Token 为空';

  @override
  String loginFailedWithError(String error) {
    return '登录失败: $error';
  }

  @override
  String get loginAuthFailed => '认证失败';

  @override
  String get loginAccessCodeInvalid => '访问码错误';

  @override
  String get loginAccessCodeTitle => '请输入访问码';

  @override
  String get loginAccessCodeHint => '该服务器启用了访问码，请输入后继续。';

  @override
  String get loginFnIdEmpty => 'FN ID 不能为空';

  @override
  String get loginHistoryTitle => '登录历史';

  @override
  String get loginHistoryEmpty => '暂无历史记录';

  @override
  String get homeRetryLoad => '加载失败，点击重试';

  @override
  String get homeTitle => '首页';

  @override
  String get homeContinueWatching => '继续观看';

  @override
  String get homeMediaLibrary => '媒体库';

  @override
  String get homeContinueRemoved => '已从“继续观看”中移除';

  @override
  String get homeContinueRemoveFailed => '移除失败';

  @override
  String homeContinueRemoveError(String error) {
    return '移除失败：$error';
  }

  @override
  String homeDeleteDialogTitle(String title) {
    return '删除 《$title》';
  }

  @override
  String get homeDeleteDialogBody =>
      '从媒体库移除后，所选视频文件将不再被扫描添加到当前媒体库中。请确认是否同时删除关联的视频文件。';

  @override
  String get homeDeleteRemoveAndDeleteFile => '移除并删除文件';

  @override
  String get homeDeleteRemoveOnly => '仅移除';

  @override
  String get homeDeleted => '已删除';

  @override
  String get homeDeleteFailed => '删除失败';

  @override
  String homeDeleteFailedWithError(String error) {
    return '删除失败：$error';
  }

  @override
  String get homeFavoriteRemoved => '已取消收藏';

  @override
  String get homeFavorited => '已收藏';

  @override
  String get homeMarkedUnwatched => '标记为未观看';

  @override
  String get homeMarkedWatched => '标记为已观看';

  @override
  String get homeActionFailed => '操作失败';

  @override
  String homeActionFailedWithError(String error) {
    return '操作失败，$error';
  }

  @override
  String get homeMenuRemoveFromContinue => '从“继续观看”中移除';

  @override
  String get homeMenuResume => '继续播放';

  @override
  String get homeMenuRestart => '从头开始播放';

  @override
  String get homeMenuDeleteVideo => '删除视频';

  @override
  String get searchPlaceholder => '搜索片名、演员';

  @override
  String get searchTabAll => '全部';

  @override
  String get searchTabMovie => '电影';

  @override
  String get searchTabTv => '电视剧';

  @override
  String get searchTabLiveChannel => '电视直播';

  @override
  String get searchTabPerson => '人物';

  @override
  String get searchTabOther => '其他';

  @override
  String get searchNoResults => '搜索无结果';

  @override
  String get searchEnterKeyword => '输入关键词搜索';

  @override
  String searchWorkCount(String count) {
    return '$count 个作品';
  }

  @override
  String get searchScoreSuffix => '分';

  @override
  String searchEpisodeCount(String count) {
    return '共 $count 集';
  }

  @override
  String get personNoData => '无数据';

  @override
  String get personSectionActor => '作为演员';

  @override
  String get personSectionDirector => '作为导演';

  @override
  String get personSectionWriter => '作为编剧';

  @override
  String get personSectionProducer => '作为制片人';

  @override
  String get personMore => '更多';

  @override
  String get personBiographyTitle => '演员简介';

  @override
  String get commonDelete => '删除';

  @override
  String get forgotPasswordTitle => '忘记密码？';

  @override
  String get storageExternal => '外接存储';

  @override
  String get storageRemoteMount => '远程挂载';

  @override
  String storageVolumeName(String number) {
    return '存储空间 $number';
  }

  @override
  String durationHoursMinutes(String hours, String minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String durationHours(String hours) {
    return '$hours 小时';
  }

  @override
  String durationMinutesSeconds(String minutes, String seconds) {
    return '$minutes 分钟 $seconds 秒';
  }

  @override
  String durationMinutes(String minutes) {
    return '$minutes 分钟';
  }

  @override
  String get durationZeroMinutes => '0 分钟';

  @override
  String authDirUserFiles(String username) {
    return '$username 的文件';
  }

  @override
  String authDirUnknownUser(String uid) {
    return '用户 $uid';
  }

  @override
  String get authDirNone => '无';

  @override
  String get authDirUnknown => '未知';

  @override
  String get mediaStreamAudio => '音频';

  @override
  String get mediaStreamVideo => '视频';

  @override
  String get mediaStreamSubtitle => '字幕';

  @override
  String get forgotPasswordBody =>
      '1. 如果您是 NAS 用户，请尝试 NAS 帐号登录；\n2. 请联系管理员修改密码。';

  @override
  String tvDetailEpisodeNumberTitle(String number, String title) {
    return '第 $number 集 $title';
  }

  @override
  String get movieDetailSubtitleDefaultSuffix => ' - 默认';

  @override
  String get timeJustNow => '刚刚';

  @override
  String timeMinutesAgo(String count) {
    return '$count 分钟前';
  }

  @override
  String timeHoursAgo(String count) {
    return '$count 小时前';
  }

  @override
  String timeDaysAgo(String count) {
    return '$count 天前';
  }

  @override
  String timeWeeksAgo(String count) {
    return '$count 周前';
  }

  @override
  String timeMonthsAgo(String count) {
    return '$count 个月前';
  }

  @override
  String timeYearsAgo(String count) {
    return '$count 年前';
  }

  @override
  String get updateNotesEmpty => '暂无更新说明。';

  @override
  String updateNotesTruncated(String url) {
    return '\n\n> 更新说明已截断。请前往 [Release 页面]($url) 查看完整内容。';
  }

  @override
  String get navCategories => '分类';

  @override
  String get navFavorites => '收藏';

  @override
  String get navNoMediaLibrary => '暂无媒体库';

  @override
  String get folderFallbackName => '文件夹';

  @override
  String get folderRescrap => '重新识别';

  @override
  String get folderRescrapStarted => '已发起重新识别';

  @override
  String get folderRescrapFailed => '重新识别失败';

  @override
  String folderRescrapFailedWithError(String error) {
    return '重新识别失败：$error';
  }

  @override
  String get metadataRequired => '请输入标题';

  @override
  String get metadataDecimal => '评分只能保留 1 位小数';

  @override
  String get metadataRange => '评分必须在 0.1 到 10 之间';

  @override
  String get metadataCreateGenre => '新增类型：';

  @override
  String get metadataClear => '清除';

  @override
  String get metadataFutureDate => '日期不能晚于今天';

  @override
  String get metadataEdit => '编辑元数据';

  @override
  String get metadataLock => '锁定全部数据';

  @override
  String get metadataTitle => '标题';

  @override
  String get metadataOverview => '简介';

  @override
  String get metadataRating => '评分';

  @override
  String get metadataAir => '上映日期';

  @override
  String get metadataFirst => '首次播出日期';

  @override
  String get metadataLast => '最后播出日期';

  @override
  String get metadataCountry => '国家/地区';

  @override
  String get metadataClassification => '分级';

  @override
  String get metadataCast => '演职人员';

  @override
  String get metadataSaved => '保存成功';

  @override
  String get metadataInvalid => '请输入标题，评分留空或填写 0.1 至 10，最多一位小数。';

  @override
  String get metadataInvalidDate => '请检查日期格式和先后顺序。';

  @override
  String get metadataRefresh => '确认刷新';

  @override
  String get metadataMethod => '请选择刷新方式：';

  @override
  String get metadataReplace => '替换所有元数据';

  @override
  String get metadataMissing => '仅补充缺失的元数据';

  @override
  String get metadataStarted => '刷新元数据中，请稍后刷新页面';

  @override
  String get metadataDescription =>
      '此操作将更新所选影片的元数据，包括：媒体元数据信息、海报等图像、字幕。同项内容在 10 分钟内仅会执行一次刷新。';

  @override
  String get personMetadataDescription =>
      '此操作将更新所选人物的元数据，包括：人物信息、海报等图像。同项内容在 10 分钟内仅会执行一次刷新。';

  @override
  String get metadataProfile => '头像';

  @override
  String get metadataPersonName => '姓名';

  @override
  String get metadataPersonNameRequired => '不能为空';

  @override
  String get metadataPersonNamePlaceholder => '请输入姓名';

  @override
  String get personFavoriteToastAdded => '收藏';

  @override
  String get personFavoriteToastRemoved => '取消收藏';

  @override
  String get folderRefreshMetadata => '刷新元数据';

  @override
  String get folderRefreshMetadataStarted => '已发起刷新元数据';

  @override
  String get folderRefreshMetadataFailed => '刷新元数据失败';

  @override
  String folderRefreshMetadataFailedWithError(String error) {
    return '刷新元数据失败：$error';
  }

  @override
  String get folderThisFolder => '该文件夹';

  @override
  String get folderDeleteConfirmTitle => '删除';

  @override
  String folderDeleteConfirmBody(String title) {
    return '确定要从媒体库删除「$title」吗？\n仅移除媒体库条目，不会删除磁盘上的文件。';
  }

  @override
  String folderDeleteFailedWithError(String error) {
    return '删除失败：$error';
  }

  @override
  String folderItemCount(String count) {
    return '共 $count 项';
  }

  @override
  String get favoritesTabSingleEpisode => '单集';

  @override
  String get serverUpdateGetVersionFailed => '获取服务端版本失败';

  @override
  String get serverUpdateCheckFailed => '检查服务端更新异常';

  @override
  String serverUpdateCheckFailedWithError(String error) {
    return '检查服务端更新异常: $error';
  }

  @override
  String get serverUpdatePackageNotFound => '服务端更新包未找到';

  @override
  String get serverUpdateAssetMissing => '服务端更新包资产缺失';

  @override
  String get serverUpdateStarting => '开始服务端更新...';

  @override
  String get serverUpdateFailed => '服务端更新失败';

  @override
  String serverUpdateFailedWithError(String error) {
    return '服务端更新失败: $error';
  }

  @override
  String get serverUpdateWaitingRestart => '等待服务端重启...';

  @override
  String serverUpdateSucceeded(String version) {
    return '服务端已更新到 $version';
  }

  @override
  String get serverUpdateTimeout => '服务端更新超时，请检查服务端日志';

  @override
  String get connectionTestInvalidUrl => 'FlyNarwhal 服务端地址无效';

  @override
  String get connectionTestNoVersion => 'FlyNarwhal 服务端未返回版本号';

  @override
  String get smartAnalysisQueued => '已加入分析队列';

  @override
  String get smartAnalysisSubmitted => '分析请求已提交';

  @override
  String smartAnalysisFailedSeasons(String seasons) {
    return '失败剧季：$seasons';
  }

  @override
  String get smartAnalysisSubmitFailed => '分析请求提交失败';

  @override
  String get shortcutFocusSearch => '聚焦搜索输入框';

  @override
  String get shortcutTogglePlayPause => '播放/暂停';

  @override
  String get shortcutMute => '静音/取消静音';

  @override
  String get shortcutSeekBackward => '快退 10 秒';

  @override
  String get shortcutSeekForward => '快进 10 秒';

  @override
  String get shortcutVolumeUp => '音量增加';

  @override
  String get shortcutVolumeDown => '音量减少';

  @override
  String get shortcutToggleFullscreen => '切换全屏';

  @override
  String get shortcutExitFullscreen => '退出全屏';

  @override
  String get shortcutSearchNext => '下一个搜索项';

  @override
  String get shortcutSearchPrev => '上一个搜索项';

  @override
  String get shortcutSearchSelect => '选中搜索项';

  @override
  String get shortcutSearchSwitchTab => '切换搜索分类';

  @override
  String get shortcutSearchExit => '退出搜索';

  @override
  String get playerSubtitleExternalSuffix => ' - 外挂';

  @override
  String get playerSubtitleDefaultSuffix => ' - 默认';

  @override
  String playerVolumeLabel(String value) {
    return '当前音量：$value%';
  }

  @override
  String playerVolumeUnmuteLabel(String value) {
    return '解除静音：$value%';
  }

  @override
  String get playerVolumeMute => '静音';

  @override
  String get playerSeekRewindTo => '快退至';

  @override
  String get playerSeekForwardTo => '快进至';

  @override
  String playerSeekTimeToast(String label, String time) {
    return '$label：$time';
  }

  @override
  String get playerForceH264Disabled => '当前视频为 H.264';

  @override
  String get playerForceSdrDisabled => '当前视频为 SDR';

  @override
  String get playerCloudModeDirect => '网盘直连播放';

  @override
  String get playerCloudModeNasProxy => 'NAS 代理播放';

  @override
  String playerCloudModeSwitchedToast(String label) {
    return '播放方式切换至 $label';
  }

  @override
  String get playerCloudProxyFailedFallbackDirect => 'NAS 代理播放失败，正在切换为网盘直连播放';

  @override
  String get playerInfoMissingSearchSubtitle => '当前文件信息缺失，无法搜索字幕';

  @override
  String get playerInfoMissingAddNasSubtitle => '当前文件信息缺失，无法添加 NAS 字幕';

  @override
  String get playerInfoMissingUploadSubtitle => '当前文件信息缺失，无法上传字幕';

  @override
  String get playerSubtitleDeleteTitle => '删除外挂字幕';

  @override
  String playerSubtitleDeleteConfirm(String displayName) {
    return '确定要删除 $displayName 外挂字幕吗？';
  }

  @override
  String get playerSubtitleDeleteSuccess => '删除字幕成功';

  @override
  String playerSubtitleDeleteFailed(String error) {
    return '删除字幕失败: $error';
  }

  @override
  String get playerSubtitleAddNasTitle => '添加 NAS 字幕文件';

  @override
  String get playerSubtitleAddNasSuccess => 'NAS 字幕添加成功';

  @override
  String get playerSubtitleAlreadyMarked => '该文件已被添加为字幕';

  @override
  String playerSubtitleAddNasFailed(String error) {
    return '添加 NAS 字幕失败: $error';
  }

  @override
  String get playerSubtitleDownloadSuccess => '下载成功';

  @override
  String playerSubtitleDownloadFailed(String error) {
    return '下载字幕失败: $error';
  }

  @override
  String get playerSubtitleTaskCreated => '已创建字幕下载任务';

  @override
  String get playerSubtitleTaskFailed => '创建字幕下载任务失败，请重试';

  @override
  String playerSubtitleSwitchFailed(String error) {
    return '切换字幕失败: $error';
  }

  @override
  String playerSwitchOriginalQualityFailed(String error) {
    return '切换原画失败: $error';
  }

  @override
  String playerLoadFailed(String error) {
    return '加载失败: $error';
  }

  @override
  String playerToggleFullscreenFailed(String error) {
    return '切换全屏失败: $error';
  }

  @override
  String playerSwitchPlaybackSettingsFailed(String error) {
    return '切换播放设置失败: $error';
  }

  @override
  String get playerNotReady => '播放器尚未准备完成';

  @override
  String playerEnterPipFailed(String error) {
    return '进入画中画失败: $error';
  }

  @override
  String playerExitPipFailed(String error) {
    return '退出画中画失败: $error';
  }

  @override
  String playerSwitchQualityFailed(String error) {
    return '切换画质失败: $error';
  }

  @override
  String playerSwitchPlayModeFailed(String error) {
    return '切换播放方式失败: $error';
  }

  @override
  String playerSwitchAudioFailed(String error) {
    return '切换音频失败: $error';
  }

  @override
  String playerSubtitleSwitchingTo(String language) {
    return '字幕正在切换至：$language';
  }

  @override
  String playerSubtitleSwitchingToFormat(String language, String format) {
    return '字幕正在切换至：$language $format';
  }

  @override
  String get playerClose => '关闭';

  @override
  String get playerBack => '返回';

  @override
  String get playerRewindTenSeconds => '快退 10 秒';

  @override
  String get playerForwardTenSeconds => '快进 10 秒';

  @override
  String get playerPlayPause => '播放/暂停';

  @override
  String get playerPip => '画中画';

  @override
  String get playerExitPip => '退出画中画';

  @override
  String get playerDanmakuClose => '关闭弹幕';

  @override
  String get playerDanmakuOpen => '开启弹幕';

  @override
  String get playerPlaybackDetailsTooltip => '播放详细信息';

  @override
  String get playerSkipConfigSaved => '设置成功';

  @override
  String playerSkipConfigSaveFailed(String error) {
    return '设置失败: $error';
  }

  @override
  String get playerDanmakuRequestFailed => '请求弹幕接口失败，请检查飞鲸服务端配置';

  @override
  String get playerSmartSkipRequestFailed => '请求智能片头片尾接口失败，请检查飞鲸服务端配置';

  @override
  String playerFeatureComingSoon(String feature) {
    return '$feature 暂未接入';
  }

  @override
  String get playerPlayErrorRetrySwitch => '播放出错,请尝试切换线路';

  @override
  String get playerNoPlayableLine => '该频道没有可用的播放线路';

  @override
  String get playerLoadFailedBackRetry => '加载失败,请返回重试';

  @override
  String get playerPlayFailedSwitchLine => '播放失败,请尝试切换线路';

  @override
  String get playerLive => '直播中';

  @override
  String get playerPause => '暂停';

  @override
  String get playerPlay => '播放';

  @override
  String get playerDanmakuSettingsTooltip => '弹幕设置';

  @override
  String get playerDanmakuSettingsTitle => '弹幕设置';

  @override
  String get playerDanmakuAdvancedSettings => '高级设置';

  @override
  String playerDanmakuDisplayArea(String value) {
    return '显示区域 $value%';
  }

  @override
  String playerDanmakuOpacity(String value) {
    return '不透明度 $value%';
  }

  @override
  String playerDanmakuFontSize(String value) {
    return '字号 $value%';
  }

  @override
  String playerDanmakuSpeed(String value) {
    return '速度 $value';
  }

  @override
  String get playerDanmakuSpeedVerySlow => '极慢';

  @override
  String get playerDanmakuSpeedSlow => '较慢';

  @override
  String get playerDanmakuSpeedNormal => '适中';

  @override
  String get playerDanmakuSpeedFast => '较快';

  @override
  String get playerDanmakuSpeedVeryFast => '极快';

  @override
  String get playerDanmakuSyncPlaybackSpeed => '弹幕速度同步播放倍速';

  @override
  String get playerDanmakuShowDebugInfo => '显示弹幕调试信息';

  @override
  String get playerStrmDirectPlaying => '正在直连播放 STRM 文件';

  @override
  String get playerCloudModeDirectDescription => '速度较快、省流';

  @override
  String get playerCloudModeNasProxyDescription => '色调或音频异常时可尝试切换';

  @override
  String get playerCloudPlayRecommend => '推荐';

  @override
  String get playerCloudPlayingNotice => '正在播放网盘上的文件，播放速度和画质取决于网盘方规则。';

  @override
  String get playerCloudSwitchNotice => '如遇播放异常，可尝试切换播放方式。';

  @override
  String get playerPlayModeLabel => '播放方式';

  @override
  String get playerCloudFallbackName => '网盘';

  @override
  String get playerCloudPlayErrorTitle => '抱歉，播放出错了';

  @override
  String get playerCloudSwitchQuality => '播放其他画质';

  @override
  String get playerCloudSwitchToProxy => '切换 NAS 代理播放';

  @override
  String get playerStrmPlaybackErrorHint =>
      'STRM 直连播放异常，可能原因：网盘挂载连接断开、触发网盘风控、网盘限制非会员操作、浏览器不支持该文件类型。';

  @override
  String get playerChannelLineFallback => '线路';

  @override
  String get playerSubtitleAddDialogTitle => '添加字幕';

  @override
  String get playerSubtitleSearchSortHint => '按相关度排序：';

  @override
  String get playerSubtitleSearchNoResults => '未搜索到相关字幕';

  @override
  String playerSubtitleSearchDownloadCount(String count) {
    return '下载量 $count';
  }

  @override
  String get playerSubtitleSearchDownloading => '下载中';

  @override
  String get playerSubtitleSearchDownloadDone => '下载完成';

  @override
  String get playerSubtitleSearchDownload => '下载字幕';

  @override
  String get playerSubtitleDownloadSimilarForEpisodes => '为其他集下载相似字幕';

  @override
  String get playerSubtitleLanguageSimplifiedChinese => '简体中文';

  @override
  String get playerSubtitleLanguageEnglish => '英文';

  @override
  String get playerSubtitleAdjust => '调整字幕';

  @override
  String get playerSubtitleReset => '重置';

  @override
  String get playerSubtitleOffset => '偏移';

  @override
  String get playerSubtitleOffsetMin => '-5秒';

  @override
  String get playerSubtitleOffsetMax => '+5秒';

  @override
  String get playerSubtitleSecondsSuffix => '秒';

  @override
  String get playerSubtitlePosition => '位置';

  @override
  String get playerSubtitlePositionBottom => '底部';

  @override
  String get playerSubtitlePositionTop => '顶部';

  @override
  String get playerSubtitlePositionLockedHint => '当前字幕为弹幕/特效字幕（含定位标签），位置调整不可用';

  @override
  String get playerSubtitleFontSize => '字号';

  @override
  String get playerSubtitleFontSizeMin => '最小';

  @override
  String get playerSubtitleFontSizeMax => '最大';

  @override
  String get playerSubtitlePanelTitle => '字幕';

  @override
  String get playerSubtitleAdjustButton => '调整';

  @override
  String get playerSubtitleAddButton => '添加';

  @override
  String get playerSubtitleOff => '关闭';

  @override
  String get playerSubtitleSearchMenu => '搜索字幕';

  @override
  String get playerSubtitleAddNasFile => '添加 NAS 字幕文件';

  @override
  String get playerSubtitleAddLocalFile => '添加电脑字幕文件';

  @override
  String get playerSubtitleDirectLinkMissingTitle => '直连播放缺失内置字幕';

  @override
  String get playerSubtitleDirectLinkMissingContent =>
      '由于网盘方的限制，直连转码播放时可能无法获取内置字幕列表。如需切换内置字幕，请切换播放方式为“NAS 代理播放”。';

  @override
  String get playerDetailSeparator => '：';

  @override
  String get playerPlayType => '播放类型';

  @override
  String get playerPlayTypeStrmDirect => 'STRM 直连播放';

  @override
  String get playerPlayTypeTranscode => '转码播放';

  @override
  String get playerPlayTypeDirect => '直接播放';

  @override
  String get playerTranscodeReason => '转码原因';

  @override
  String get playerTranscodeReasonSeparator => '；';

  @override
  String get playerPlaybackInfo => '播放信息';

  @override
  String get playerMediaSourceInfo => '媒体源信息';

  @override
  String get playerContainerFormat => '封装容器';

  @override
  String get playerBufferDuration => '缓冲时长';

  @override
  String get playerAudioCodec => '音频编码';

  @override
  String get playerGpuEnabled => '启用 GPU';

  @override
  String get playerDecodeMethod => '解码方式';

  @override
  String get playerEncodeMethod => '编码方式';

  @override
  String get playerTranscodeFrameRate => '转码帧率';

  @override
  String get playerDroppedFrames => '丢帧';

  @override
  String get playerCorruptedFrames => '坏帧';

  @override
  String get playerCodec => '编码';

  @override
  String get playerDynamicRange => '动态范围';

  @override
  String get playerFullscreenEnter => '进入全屏';

  @override
  String get playerFullscreenExit => '退出全屏';

  @override
  String get playerNextVideo => '下一个视频';

  @override
  String playerEpisodeNumber(String number) {
    return '第 $number 集';
  }

  @override
  String get playerReplay => '重播';

  @override
  String get playerUndo => '撤销';

  @override
  String get playerSkipIntroAutoSkipped => '已自动跳过片头';

  @override
  String playerSkipOutroInSeconds(int seconds) {
    return '$seconds 秒后跳过片尾';
  }

  @override
  String playerSkipOutroNextEpisodeInSeconds(int seconds) {
    return '$seconds 秒后播放下一集';
  }

  @override
  String playerSkipOutroEndInSeconds(int seconds) {
    return '$seconds 秒后结束播放';
  }

  @override
  String get playerUnknown => '未知';

  @override
  String playerAudioDefaultSuffix(String language) {
    return '$language - 默认';
  }

  @override
  String get playerSettingsWindowAspectRatioFollowVideo => '跟随视频比例';

  @override
  String get playerSettingsWindowAspectRatioFree => '自由';

  @override
  String get playerSettingsAspectRatioDefault => '默认';

  @override
  String get playerSettingsAdvanced => '高级';

  @override
  String get playerSettingsAutoNext => '自动连播';

  @override
  String get playerSettingsSkipIntroOutro => '跳过片头/片尾';

  @override
  String get playerSettingsWindowRatio => '窗口比例';

  @override
  String get playerSettingsAspectRatio => '画面比例';

  @override
  String get playerSettingsClientDecodeMode => '客户端解码模式';

  @override
  String get playerSettingsAudio => '音频';

  @override
  String get playerSettingsAudioPassthrough => '音频直通';

  @override
  String get playerSettingsAudioPassthroughTitle => '音频直通';

  @override
  String get playerSettingsAudioPassthroughDescription =>
      '将 AC3/DTS/EAC3/TrueHD 等压缩音频流原样输出到 HDMI/S-PDIF 外接设备解码。仅对原始音轨的直链播放生效，转码音轨会自动回落为本地解码。';

  @override
  String get playerSettingsAudioOutputDevice => '输出设备';

  @override
  String get playerSettingsAudioOutputDeviceAuto => '自动（默认）';

  @override
  String get playerSettingsAudioOutputDeviceEmpty => '未检测到可用的音频输出设备';

  @override
  String get playerSettingsAdvancedTitle => '高级设置';

  @override
  String get playerSettingsHevcToH264 => 'HEVC 转为 H.264';

  @override
  String get playerSettingsHevcToH264Description => '播放有声音无画面时可尝试开启';

  @override
  String get playerSettingsForceSdr => '色调强制映射为 SDR';

  @override
  String get playerSettingsForceSdrDescription => '画面偏暗时可尝试开启，适用于不支持 HDR 的设备';

  @override
  String get playerSettingsQuarkCdnSegment => '夸克 CDN 分片直连';

  @override
  String get playerSettingsQuarkCdnSegmentDescription =>
      '开启后按分片预取夸克网盘直连流；关闭则使用原有直连方式';

  @override
  String get playerSettingsSmartSkip => '智能跳过';

  @override
  String get playerSettingsSkipIntroOutroBoth => '跳过片头片尾';

  @override
  String get playerSettingsIntroConfigured => '已设置片头';

  @override
  String get playerSettingsOutroConfigured => '已设置片尾';

  @override
  String get playerSettingsNotSet => '未设置';

  @override
  String playerSettingsSkipScope(String title, String season) {
    return '生效范围: 《$title》 第 $season 季';
  }

  @override
  String get playerSettingsSmartSkipIntroOutro => '智能跳过片头/片尾';

  @override
  String get playerSettingsIntroDuration => '片头时长';

  @override
  String get playerSettingsOutroDuration => '片尾时长';

  @override
  String playerSettingsSetOutroToRemaining(String time) {
    return '将当前剩余时长 $time 设为片尾';
  }

  @override
  String playerSettingsSetIntroToCurrent(String time) {
    return '将当前时间 $time 设为片头';
  }

  @override
  String get playerSettingsTenMinutes => '10 分钟';

  @override
  String get playerSettingsSliderStart => '开始';

  @override
  String get playerSettingsSliderEnd => '结束';

  @override
  String get playerSettingsDecodeAutoTip => '自动选择硬件解码,失败时回退到软件解码。推荐。';

  @override
  String get playerSettingsDecodeSoftwareTip => '强制使用软件解码,兼容性最好;硬解花屏/黑屏时的兜底方案。';

  @override
  String get playerSettingsDecodeCopyTip =>
      '硬件解码但将帧拷回内存,可与所有滤镜/弹幕/截图功能共存;略费 CPU。';

  @override
  String get playerSettingsSoftwareDecode => '软件解码';

  @override
  String get playerSettingsCopyBackMode => '回拷模式';

  @override
  String get playerSettingsSpecifyHwdec => '指定硬件解码器';

  @override
  String get playerSettingsNoHwdecAvailable => '未探测到可用的硬件解码器';

  @override
  String get playerQualityTitle => '视频质量';

  @override
  String get playerQualityOriginal => '原画';

  @override
  String get playerQualityCustom => '自定义';

  @override
  String get playerQualityCustomTitle => '自定义视频质量';

  @override
  String get playerQualityDirectUnsupported => '直连播放暂不支持该画质';

  @override
  String get playerQualityLowRiskHint => '选项风控概率相对低，建议优先选择';

  @override
  String get playerQualityOriginalNoAudioHint => '直连播放原画无声音';

  @override
  String get playerQualityOriginalNoAudioTooltip =>
      '由于播放器对音频编码格式的支持有限，直连播放原画可能出现无声音的情况。可尝试切换播放方式为 “NAS 代理播放”。';

  @override
  String get playerSpeedLabel => '倍速';

  @override
  String get playerSettingsAuto => '自动';

  @override
  String get playerTranscodeReasonLowerQuality => '根据视频质量设置降低画质';

  @override
  String get playerTranscodeReasonSubtitleBurn => '字幕烧录';

  @override
  String get playerTranscodeReasonSubtitleToVtt => '字幕转为 vtt 切片';

  @override
  String get playerTranscodeReasonVideoFormat => '视频格式转换';

  @override
  String get playerTranscodeReasonAudioFormat => '音频格式转换';

  @override
  String get playerTranscodeReasonToneMapping => '色调映射';

  @override
  String get playerDecodeMethodSoftware => '软解码';

  @override
  String get playerDecodeMethodQsv => 'QSV 解码';

  @override
  String get playerDecodeMethodVaapi => 'VAAPI 解码';

  @override
  String get playerDecodeMethodNvdec => 'NVDEC 解码';

  @override
  String get playerDecodeMethodRkmpp => 'RKMPP 解码';

  @override
  String get playerEncodeMethodSoftware => '软编码';

  @override
  String get playerEncodeMethodQsv => 'QSV 编码';

  @override
  String get playerEncodeMethodQsvLowPower => 'QSV 低电压编码';

  @override
  String get playerEncodeMethodVaapi => 'VAAPI 编码';

  @override
  String get playerEncodeMethodNvenc => 'NVENC 编码';

  @override
  String get playerEncodeMethodRkmpp => 'RKMPP 编码';

  @override
  String get smartAnalysisQueuedLoading => '片头/片尾分析任务已提交';

  @override
  String get smartAnalysisCloudOrStrmRejected => '网盘或 STRM 视频无法使用“智能分析片头/片尾”功能';

  @override
  String get playerSkipSegmentIntro => '片头';

  @override
  String get playerSkipSegmentRecap => '前情提要';

  @override
  String get playerSkipSegmentOutro => '片尾';

  @override
  String get playerSkipSegmentPreview => '下集预告';

  @override
  String get playerSkipSegmentCommercial => '广告';

  @override
  String get playerSkipSegmentGeneric => '片段';

  @override
  String playerSkipSegmentJoined(String parts) {
    return '$parts';
  }

  @override
  String playerSkipSegmentInSeconds(String seconds, String subject) {
    return '$seconds 秒后跳过$subject';
  }

  @override
  String playerSkipAutoSkipped(String subject) {
    return '已自动跳过$subject';
  }

  @override
  String get playerSettingsSkipRecap => '跳过前情提要';

  @override
  String get playerSettingsSkipPreview => '跳过下集预告';

  @override
  String get playerSettingsSkipCommercial => '跳过广告';

  @override
  String get playerSettingsSmartSkipConfig => '智能跳过配置';

  @override
  String get playerSettingsSkipIntroOnly => '跳过片头';

  @override
  String get playerSettingsSkipOutroOnly => '跳过片尾';

  @override
  String get playerSkipSegmentConnector => '与';

  @override
  String get smartSkipConfigTitle => '智能跳过配置';

  @override
  String get smartSkipSave => '保存';

  @override
  String get smartSkipSaved => '智能跳过配置已保存';

  @override
  String get smartSkipSaveFailed => '保存失败';

  @override
  String get smartSkipLoginRequired => '请先登录后配置';

  @override
  String get smartSkipLoadFailed => '服务端配置加载失败，当前展示默认配置';

  @override
  String get smartSkipDetectMode => '检测模式';

  @override
  String get smartSkipAnimeMode => '动漫模式';

  @override
  String get smartSkipAnimeModeHelp =>
      '将媒体库按动漫处理：调整分析器顺序，让音频指纹比对先于黑帧分析运行，更贴合动画 OP/ED 音频固定、黑帧较少的特点。普通剧集请保持关闭。';

  @override
  String get smartSkipHardwareD3d11va => 'Direct3D 11';

  @override
  String get smartSkipPreferChromaprint => '优先指纹匹配';

  @override
  String get smartSkipPreferChromaprintHelp =>
      '开启后只采信音频指纹（Chromaprint）的比对结果，不再运行章节与黑帧分析。同一部剧有多个文件、片头片尾音频固定重复时识别最准确；单片电影或只有一集时可能找不到结果。';

  @override
  String get smartSkipAlternativeBlackFrame => '备用黑帧分析器';

  @override
  String get smartSkipAlternativeBlackFrameHelp =>
      '改用备用的黑帧检测算法识别片尾，替代默认的片尾黑帧分析器。默认算法找不到片尾（例如滚动字幕边界不清晰）时可以尝试；同一时间只会运行其中一种分析器。';

  @override
  String get smartSkipDetectIntro => '检测片头';

  @override
  String get smartSkipDetectOutro => '检测片尾';

  @override
  String get smartSkipDetectRecap => '检测前情提要';

  @override
  String get smartSkipDetectPreview => '检测下集预告';

  @override
  String get smartSkipDetectCommercial => '检测广告';

  @override
  String get smartSkipAdvanced => '高级';

  @override
  String get smartSkipDurationLimit => '时长限制（秒）';

  @override
  String get smartSkipBoundaryOffset => '边界偏移（秒）';

  @override
  String get smartSkipIntroStartOffset => '片头开始偏移';

  @override
  String get smartSkipIntroEndOffset => '片头结束偏移';

  @override
  String get smartSkipIntroMinDuration => '片头最短时长';

  @override
  String get smartSkipIntroMaxDuration => '片头最长时长';

  @override
  String get smartSkipOutroMinDuration => '片尾最短时长';

  @override
  String get smartSkipOutroMaxDuration => '片尾最长时长';

  @override
  String get smartSkipOutroEndOffset => '片尾结束偏移';

  @override
  String get smartSkipRestoreDefaults => '恢复默认';

  @override
  String get playerSettingsSmartSkipIntro => '跳过片头';

  @override
  String get playerSettingsSmartSkipOutro => '跳过片尾';

  @override
  String get smartSkipAnalysisFailedRetry => '分析请求提交失败，请稍后重试';

  @override
  String get smartSkipLoadConfigFailed => '加载智能跳过配置失败';

  @override
  String get smartSkipSaveConfigFailed => '保存智能跳过配置失败';

  @override
  String get smartSkipConfigConfigure => '配置';

  @override
  String get settingsSmartSkipConfigCaption => '服务端智能分析片头片尾的参数';

  @override
  String get settingsDanmuDandanSource => '弹弹play 弹幕源';

  @override
  String get settingsDanmuDandanSourceCaption =>
      '配置弹弹play官方服务与中转服务，可分别启用并指定优先使用的来源';

  @override
  String get settingsDanmuFallbackServers => '兜底弹幕服务器';

  @override
  String get settingsDanmuFallbackServersCaption =>
      '所有直连弹幕源为空时，按顺序尝试已启用的第三方服务器';

  @override
  String get settingsDanmuFallbackServersHelp =>
      '当服务端为影片找不到弹幕时，会按顺序依次尝试这里添加的第三方弹幕服务器。请填写兼容弹弹play协议的弹幕服务地址（以 http:// 或 https:// 开头的完整网址）；只有开启的服务器才会被尝试。没有现成地址的话，可以在 NAS 上自行部署开源项目 danmu_api 或 misaka_danmu_server，再把部署好的地址填进来。';

  @override
  String get danmuSourceConfigure => '配置';

  @override
  String get danmuSourceSave => '保存';

  @override
  String get danmuSourceSaved => '已保存';

  @override
  String get danmuSourceDeleted => '已删除';

  @override
  String get danmuSourceFallbackDialogTitle => '兜底弹幕服务器';

  @override
  String get danmuSourceFallbackAdd => '添加服务器';

  @override
  String get danmuSourceFallbackEdit => '编辑服务器';

  @override
  String get danmuSourceFallbackNameHint => '名称（可选）';

  @override
  String get danmuSourceFallbackUrlHint => '服务器地址';

  @override
  String get danmuSourceFallbackEmpty => '暂无兜底服务器';

  @override
  String get danmuSourceFallbackDeleteTitle => '删除服务器';

  @override
  String danmuSourceFallbackDeleteMessage(String name) {
    return '确定删除“$name”吗？';
  }

  @override
  String get danmuSourceDelete => '删除';

  @override
  String get danmuSourceUrlInvalid => '地址需以 http:// 或 https:// 开头';

  @override
  String get danmuSourceUrlMissingHost =>
      '地址缺少主机名，请填写完整网址，例如 http://192.168.1.10:7732';

  @override
  String get danmuSourceUrlRequired => '请填写服务器地址';

  @override
  String get danmuSourceUrlMalformed => '地址格式不正确';

  @override
  String get danmuSourceLoadFailed => '读取弹幕源配置失败';

  @override
  String get danmuSourceSaveFailed => '保存弹幕源配置失败';

  @override
  String get danmuSourceDeleteFailed => '删除兜底服务器失败';

  @override
  String get danmuSourceEnabled => '启用';

  @override
  String get danmuSourceRelayRequired => '请填写弹弹play中转地址';

  @override
  String get danmuSourceAppIdRequired => '请填写 AppId';

  @override
  String get danmuSourceAppSecretRequired => '请填写 AppSecret';

  @override
  String get danmuSourceRelayReachable => '弹弹play中继连通';

  @override
  String get danmuSourceRelayUnreachable => '弹弹play中继不可用';

  @override
  String get danmuDandanDialogTitle => '弹弹play 弹幕源';

  @override
  String get danmuDandanOfficialTitle => '官方服务';

  @override
  String get danmuDandanOfficialCaption => '官方开放平台，弹幕更全（含部分美剧）';

  @override
  String get danmuDandanRelayTitle => '中转服务';

  @override
  String get danmuDandanRelayCaption => '通过第三方 ddp 中转访问弹弹play';

  @override
  String get danmuDandanEnable => '启用';

  @override
  String get danmuDandanPreferred => '首选';

  @override
  String get danmuDandanPreferredTooltip => '优先使用该来源搜索，无匹配结果时再尝试另一个';

  @override
  String get danmuDandanPreferredNeedsEnable => '需先启用该来源';

  @override
  String get danmuDandanOfficialAppIdHint => 'AppId';

  @override
  String get danmuDandanOfficialAppSecretHint => 'AppSecret';

  @override
  String get danmuDandanOfficialHint =>
      '在 doc.dandanplay.com/open 免费申请应用获取 AppId/AppSecret';

  @override
  String get danmuDandanRelayUrlHint => 'https://example.com/ddp/v1';

  @override
  String get danmuDandanTest => '测试连通性';

  @override
  String get danmuDandanTesting => '测试中…';

  @override
  String get danmuDandanOfficialTestOk => '官方服务连通';

  @override
  String get danmuDandanOfficialTestFailed => '官方服务不可用';

  @override
  String get danmuDandanRelayTestOk => '中转服务连通';

  @override
  String get danmuDandanRelayTestFailed => '中转服务不可用';

  @override
  String get danmuDandanStatusEnabled => '已启用';

  @override
  String get danmuDandanStatusDisabled => '已停用';

  @override
  String get danmuDandanStatusPreferred => '优先';

  @override
  String get danmuDandanNoneEnabled => '未启用任何弹弹play来源';

  @override
  String get movieDetailGenerateThumbnails => '生成预览图';

  @override
  String get movieDetailThumbnailQueued => '排队中';

  @override
  String get movieDetailThumbnailGenerating => '生成中';

  @override
  String get movieDetailThumbnailRegenerate => '重新生成预览图';

  @override
  String get movieDetailThumbnailNoFile => '无法获取视频文件路径';

  @override
  String movieDetailThumbnailStatus(String status) {
    return '预览图：$status';
  }

  @override
  String get movieDetailThumbnailQueuedToast => '预览图生成任务已加入队列';

  @override
  String get movieDetailThumbnailCompletedToast => '预览图生成完成，播放时悬浮进度条即可预览';

  @override
  String movieDetailThumbnailFailed(String error) {
    return '预览图生成失败：$error';
  }

  @override
  String get movieDetailThumbnailFailedGeneric => '预览图生成失败';

  @override
  String get movieDetailThumbnailCompletedShort => '已生成';

  @override
  String get movieDetailThumbnailStale => '已生成，但影片文件已更新，建议重新生成';

  @override
  String get movieDetailThumbnailFailedShort => '生成失败';

  @override
  String get movieDetailThumbnailFailureDialogTitle => '预览图生成失败';

  @override
  String get settingsGpuDecodeTitle => 'GPU 硬件加速';

  @override
  String get settingsGpuDecodeCaption => '使用服务器 GPU 加速智能跳过分析与影片预览图生成';

  @override
  String get settingsGpuDecodeEnable => '启用 GPU 硬件加速';

  @override
  String get settingsGpuDecodeHelp =>
      '作用于服务端所有使用 ffmpeg 的功能，包括智能跳过分析扫描与影片预览图生成。新安装默认选择独立显卡（没有时选择可用的集成显卡），未列出设备时由 CPU 处理。';

  @override
  String get settingsGpuDecodePreferred => '首选 GPU';

  @override
  String get settingsGpuDecodeCpuFallback => 'GPU 不支持该影片格式时，自动切换为 CPU';

  @override
  String get settingsGpuDecodeCpuFallbackHelp =>
      '建议开启，尤其是低配 GPU，否则容易导致分析或预览图生成失败。';

  @override
  String get settingsGpuDecodeNone => '不使用 GPU（仅 CPU）';

  @override
  String get settingsGpuDecodeNoneDetected => '未检测到可用的 GPU，将使用 CPU 处理。';

  @override
  String get settingsGpuDecodeDetecting => '正在检测服务器 GPU…';

  @override
  String get settingsGpuDecodeUnavailable => '无法读取服务器 GPU 信息，将使用 CPU 处理。';

  @override
  String get settingsGpuDecodeUnavailableSuffix => '（不可用）';

  @override
  String get settingsGpuDecodeSelectedUnavailable => '该 GPU 当前不可用，将使用 CPU 处理。';

  @override
  String get settingsGpuDecodeDiscrete => '独立显卡';

  @override
  String get settingsGpuDecodeIntegrated => '集成显卡';

  @override
  String get settingsGpuDecodeCaptionOff => '已关闭 · 使用 CPU 处理';

  @override
  String settingsGpuDecodeCaptionOn(String gpu) {
    return '已开启 · $gpu';
  }

  @override
  String get settingsGpuDecodeCaptionCpuFallback => 'GPU 不支持时自动切换为 CPU';

  @override
  String get settingsGpuDecodeSaveFailed => '保存 GPU 设置失败，请稍后重试。';

  @override
  String get settingsGpuDecodeSaved => 'GPU 设置已保存';

  @override
  String get settingsThumbnailScanTitle => '视频预览图生成';

  @override
  String get settingsThumbnailScanCaption => '按计划扫描 NAS 目录，自动为缺少预览图的视频生成进度条预览图';

  @override
  String get settingsThumbnailScanConfigure => '配置';

  @override
  String get settingsThumbnailScanCaptionNone => '未配置';

  @override
  String settingsThumbnailScanCaptionEnabled(String schedule, int count) {
    return '$schedule · $count 个目录';
  }

  @override
  String settingsThumbnailScanCaptionDisabled(String schedule, int count) {
    return '已停用 · $schedule · $count 个目录';
  }

  @override
  String get settingsThumbnailScanCaptionScanning => '扫描中';

  @override
  String get thumbnailScanDialogTitle => '视频预览图生成';

  @override
  String get thumbnailScanDialogEnable => '启用定时扫描';

  @override
  String get thumbnailScanDialogEnableCaption =>
      '开启后按下方周期自动扫描所选目录，为缺少预览图的视频生成预览图';

  @override
  String get thumbnailScanDialogCronLabel => '执行周期（cron 表达式）';

  @override
  String get thumbnailScanDialogCronGenerate => '生成器';

  @override
  String get thumbnailScanDialogCronChecking => '校验中…';

  @override
  String thumbnailScanDialogCronInvalid(String error) {
    return '表达式无效：$error';
  }

  @override
  String get thumbnailScanDialogCronInvalidShort => 'cron 表达式无效';

  @override
  String get thumbnailScanDialogCronRequired => '请填写 cron 表达式';

  @override
  String get thumbnailScanDialogCronCustom => '自定义计划';

  @override
  String thumbnailScanDialogCronNextRun(String time) {
    return '下次运行：$time';
  }

  @override
  String get thumbnailScanDialogDirsLabel => '扫描目录';

  @override
  String get thumbnailScanDialogDirsPick => '选择目录';

  @override
  String get thumbnailScanDialogDirsEmpty => '未选择目录';

  @override
  String get thumbnailScanDialogDirsRequired => '请至少选择一个扫描目录';

  @override
  String get thumbnailScanDialogTooManyDirs => '扫描目录过多';

  @override
  String thumbnailScanDialogStatusRunning(String dir, int count) {
    return '扫描中：$dir（已发现 $count 个视频）';
  }

  @override
  String thumbnailScanDialogStatusScanning(int count) {
    return '扫描中（已发现 $count 个视频）';
  }

  @override
  String thumbnailScanDialogStatusScanningDir(String dir, int count) {
    return '扫描中：$dir（已发现 $count 个视频）';
  }

  @override
  String thumbnailScanDialogStatusGenerating(int done, int total) {
    return '生成预览图中：已完成 $done/$total';
  }

  @override
  String get thumbnailScanDialogStatusGeneratingIdle => '生成预览图中：正在等待生成队列';

  @override
  String thumbnailScanDialogStatusGeneratingFailed(
    int done,
    int total,
    int failed,
  ) {
    return '生成预览图中：已完成 $done/$total（失败 $failed）';
  }

  @override
  String get thumbnailScanDialogStatusQueued => '已加入扫描队列';

  @override
  String get thumbnailScanDialogStatusTitle => '扫描状态';

  @override
  String get thumbnailScanDialogStatusNever => '尚未执行过扫描';

  @override
  String thumbnailScanDialogStatusLastOk(
    String time,
    int scanned,
    int queued,
    int generated,
  ) {
    return '上次扫描：$time · 发现 $scanned 个视频 · 入队 $queued 个 · 成功 $generated 个';
  }

  @override
  String thumbnailScanDialogStatusLastOkFailed(
    String time,
    int scanned,
    int queued,
    int generated,
    int failed,
  ) {
    return '上次扫描：$time · 发现 $scanned 个视频 · 入队 $queued 个 · 成功 $generated 个 · 失败 $failed 个';
  }

  @override
  String thumbnailScanDialogStatusLastFailed(String time) {
    return '上次扫描：$time · 失败';
  }

  @override
  String get thumbnailScanDialogSaved => '配置已保存';

  @override
  String get thumbnailScanDialogSaveFailedGeneric => '保存失败';

  @override
  String get thumbnailScanDialogScanNow => '立即扫描';

  @override
  String get thumbnailScanDialogScanNowTip => '立即执行一次扫描';

  @override
  String get thumbnailScanDialogTriggerFailedGeneric => '触发扫描失败';

  @override
  String get thumbnailScanDialogLoadFailed => '读取扫描配置失败';

  @override
  String settingsThumbnailScanFailureBadgeTip(int count) {
    return '上次扫描有 $count 个视频预览图生成失败，点击配置查看原因';
  }

  @override
  String get thumbnailScanDialogFailureReasonLink => '失败原因';

  @override
  String get thumbnailScanFailuresDialogTitle => '预览图生成失败原因';

  @override
  String get thumbnailScanFailuresEmpty => '暂无本次扫描的失败详情';

  @override
  String thumbnailScanFailuresRawErrorLabel(String error) {
    return '原始错误：$error';
  }

  @override
  String get thumbnailScanFailureReasonFileUnreadable =>
      '文件无法读取，或已被移动/删除。请检查文件是否仍存在，以及飞牛是否已授予本应用该目录的访问权限。';

  @override
  String get thumbnailScanFailureReasonFfmpegUnavailable =>
      '服务器未安装或找不到 ffmpeg，无法生成预览图，请联系管理员检查服务端环境。';

  @override
  String get thumbnailScanFailureReasonDurationUnreadable =>
      '无法读取视频时长，文件可能已损坏或格式不受支持。';

  @override
  String get thumbnailScanFailureReasonTooShort =>
      '视频时长过短（不足 2 秒），无法生成有意义的预览图。';

  @override
  String get thumbnailScanFailureReasonTimeout =>
      '生成超时：视频较长或服务器性能有限，本次未能完成，下次扫描会自动重试。';

  @override
  String get thumbnailScanFailureReasonDecodeFailed =>
      '视频解码失败，文件可能已损坏或编码格式不受支持。';

  @override
  String get thumbnailScanFailureReasonSheetInvalid =>
      '生成的预览图文件异常，可能是磁盘空间不足或写入失败。';

  @override
  String get thumbnailScanFailureReasonDirInaccessible =>
      '无法访问该目录：目录不存在，或未在飞牛中授予本应用访问权限。';

  @override
  String get thumbnailScanFailureReasonGeneric => '生成失败，请稍后重试，或查看服务端日志了解详情。';

  @override
  String get thumbnailScanDialogAlreadyRunning => '已有扫描任务正在进行，请等待完成';

  @override
  String thumbnailScanDialogDirsNotSaved(int count) {
    return '有 $count 个扫描目录尚未保存，请先保存配置';
  }

  @override
  String thumbnailScanDialogDirsInaccessible(String dirs) {
    return '飞鲸影视无法访问「$dirs」，请给飞鲸影视服务端添加目录访问权限';
  }

  @override
  String thumbnailScanRunFinished(int scanned, int queued, int generated) {
    return '预览图扫描完成：发现 $scanned 个视频，$queued 个已加入生成队列 · 成功 $generated 个';
  }

  @override
  String thumbnailScanRunFinishedFailed(
    int scanned,
    int queued,
    int generated,
    int failed,
  ) {
    return '预览图扫描完成：发现 $scanned 个视频，$queued 个已加入生成队列 · 成功 $generated 个 · 失败 $failed 个';
  }

  @override
  String thumbnailScanRunFailed(String error) {
    return '预览图扫描失败：$error';
  }

  @override
  String get thumbnailScanRunFailedGeneric => '预览图扫描失败';

  @override
  String get thumbnailScanDialogUnsavedDirsTitle => '发现尚未保存的扫描目录修改';

  @override
  String get thumbnailScanDialogUnsavedDirsMessage =>
      '是否保存修改？点击「保存」后将按修改后目录扫描。';

  @override
  String get thumbnailScanDialogUnsavedDirsSave => '保存';

  @override
  String get thumbnailScanDialogUnsavedDirsDiscard => '抛弃修改';

  @override
  String get cronGeneratorTitle => 'cron 表达式生成器';

  @override
  String get cronGeneratorTabSecond => '秒';

  @override
  String get cronGeneratorTabMinute => '分';

  @override
  String get cronGeneratorTabHour => '时';

  @override
  String get cronGeneratorTabDayOfMonth => '日';

  @override
  String get cronGeneratorTabMonth => '月';

  @override
  String get cronGeneratorTabDayOfWeek => '周';

  @override
  String get cronGeneratorTabYear => '年';

  @override
  String get cronGeneratorEvery => '每（*）';

  @override
  String get cronGeneratorRangePrefix => '周期 从';

  @override
  String get cronGeneratorRangeTo => '到';

  @override
  String get cronGeneratorIncrementPrefix => '从';

  @override
  String get cronGeneratorIncrementEvery => '开始，每';

  @override
  String get cronGeneratorSpecific => '指定';

  @override
  String get cronGeneratorUnspecified => '不指定';

  @override
  String get cronGeneratorEveryDay => '每日';

  @override
  String get cronGeneratorEveryMonth => '每月';

  @override
  String get cronGeneratorEveryYear => '每年';

  @override
  String get cronGeneratorYearUnspecified => '不指定（可选）';

  @override
  String get cronGeneratorYearHint => '年份留空生成 6 段表达式，指定后为 7 段';

  @override
  String get cronGeneratorNearestWeekdayPrefix => '每月';

  @override
  String get cronGeneratorNearestWeekdaySuffix => '号最近的那个工作日';

  @override
  String get cronGeneratorLastDay => '本月最后一日';

  @override
  String get cronGeneratorNthPrefix => '第';

  @override
  String get cronGeneratorNthMiddle => '个';

  @override
  String get cronGeneratorLastWeekdayPrefix => '本月最后一个';

  @override
  String get cronGeneratorPreviewLabel => '表达式预览';

  @override
  String get cronGeneratorValid => '合法';

  @override
  String get cronGeneratorInvalid => '表达式无效';

  @override
  String cronGeneratorNextRuns(int count) {
    return '最近 $count 次运行时间';
  }

  @override
  String get cronGeneratorUnparseable => '无法解析原表达式，已重置为默认';

  @override
  String get cronGeneratorAm => '上午';

  @override
  String get cronGeneratorPm => '下午';

  @override
  String cronGeneratorMonthN(int n) {
    return '$n月';
  }

  @override
  String get cronWeekdaySun => '周日';

  @override
  String get cronWeekdayMon => '周一';

  @override
  String get cronWeekdayTue => '周二';

  @override
  String get cronWeekdayWed => '周三';

  @override
  String get cronWeekdayThu => '周四';

  @override
  String get cronWeekdayFri => '周五';

  @override
  String get cronWeekdaySat => '周六';

  @override
  String cronDescDaily(String time) {
    return '每天 $time';
  }

  @override
  String cronDescWeekly(String days, String time) {
    return '每周$days $time';
  }

  @override
  String cronDescMonthly(String days, String time) {
    return '每月 $days 号 $time';
  }

  @override
  String cronDescEveryNSeconds(int n) {
    return '每 $n 秒';
  }

  @override
  String cronDescEveryNMinutes(int n) {
    return '每 $n 分钟';
  }

  @override
  String cronDescEveryNHours(int n) {
    return '每 $n 小时';
  }

  @override
  String get nasDirPickerTitle => '选择扫描目录';

  @override
  String nasDirPickerLimitReached(String max) {
    return '最多选择 $max 个目录';
  }

  @override
  String get settingsThumbnailScanPermHint =>
      '需要在飞牛 -> 系统设置 -> 应用 -> 飞鲸影视中添加所要扫描的目录的访问权限，否则无法获取视频预览图。';

  @override
  String thumbnailScanScriptSavedToast(String path) {
    return '修复脚本已保存：$path';
  }

  @override
  String thumbnailScanScriptSaveFailedToast(String error) {
    return '保存修复脚本失败：$error';
  }

  @override
  String get settingsGroupClient => '客户端';

  @override
  String get settingsGroupServiceSecurity => '服务与安全';

  @override
  String get settingsGroupAppInfo => '应用信息';

  @override
  String get settingsGroupUpdatePreferences => '更新偏好';

  @override
  String get settingsGroupDownloadProxy => '下载代理';

  @override
  String get settingsGroupProjectSupport => '项目与支持';

  @override
  String get settingsGroupConnection => '连接与授权';

  @override
  String get settingsGroupAnalysis => '智能分析';

  @override
  String get settingsGroupDanmaku => '弹幕';

  @override
  String get settingsGroupPreview => '预览图';

  @override
  String get settingsGroupDecode => '硬件加速';

  @override
  String get settingsGroupTheme => '主题';

  @override
  String get settingsGroupPlayer => '播放器';

  @override
  String get cronGeneratorOptionIncrement => '按间隔重复';

  @override
  String get cronGeneratorOptionNthWeekday => '第 N 个星期';

  @override
  String get cronGeneratorOptionLastWeekday => '最后一个星期';

  @override
  String get settingsGroupScanSchedule => '扫描计划';

  @override
  String get settingsGroupManageScanDirectories => '管理扫描目录';

  @override
  String get settingsScanPermissionRepairHint =>
      '如已配置目录访问权限仍然出现无法访问的情况，请连接 NAS SSH，切换到 root 用户下，执行此脚本进行修复。';

  @override
  String get settingsScanPermissionRepair => '目录权限修复';

  @override
  String get settingsScanExportRepairScript => '导出修复脚本';

  @override
  String get settingsThemeDefault => '默认';

  @override
  String get settingsThemeGlass => '磨砂玻璃';

  @override
  String get settingsThemeAmber => '琥珀光晕';

  @override
  String get settingsThemeIce => '冰蓝雾面';

  @override
  String get settingsThemeJade => '松林暗场';

  @override
  String get settingsThemeVelvet => '红幕绒影';

  @override
  String get settingsThemePrism => '棱镜折光';

  @override
  String get settingsThemeFilm => '胶片漏光';

  @override
  String get settingsThemeEmulsion => '磷光暗房';

  @override
  String get settingsThemeGrit => '炭砂银幕';

  @override
  String get settingsThemeRelief => '赤砂等高线';

  @override
  String get settingsThemeFoil => '斜纹金属';

  @override
  String get settingsThemeAurora => '极光流绸';

  @override
  String get settingsThemeAmethyst => '紫晶夜幕';

  @override
  String get settingsThemeDamask => '赤绢织纹';

  @override
  String get settingsThemeDarkOnly => '仅深色';

  @override
  String get settingsThemeFlexible => '深浅可切换';

  @override
  String get settingsThemeMacOnly => '仅 macOS';

  @override
  String get settingsThemeVeryPeri => '长春花蓝';

  @override
  String get settingsThemeRhone => '罗讷星夜';

  @override
  String get settingsThemeWaterLilies => '睡莲·云朵';

  @override
  String get settingsThemeAlmondBlossom => '杏花';

  @override
  String get settingsThemeStarryNight => '星月夜';

  @override
  String get settingsThemeImpressionSunrise => '日出·印象';

  @override
  String get settingsThemeDynamic => '动态';

  @override
  String get settingsThemeMorandiRose => '玫瑰灰雾';

  @override
  String get settingsThemeMorandiBlue => '雾海灰蓝';

  @override
  String get settingsThemeMorandiSage => '鼠尾草绿';

  @override
  String get settingsThemeMorandiMauve => '暮色灰紫';

  @override
  String get settingsThemeMorandiCream => '奶油黄昏';

  @override
  String get settingsThemeMorandiClay => '陶土余温';

  @override
  String get settingsThemeMorandiTeal => '静谧灰青';

  @override
  String get settingsThemeMorandiTaupe => '浅咖薄暮';

  @override
  String get settingsThemeOrientalTianqing => '汝窑天青';

  @override
  String get settingsThemeOrientalRouge => '胭脂水红';

  @override
  String get settingsThemeOrientalBamboo => '竹青烟雨';

  @override
  String get settingsThemeOrientalApricot => '缃色杏黄';

  @override
  String get settingsThemeOrientalIndigo => '黛蓝远山';

  @override
  String get settingsThemeOrientalLotus => '藕荷暮云';

  @override
  String get settingsThemeCandySolidMint => '青绿 · 单色';

  @override
  String get settingsThemeCandySolidLime => '黄绿 · 单色';

  @override
  String get settingsThemeCandySolidCream => '奶油黄 · 单色';

  @override
  String get settingsThemeCandySolidCoral => '珊瑚粉 · 单色';

  @override
  String get settingsThemeCandySolidTaro => '香芋紫 · 单色';

  @override
  String get settingsThemeCandyGradMint => '青绿黄绿 · 渐变';

  @override
  String get settingsThemeCandyGradLime => '奶油黄绿 · 渐变';

  @override
  String get settingsThemeCandyGradCream => '珊瑚奶黄 · 渐变';

  @override
  String get settingsThemeCandyGradCoral => '香芋珊瑚 · 渐变';

  @override
  String get settingsThemeCandyGradTaro => '香芋青绿 · 渐变';

  @override
  String get settingsThemeFixed => '固定配色';

  @override
  String get settingsThemePagePrevious => '上一页';

  @override
  String get settingsThemePageNext => '下一页';

  @override
  String get settingsThemePantoneRoseSerenity => '粉蓝织梦';

  @override
  String get settingsThemePantonePeach => '桃绒晨光';

  @override
  String get settingsThemePantonePeri => '长春花幻蓝';

  @override
  String get settingsThemePantoneMocha => '慕斯暖棕';

  @override
  String get settingsThemePantoneAqua => '晴海水光';

  @override
  String get settingsCustomGlass => '使用 Liquid Glass 组件';

  @override
  String get settingsAccentWheel => '色轮';

  @override
  String get settingsAccentSliders => '滑块';

  @override
  String get settingsCustomAccent => '强调色';

  @override
  String get settingsCustomThemes => '自定义主题';

  @override
  String get settingsCustomThemesCaption => '选择本机图片作为背景，图片不会上传。';

  @override
  String get settingsCustomAdd => '选择本机图片';

  @override
  String get settingsCustomImportError => '图片读取失败，请选择有效图片。';

  @override
  String get settingsCustomBlur => '背景模糊';

  @override
  String get settingsCustomBlurCaption => '只调整背景图片，不影响文字。';

  @override
  String get settingsCustomOpacity => '前景色透明度';

  @override
  String get settingsCustomOpacityCaption => '调整覆盖在图片上的主题色强度。';

  @override
  String get settingsAppearanceLiquidGlass => '液态玻璃';

  @override
  String get settingsAppearanceLiquidGlassTint => '色调';

  @override
  String get settingsAppearanceLiquidGlassTintCaption => '统一调节液态玻璃着色程度。';

  @override
  String get settingsAppearanceLiquidGlassClear => '清澈';

  @override
  String get settingsAppearanceLiquidGlassTinted => '浓郁';

  @override
  String get libraryCoverEdit => '编辑封面';

  @override
  String get libraryCoverTitleBelow => '在封面下方显示媒体库名称';

  @override
  String get libraryCoverTitle => '编辑媒体库封面';

  @override
  String get libraryCoverDefault => '默认';

  @override
  String get libraryCoverCustom => '自定义';

  @override
  String get libraryCoverUpload => '上传图片';

  @override
  String get libraryCoverUploadHint => '支持 JPG、JPEG、PNG、WEBP 格式，大小 ≤ 5MB';

  @override
  String get libraryCoverLoadFailed => '无法加载媒体库封面。';

  @override
  String get libraryCoverRetry => '重试';

  @override
  String get libraryCoverInvalidImage =>
      '请选择不超过 5 MB 的 JPG、JPEG、PNG 或 WEBP 图片。';

  @override
  String get libraryCoverSaveFailed => '无法保存媒体库封面，请重试。';

  @override
  String get libraryCoverCropTitle => '裁剪图片';

  @override
  String get libraryCoverCropHint => '16:9 · 拖动调整裁剪位置';

  @override
  String get libraryCoverCropSave => '保存';

  @override
  String get loginLanDiscoveryEntry => '发现局域网内服务器';

  @override
  String get lanDiscoveryTitle => '局域网内服务器';

  @override
  String get lanDiscoveryScanning => '正在搜索局域网内服务器…';

  @override
  String get lanDiscoveryScanningHint => '请确保设备与 NAS 连接在同一局域网';

  @override
  String get lanDiscoveryEmptyTitle => '未发现局域网内服务器';

  @override
  String get lanDiscoveryEmptyHint => '请确认 NAS 已开机，且与当前设备处于同一局域网';

  @override
  String get lanDiscoveryErrorTitle => '搜索失败';

  @override
  String get lanDiscoveryErrorHint => '无法启动局域网设备搜索，请稍后重试';

  @override
  String get lanDiscoveryRetry => '重新搜索';

  @override
  String get lanDiscoveryClose => '关闭';

  @override
  String get lanDiscoverySelectHint => '点击设备即可自动填入登录地址';

  @override
  String get settingsPrivacyProxyPreset => '代理线路';

  @override
  String get settingsPrivacyProxyPresetCustom => '自定义';

  @override
  String get settingsPrivacyProxyUrlPlaceholder => 'https://example.com/';

  @override
  String get settingsPrivacyProxyInvalidUrl => '请输入有效的 HTTPS 代理地址';

  @override
  String get settingsGroupNativeComposition => '原生合成';

  @override
  String get settingsNativeCompositionTitle => '原生 HDR 合成';

  @override
  String get settingsNativeCompositionCaption =>
      '使用 macOS 原生合成输出视频、字幕与弹幕（仅 macOS 生效，其他平台始终走纹理输出）';

  @override
  String get settingsNativeCompositionModeOff => '关闭';

  @override
  String get settingsNativeCompositionModeProbe => '探测';

  @override
  String get settingsNativeCompositionModeAuto => '自动';

  @override
  String settingsNativeCompositionEffective(
    String effective,
    String buildDefault,
  ) {
    return '当前生效：$effective（构建默认：$buildDefault）';
  }
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get videoDownloadPaused => '已暫停';

  @override
  String get videoDownloadResume => '繼續下載';

  @override
  String get videoDownloadSelect => '多選';

  @override
  String get videoDownloadSelectAll => '全選';

  @override
  String get videoDownloadUnselect => '取消全選';

  @override
  String get videoDownloadConfirm => '確認刪除';

  @override
  String get videoDownloadRemoveHint => '未完成的下載將停止，已儲存的檔案會保留。';

  @override
  String get videoDownloadAction => '下載';

  @override
  String get videoDownloadDisclaimer => '免責聲明';

  @override
  String get videoDownloadTerms =>
      '請注意，如果由於下載、分享或傳播內容違反相關的版權法律和規定，您需自行承擔全部責任。飛牛和飛鯨影視不對因使用本應用程式或下載的內容所引發的任何後果承擔責任。\n請理解並同意此聲明後，再繼續下載內容。';

  @override
  String get videoDownloadAgree => '同意並繼續';

  @override
  String get videoDownloadTitle => '下載影片';

  @override
  String get videoDownloadQuality => '下載解析度';

  @override
  String get videoDownloadDirectory => '儲存位置';

  @override
  String get videoDownloadInvalidDirectory => '請選擇或輸入有效的絕對目錄路徑。';

  @override
  String get videoDownloadPickerFailed => '無法開啟目錄選擇器，請手動輸入路徑。';

  @override
  String get videoDownloadChooseFolder => '選擇儲存位置';

  @override
  String get videoDownloadChooseShort => '選擇…';

  @override
  String get videoDownloadLoadFailed => '無法取得下載畫質';

  @override
  String get videoDownloadError => '無法建立下載任務，請重試';

  @override
  String get videoDownloadAdded => '已新增下載，可在標題列查看進度';

  @override
  String get videoDownloadDuplicate => '此畫質已在下載中';

  @override
  String get videoDownloadTasks => '下載任務';

  @override
  String get videoDownloadActive => '下載中';

  @override
  String get videoDownloadCompleted => '已下載';

  @override
  String get videoDownloadEmpty => '暫無下載任務';

  @override
  String get videoDownloadEmptyCompleted => '暫無已下載的影片';

  @override
  String get videoDownloadPreparing => '準備中';

  @override
  String get videoDownloadWaitingForTranscode => '等待轉碼';

  @override
  String videoDownloadTranscoding(int percent) {
    return '轉碼中 $percent%';
  }

  @override
  String get videoDownloadFailed => '下載失敗';

  @override
  String get videoDownloadCancelled => '已取消';

  @override
  String get videoDownloadRemove => '刪除任務';

  @override
  String get videoDownloadDeleteTitle => '刪除下載任務';

  @override
  String videoDownloadDeleteBody(String title) {
    return '確定要刪除下載任務「$title」嗎？';
  }

  @override
  String get videoDownloadDeleteFiles => '是否同時刪除已下載的檔案';

  @override
  String get videoDownloadDeleteFilesHint => '包含未下載完的暫存檔案和已下載完成的影片檔案，刪除後無法復原。';

  @override
  String get videoDownloadDanmaku => '同時下載彈幕';

  @override
  String get videoDownloadDanmakuFailed => '彈幕下載失敗，已僅下載影片';

  @override
  String get localPlayerAudio => '音訊';

  @override
  String get localPlayerSubtitle => '字幕';

  @override
  String get localPlayerTrackOff => '關閉';

  @override
  String get localPlayerTrackAuto => '自動';

  @override
  String get localPlayerDanmakuUnavailable => '無可用彈幕';

  @override
  String get posterRematched => '已重新匹配';

  @override
  String get posterRefreshToView => '請重新整理後再查看';

  @override
  String get manualMatchMovie => '手動匹配影片';

  @override
  String get manualMatchSearchHint => '請輸入影片名稱';

  @override
  String get manualMatchCollapse => '收起';

  @override
  String get manualMatchSearchTitle => '搜尋要匹配的影片';

  @override
  String get manualMatchFailed => '匹配失敗，請重試';

  @override
  String get manualMatchOptional => '選填';

  @override
  String get manualMatchSpecials => '（特別篇請填入「0」）';

  @override
  String get manageVersionsTitle => '管理版本';

  @override
  String manageVersionsCount(int count) {
    return '共 $count 個版本';
  }

  @override
  String get manageVersionsLoading => '正在載入版本';

  @override
  String get manageVersionsEmpty => '暫無版本';

  @override
  String get manageVersionsFailed => '載入版本失敗';

  @override
  String get manageVersionsUnmatch => '解除與目前影片的匹配';

  @override
  String get manageVersionsMatch => '匹配為其他影片';

  @override
  String manageVersionsDeleteTitle(String title, int count) {
    return '刪除 《$title》 的 $count 個版本';
  }

  @override
  String get manageVersionsDeleteDescription =>
      '從媒體庫移除後，所選影片檔案將不再被掃描加入目前媒體庫。請確認是否同時刪除關聯的影片檔案。';

  @override
  String get manageVersionsRemoveAndDelete => '移除並刪除檔案';

  @override
  String get manageVersionsRemoveOnly => '僅移除';

  @override
  String get manageVersionsUnmatchTitle => '解除影片匹配';

  @override
  String get manageVersionsUnmatchDescription =>
      '解除後影片將以檔案形式展示，並出現在「其他」分類中。該影片將不再自動匹配，可手動重新匹配。';

  @override
  String get manageVersionsConfirmUnmatch => '確認解除';

  @override
  String get manageVersionsManualMatch => '手動匹配';

  @override
  String get manageVersionsLocation => '檔案位置';

  @override
  String manageVersionsFileCount(int count) {
    return '共 $count 個';
  }

  @override
  String get manageVersionsViewAll => '查看全部';

  @override
  String get manageVersionsMatchInfo => '匹配影片資訊';

  @override
  String get manageVersionsType => '類型';

  @override
  String get manageVersionsMovie => '電影';

  @override
  String get manageVersionsTv => '電視節目';

  @override
  String get manageVersionsName => '影片名稱';

  @override
  String get manageVersionsNoResults => '暫無搜尋結果';

  @override
  String get manageVersionsSeason => '季';

  @override
  String get manageVersionsEpisode => '集';

  @override
  String get manageVersionsSeasonHint => '請輸入季數';

  @override
  String get manageVersionsEpisodeHint => '請輸入集數';

  @override
  String get manageVersionsInvalidEpisode => '集數不能為 0';

  @override
  String manageVersionsAddedAt(String date) {
    return '新增於 $date';
  }

  @override
  String get appTitle => '飛鯨影視';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsScanDirectoriesSearch => '搜尋掃描目錄';

  @override
  String settingsScanDirectoriesCount(int count) {
    return '已選 $count 個目錄';
  }

  @override
  String get settingsSearchPlaceholder => '尋找設定';

  @override
  String get settingsSectionAccount => '帳號';

  @override
  String get settingsSectionAppearance => '外觀';

  @override
  String get settingsSectionGeneral => '一般';

  @override
  String get settingsLanguageTitle => '語言';

  @override
  String get settingsLanguageCaption => '選擇應用介面的顯示語言';

  @override
  String get settingsSectionServer => '伺服器';

  @override
  String get settingsSectionPrivacy => '隱私與安全';

  @override
  String get settingsSectionAbout => '關於';

  @override
  String get settingsAccountUnloaded => '未載入使用者資訊';

  @override
  String get settingsAccountUnloadedCaption => '登入後將在首頁自動完成使用者資訊驗證';

  @override
  String get settingsAccountAdminBadge => '管理員';

  @override
  String get settingsAccountSignOut => '登出';

  @override
  String get settingsAccountSignOutCaption => '登出目前帳號';

  @override
  String get settingsAccountSignOutConfirm => '確認登出目前帳號？';

  @override
  String get settingsAppearanceThemeMode => '佈景模式';

  @override
  String get settingsAppearanceThemeModeCaption => '切換淺色、深色，或跟隨系統外觀';

  @override
  String get settingsAppearanceFollowSystem => '跟隨系統';

  @override
  String get settingsAppearanceManual => '手動設定';

  @override
  String get settingsAppearanceColor => '顏色';

  @override
  String get settingsAppearanceColorCaption => '請選擇佈景顏色';

  @override
  String get settingsAppearanceDark => '深色';

  @override
  String get settingsAppearanceLight => '淺色';

  @override
  String get settingsAppearanceNavStyle => '導覽列樣式';

  @override
  String get settingsAppearanceNavStyleCaption => '請選擇導覽檢視版面';

  @override
  String get settingsAppearanceShellFrostedGlass => '磨砂玻璃效果';

  @override
  String get settingsAppearanceShellFrostedGlassCaption => '讓標題列和側邊欄使用半透明磨砂背景';

  @override
  String get settingsAppearanceDetailsLiquidGlass => '播放詳細資訊面板啟用液態玻璃效果';

  @override
  String get settingsAppearanceDetailsLiquidGlassCaption =>
      '開啟後播放詳細資訊面板使用帶動畫的液態玻璃樣式，關閉則使用靜態毛玻璃樣式';

  @override
  String get settingsGeneralFontSize => '字型大小';

  @override
  String get settingsGeneralFontSizeCaption => '調整應用程式整體文字大小';

  @override
  String get settingsGeneralShortcuts => '快速鍵設定';

  @override
  String get settingsGeneralShortcutsCaption => '自訂快速鍵';

  @override
  String get settingsGeneralCustomize => '自訂';

  @override
  String get settingsGeneralResetImageCache => '重置圖片快取';

  @override
  String get settingsGeneralResetImageCacheCaption => '清理已快取的圖片，瀏覽時將重新從伺服器載入圖片';

  @override
  String get settingsGeneralResetImageCacheButton => '重置';

  @override
  String get settingsGeneralResetImageCacheSuccess => '圖片快取已重置';

  @override
  String get settingsServerEnable => '啟用飛鯨伺服器';

  @override
  String get settingsServerEnableCaption => '啟用後可連接飛鯨伺服器，實現智慧辨識片頭／片尾、彈幕等功能支援';

  @override
  String get settingsServerAddress => '飛鯨伺服器位址';

  @override
  String get settingsServerAddressHttpsRequired => '必須使用 HTTPS 位址';

  @override
  String get settingsServerAddressIncomplete => '請填寫完整的伺服器 URL';

  @override
  String get settingsServerAuthCode => '授權碼';

  @override
  String get settingsServerAuthCodePlaceholder => '填寫授權碼';

  @override
  String get settingsServerAuthCodeFilled => '已填寫飛鯨伺服器授權碼';

  @override
  String get settingsServerAuthCodePrompt => '填寫飛鯨伺服器授權碼';

  @override
  String get settingsServerAuthCodeLabel => '請輸入飛鯨伺服器授權碼：';

  @override
  String get settingsServerAuthCodeHint => '請點擊飛鯨伺服器頁面的「授權碼管理」，產生授權碼後貼到這裡。';

  @override
  String get settingsServerAuthCodeHelp =>
      '開啟飛牛 OS 桌面中的「飛鯨影視」，點擊「授權碼管理」進入授權管理頁，為這台用戶端產生新授權碼（只顯示一次），複製後貼到此處。舊版授權碼仍可連線，但彈幕、片頭片尾與預覽圖能力需換用新授權碼。\\n新授權碼需要伺服端版本 >= 2.1.0；更低版本的伺服端請繼續使用舊版授權碼。';

  @override
  String get authCodeInvalid => '授權碼無效，請檢查後重新輸入';

  @override
  String get authCodeExpired => '授權碼已過期，請在伺服端管理頁重新產生';

  @override
  String get authCodeDisabled => '授權碼已被停用，請聯絡伺服端管理員';

  @override
  String get authCodeDeviceMismatch => '授權碼已綁定其他裝置，無法更換。請聯絡管理員為目前裝置產生新的授權碼';

  @override
  String get authCodeRateLimited => '失敗次數過多，請稍後再試';

  @override
  String get authCodeReplayed => '請求已過期或重複，請重試';

  @override
  String get authCodeReadOnly => '目前授權碼為唯讀權限，無法修改伺服端設定';

  @override
  String get authCodeActivateSuccess => '授權碼啟用成功';

  @override
  String get authCodeActivateFailed => '授權碼啟用失敗';

  @override
  String get authCodeServerTooOld => '目前伺服端不支援新版授權碼，請先升級伺服端';

  @override
  String get settingsServerAuthCodeName => '授權碼名稱';

  @override
  String get settingsServerAuthCodeExpiry => '有效期';

  @override
  String get settingsServerAuthCodePermanent => '永久';

  @override
  String get settingsServerAuthCodeScope => '權限';

  @override
  String get settingsServerAuthCodeScopeReadOnly => '唯讀';

  @override
  String get settingsServerAuthCodeScopeReadWrite => '讀寫';

  @override
  String get settingsServerAuthCodeActivating => '正在啟用授權碼…';

  @override
  String get legacyAuthBannerTitle => '授權系統已更新';

  @override
  String get legacyAuthBannerBody => '請從伺服端重新產生新的授權碼才可正常使用伺服端能力（彈幕、片頭片尾、預覽圖）。';

  @override
  String get legacyAuthPromptTitle => '授權系統已更新';

  @override
  String get legacyAuthPromptBody =>
      '目前使用的舊版授權碼已受限：彈幕、片頭片尾辨識與預覽圖能力已關閉。請在伺服端管理頁產生新的授權碼，並在設定中替換，即可恢復全部能力。';

  @override
  String get legacyAuthPromptDismiss => '稍後處理';

  @override
  String get legacyAuthPromptGoSettings => '去設定';

  @override
  String get legacyAuthDeprecatingBannerTitle => '舊版授權方式即將停用';

  @override
  String get legacyAuthDeprecatingBannerBody =>
      '當前使用的舊版授權方式將在未來版本中停用。請盡快在服務端管理頁生成新的授權碼，並在設定中替換。';

  @override
  String get legacyAuthDeprecatingPromptTitle => '舊版授權方式即將停用';

  @override
  String get legacyAuthDeprecatingPromptBody =>
      '當前使用的舊版授權方式將在未來版本中停用。請盡快在服務端管理頁生成新的授權碼，並在設定中替換。';

  @override
  String get authCodeLegacyDisabled => '舊版授權方式已停用，請在服務端管理頁生成新的授權碼並在設定中替換。';

  @override
  String get settingsServerTest => '測試';

  @override
  String get settingsServerTesting => '測試中';

  @override
  String settingsServerTestSuccess(String version) {
    return '飛鯨伺服器連線成功，目前伺服器版本號：$version';
  }

  @override
  String settingsServerTestConnectFailed(String error) {
    return '飛鯨伺服器連線失敗：$error';
  }

  @override
  String get settingsServerUnreachable => '飛鯨伺服器無法存取';

  @override
  String settingsServerUpdateAvailable(String version) {
    return '發現新的伺服器版本「$version」，請到飛牛應用中心更新飛鯨影視伺服器，如發現應用中心沒有更新的版本，請耐心等待伺服器審核通過';
  }

  @override
  String settingsServerVersionProbeFailed(String error) {
    return '取得飛鯨伺服器版本失敗：$error';
  }

  @override
  String get settingsPrivacySslTitle => 'SSL 憑證信任清單';

  @override
  String get settingsPrivacySslCaption => '伺服器憑證驗證失敗時可加入信任，在此管理';

  @override
  String settingsPrivacySslTrustedCount(String count) {
    return '已信任 $count 張憑證';
  }

  @override
  String get settingsPrivacyManage => '管理';

  @override
  String get settingsPrivacyDescription => '管理憑證信任，瞭解裝置資訊的使用方式。';

  @override
  String get settingsPrivacyStatementCaption => '查看應用程式收集和使用硬體資訊的說明';

  @override
  String get settingsPrivacyStatement => '隱私聲明';

  @override
  String get settingsPrivacyStatementBody =>
      '為了改進軟體效能，我們會收集部分硬體資訊（如 CPU、GPU 型號等）作為參考依據。這些資訊僅用於最佳化軟體，不會涉及個人隱私。';

  @override
  String get settingsPrivacyGitHubProxy => 'GitHub 資源代理';

  @override
  String get settingsPrivacyGitHubProxyCaption => '僅用於安裝檔下載';

  @override
  String get settingsPrivacyProxyAddress => '代理位址';

  @override
  String get settingsAboutVersion => '目前版本';

  @override
  String get settingsAboutCheckUpdate => '檢查更新';

  @override
  String get settingsAboutChangelog => '更新日誌';

  @override
  String get settingsAboutChangelogCaption => '檢視各版本的更新內容';

  @override
  String get settingsAboutPrerelease => '接收預先發行版本更新';

  @override
  String get settingsAboutPrereleaseEarly => '搶先體驗';

  @override
  String get settingsAboutAutoDownload => '自動下載更新';

  @override
  String get settingsAboutAutoDownloadCaption => '發現更新後在背景下載並驗證安裝檔';

  @override
  String get settingsAboutOpen => '開啟';

  @override
  String get settingsAboutClose => '關閉';

  @override
  String get settingsAboutExportLogs => '匯出錯誤日誌';

  @override
  String get settingsAboutExportLogsCaption => '支援匯出近三天的錯誤日誌，方便開發者排查問題';

  @override
  String get settingsAboutExport => '匯出';

  @override
  String get settingsAboutExportError => '匯出錯誤';

  @override
  String get settingsAboutVersionLoading => '正在讀取版本資訊…';

  @override
  String get settingsAboutVersionUnavailable => '無法讀取版本資訊';

  @override
  String get commonLoading => '載入中';

  @override
  String get commonConfirm => '確定';

  @override
  String get commonCancel => '取消';

  @override
  String get commonGotIt => '我知道了';

  @override
  String get commonUserInfoLoadFailed => '載入使用者資訊失敗';

  @override
  String get commonUserInfoLoading => '正在載入使用者資訊…';

  @override
  String get shortcutsTitle => '快速鍵設定';

  @override
  String get shortcutsTabKeyboard => '快速鍵';

  @override
  String get shortcutsTabPlayback => '播放';

  @override
  String get shortcutsTabHelp => '說明';

  @override
  String get shortcutsRestoreDefaults => '還原預設';

  @override
  String get shortcutsSearch => '搜尋';

  @override
  String get shortcutsPrompt => '請在鍵盤按下快速鍵或組合鍵';

  @override
  String get sslTrustedTitle => 'SSL 憑證信任清單';

  @override
  String get sslTrustedEmpty => '尚無信任的憑證。當伺服器憑證驗證失敗時，可以在提示中選擇「信任此憑證」。';

  @override
  String sslTrustedAddedAt(String time) {
    return '新增時間：$time';
  }

  @override
  String get sslTrustedRemove => '移除';

  @override
  String get sslTrustedRemoveAll => '全部清除';

  @override
  String get sslTrustedRemoveTitle => '移除信任的憑證';

  @override
  String sslTrustedRemoveBody(String host) {
    return '移除後，再次存取「$host」時該憑證會重新驗證。';
  }

  @override
  String get sslTrustedClearTitle => '清除全部信任的憑證';

  @override
  String get sslTrustedClearBody => '清除後，所有伺服器的憑證都會重新驗證。';

  @override
  String get supportAuthorTitle => '支持作者';

  @override
  String get supportAuthorBody =>
      '您的支持就是我持續更新的動力，如果覺得這個軟體做的不錯的話，請給專案點一個 Star ⭐，也可以選擇給開發者的藍色大肥魚打米，讓她更加努力工作，謝謝！(^_−)☆';

  @override
  String get supportAuthorIssues =>
      '專案確實還有很多地方需要完善，如果遇到軟體問題或 Bug，歡迎提交 Issue 或 PR。';

  @override
  String get supportAuthorOpenRepo => '開啟 Github 儲存庫';

  @override
  String get supportAuthorLater => '稍後再說';

  @override
  String get supportAuthorDonated => '我已讚賞';

  @override
  String get donationThanks => '謝謝老闆';

  @override
  String get fontScaleSmall => '小';

  @override
  String get fontScaleMedium => '中';

  @override
  String get fontScaleLarge => '大';

  @override
  String get filterTitle => '篩選';

  @override
  String get filterReset => '重設';

  @override
  String get filterCollapse => '收合';

  @override
  String get filterOptionAll => '全部';

  @override
  String get filterOptionMovie => '電影';

  @override
  String get filterOptionTv => '電視劇';

  @override
  String get filterOptionWatched => '已觀看';

  @override
  String get filterOptionUnwatched => '未觀看';

  @override
  String get filterOptionMatched => '已匹配';

  @override
  String get filterOptionUnmatched => '未匹配';

  @override
  String get filterOptionNfoMatched => 'NFO 匹配';

  @override
  String get filterOptionOthers => '其他';

  @override
  String get filterOptionThisYear => '今年';

  @override
  String filterOptionDecade(String decade) {
    return '$decade 年代';
  }

  @override
  String get filterOptionDolbyVision => '杜比視界';

  @override
  String get filterOptionDolbySurround => '杜比環繞';

  @override
  String get filterOptionDolbyAtmos => '杜比全景聲';

  @override
  String get filterOptionStereo => '立體聲';

  @override
  String get filterRowMediaType => '影視類型';

  @override
  String get filterRowGenre => '類型';

  @override
  String get filterRowResolution => '解析度';

  @override
  String get filterRowColorRange => '視訊動態範圍';

  @override
  String get filterRowAudioType => '音訊規格';

  @override
  String get filterRowLocation => '國家和地區';

  @override
  String get filterRowDecade => '發行年份';

  @override
  String get filterRowRecognitionStatus => '匹配狀態';

  @override
  String get filterRowWatched => '是否已觀看';

  @override
  String get mediaInfoTitle => '檔案媒體資訊';

  @override
  String get mediaInfoEmpty => '暫無資料';

  @override
  String get mediaInfoSectionVideo => '視訊';

  @override
  String get mediaInfoSectionAudio => '音訊';

  @override
  String get mediaInfoSectionSubtitle => '字幕';

  @override
  String get mediaInfoFieldResolution => '解析度';

  @override
  String get mediaInfoFieldDynamicRange => '視訊動態範圍';

  @override
  String get mediaInfoFieldCodec => '編碼器';

  @override
  String get mediaInfoFieldProfile => '設定檔';

  @override
  String get mediaInfoFieldLevel => '等級';

  @override
  String get mediaInfoFieldFrameRate => '影格率';

  @override
  String get mediaInfoFieldBitRate => '位元率';

  @override
  String get mediaInfoFieldAspectRatio => '長寬比';

  @override
  String get mediaInfoFieldPixelFormat => '像素格式';

  @override
  String get mediaInfoFieldBitDepth => '位元深度';

  @override
  String get mediaInfoFieldColorSpace => '色彩空間';

  @override
  String get mediaInfoFieldColorPrimaries => '色彩原色';

  @override
  String get mediaInfoFieldColorTransfer => '色彩轉換';

  @override
  String get mediaInfoFieldReferenceFrames => '參考影格';

  @override
  String get mediaInfoFieldInterlaced => '交錯掃描';

  @override
  String get mediaInfoFieldLayout => '聲道配置';

  @override
  String get mediaInfoFieldChannels => '聲道';

  @override
  String get mediaInfoFieldSampleRate => '取樣率';

  @override
  String get mediaInfoFieldLanguage => '語言';

  @override
  String get mediaInfoFieldDefault => '預設';

  @override
  String get mediaInfoFieldForced => '強制';

  @override
  String get mediaInfoFieldExternal => '外部';

  @override
  String get mediaInfoYes => '是';

  @override
  String get mediaInfoNo => '否';

  @override
  String get subtitleUploadFileTypeName => '字幕檔案';

  @override
  String get subtitleUploadSelect => '選擇';

  @override
  String get subtitleUploadAdded => '新增字幕成功';

  @override
  String get subtitleUploadFailed => '新增字幕失敗，請重試';

  @override
  String subtitleUploadPartial(String count) {
    return '部分字幕新增成功，其中 $count 個失敗';
  }

  @override
  String subtitleUploadTooMany(String count) {
    return '最多選擇 $count 個檔案';
  }

  @override
  String get subtitleUploadMissingUser => '目前使用者資訊缺失，無法還原檔案選擇器狀態';

  @override
  String subtitleUploadPickerFailed(String error) {
    return '選擇字幕檔案失敗：$error';
  }

  @override
  String subtitleUploadFormatSuffix(String formats) {
    return '$formats 格式的檔案';
  }

  @override
  String get captionBack => '返回';

  @override
  String get captionRefresh => '重新整理';

  @override
  String get captionToggleNav => '切換導覽列';

  @override
  String get captionAlwaysOnTop => '視窗置頂';

  @override
  String get captionUnpin => '取消置頂';

  @override
  String get toastInfo => '資訊';

  @override
  String get toastSuccess => '成功';

  @override
  String get toastWarning => '警告';

  @override
  String get toastError => '錯誤';

  @override
  String get toastServerUrlRequired => '請填寫飛鯨伺服器 URL';

  @override
  String get toastServerAuthCodeRequired => '請填寫飛鯨伺服器授權碼';

  @override
  String get toastServerCredentialsRequired => '請填寫飛鯨伺服器 URL 和授權碼';

  @override
  String get sslPromptTitle => '憑證驗證失敗';

  @override
  String sslPromptBody(String host) {
    return '「$host」的憑證驗證未通過，可能是憑證過期、網域不符或自簽憑證。';
  }

  @override
  String sslPromptFingerprint(String fingerprint) {
    return '憑證指紋 SHA-256：$fingerprint';
  }

  @override
  String get sslPromptQuestion => '繼續存取將略過安全保護，是否繼續存取？';

  @override
  String get sslPromptTrustPersistent => '信任此憑證';

  @override
  String get sslPromptTrustOnce => '僅本次信任';

  @override
  String get sslPromptCancel => '取消存取';

  @override
  String get layoutTitle => '版面';

  @override
  String get layoutPosterWall => '海報牆';

  @override
  String get layoutVerticalPoster => '直幅海報';

  @override
  String get layoutBannerPoster => '橫幅海報';

  @override
  String get layoutList => '清單';

  @override
  String get castTitle => '演職人員';

  @override
  String get castRoleDirector => '導演';

  @override
  String get castRoleActor => '演員';

  @override
  String get castRoleWriter => '編劇';

  @override
  String get castRoleProducer => '製片人';

  @override
  String castCharacter(String role) {
    return '飾 $role';
  }

  @override
  String get sortTitle => '標題';

  @override
  String get sortAddedDate => '新增日期';

  @override
  String get sortReleaseYear => '發行年份';

  @override
  String get sortScore => '評分';

  @override
  String get sortAscending => '升冪';

  @override
  String get sortDescending => '降冪';

  @override
  String get nasSubtitleStorageLocation => '視訊所在位置';

  @override
  String get nasSubtitleSelectStorage => '請選擇儲存空間';

  @override
  String nasSubtitleTooMany(String count) {
    return '最多選擇 $count 個檔案';
  }

  @override
  String get loadFailedTitle => '載入失敗';

  @override
  String get loadFailedUnknown => '未知錯誤';

  @override
  String get loadFailedRetry => '重試';

  @override
  String get episodeViewCard => '切換為卡片檢視';

  @override
  String get episodeViewButton => '切換為序號檢視';

  @override
  String get nasBrowserEmpty => '空空如也';

  @override
  String get actionPlay => '播放';

  @override
  String get actionContinuePlay => '繼續播放';

  @override
  String get actionFavoriteAdd => '加入收藏';

  @override
  String get actionFavoriteRemove => '取消收藏';

  @override
  String get actionMarkWatched => '標記為已看';

  @override
  String get actionMarkUnwatched => '標記為未看';

  @override
  String get actionMore => '更多操作';

  @override
  String get actionMore2 => '更多';

  @override
  String get toastFavoriteAdded => '已收藏';

  @override
  String get toastFavoriteRemoved => '已取消收藏';

  @override
  String get toastMarkedUnwatched => '標記為未觀看';

  @override
  String get toastMarkedWatched => '標記為已觀看';

  @override
  String get toastOperationFailed => '操作失敗';

  @override
  String toastOperationFailedReason(String message) {
    return '操作失敗，$message';
  }

  @override
  String get mediaInfoNoOverview => '暫無介紹';

  @override
  String get mediaInfoNoInfo => '暫無信息';

  @override
  String get mediaInfoNoContent => '無內容';

  @override
  String get mediaInfoFileInfo => '檔案資訊';

  @override
  String get mediaInfoFileLocation => '檔案位置';

  @override
  String get mediaInfoFileSize => '檔案大小';

  @override
  String get mediaInfoCreatedDate => '建立日期';

  @override
  String get mediaInfoAddedDate => '新增日期';

  @override
  String get mediaInfoStreamSection => '影片/音訊資訊';

  @override
  String get linkLabel => '連結:  ';

  @override
  String get imdbLinkLabel => 'IMDB 連結';

  @override
  String defaultSuffix(String title) {
    return '$title - 預設';
  }

  @override
  String get actionViewAll => '查看全部';

  @override
  String get movieDetailNotFound => '找不到電影資訊';

  @override
  String get movieDetailDescriptionTitle => '電影簡介';

  @override
  String get movieDetailEpisodeDescriptionTitle => '劇集簡介';

  @override
  String get movieDetailSubtitleAddTitle => '新增字幕';

  @override
  String get movieDetailSubtitleAlreadyAdded => '該檔案已被新增為字幕';

  @override
  String get movieDetailSubtitleAddFailed => '新增字幕失敗';

  @override
  String movieDetailSubtitleRetry(String error) {
    return '請稍後重試：$error';
  }

  @override
  String get movieDetailSubtitleSearchMissingFile => '目前檔案資訊缺失，無法搜尋字幕';

  @override
  String get movieDetailSubtitleUploadMissingFile => '目前檔案資訊缺失，無法上傳字幕';

  @override
  String get movieDetailSubtitleDownloadSuccess => '下載成功';

  @override
  String movieDetailSubtitleDownloadFailed(String error) {
    return '下載字幕失敗: $error';
  }

  @override
  String get movieDetailSubtitleTaskCreated => '已建立字幕下載任務';

  @override
  String get movieDetailSubtitleTaskFailed => '建立字幕下載任務失敗，請重試';

  @override
  String get movieDetailSubtitleExternalSuffix => ' - 外掛';

  @override
  String get movieDetailSubtitleDeleteTitle => '刪除外掛字幕';

  @override
  String movieDetailSubtitleDeleteConfirm(String name) {
    return '確定要刪除 $name 外掛字幕嗎？';
  }

  @override
  String get movieDetailSubtitleDeleteSuccess => '刪除字幕成功';

  @override
  String movieDetailSubtitleDeleteFailed(String error) {
    return '刪除字幕失敗: $error';
  }

  @override
  String get movieDetailSubtitleNone => '無字幕';

  @override
  String movieDetailSubtitleLanguageLabel(String language) {
    return '$language字幕';
  }

  @override
  String get movieDetailAudioLabel => '音訊';

  @override
  String movieDetailAudioLanguageLabel(String language) {
    return '$language音訊';
  }

  @override
  String get movieDetailAudioStereo => '立體聲';

  @override
  String movieDetailRemaining(String time) {
    return '剩餘 $time';
  }

  @override
  String movieDetailSmartAnalysisStatus(String status) {
    return '智慧片頭/片尾偵測狀態：$status';
  }

  @override
  String get movieDetailDolbyVision => '杜比視界';

  @override
  String get movieDetailSubtitleLabel => '字幕';

  @override
  String get tvDetailNotFound => '找不到劇集資訊';

  @override
  String get tvDetailSeasonNotFound => '找不到分季資訊';

  @override
  String get tvDetailDescriptionTitle => '劇集簡介';

  @override
  String get tvDetailSmartAnalysis => '智慧分析片頭/片尾';

  @override
  String get tvDetailSeasonListTitle => '季列表';

  @override
  String tvDetailEpisodeNumber(String number) {
    return '第 $number 集';
  }

  @override
  String tvDetailSeasonNumber(String number) {
    return '第 $number 季';
  }

  @override
  String tvDetailSeasonEpisodeNumbers(String season, String episode) {
    return '第 $season 季 第 $episode 集';
  }

  @override
  String tvDetailEpisodeCount(String count) {
    return '共 $count 集';
  }

  @override
  String get tvDetailEpisodeSectionTitle => '選集';

  @override
  String get tvDetailSpecials => '特別篇';

  @override
  String get tvDetailUnknownSeason => '未知季';

  @override
  String tvDetailSeasonTitleSummary(String title, String count) {
    return '《$title》共 $count 季';
  }

  @override
  String get tvDetailEpisodeNoneOverview => '暫無劇集簡介';

  @override
  String tvDetailEpisodeRuntime(String minutes) {
    return '$minutes 分鐘';
  }

  @override
  String get tvDetailRuntimeUnknown => '時長未知';

  @override
  String tvDetailScore(String score) {
    return '$score 分';
  }

  @override
  String get tvDetailPlayEpisode => '播放本集';

  @override
  String tvDetailSmartAnalysisStatus(String status) {
    return '智慧分析：$status';
  }

  @override
  String get tvDetailAnalysisFetching => '取得中';

  @override
  String get tvDetailAnalysisNotDetected => '未偵測';

  @override
  String get tvDetailAnalysisFailed => '取得失敗';

  @override
  String get tvDetailAnalysisPreparing => '準備中';

  @override
  String get tvDetailAnalysisPending => '等待中';

  @override
  String get tvDetailAnalysisInProgress => '分析中';

  @override
  String get tvDetailAnalysisPartialSuccess => '部分成功';

  @override
  String get tvDetailAnalysisCompleted => '已完成';

  @override
  String get tvDetailAnalysisStatusFailed => '失敗';

  @override
  String get mediaTypeMovie => '電影';

  @override
  String get mediaTypeTv => '電視節目';

  @override
  String get mediaTypeDirectory => '目錄';

  @override
  String get mediaTypeOther => '其他';

  @override
  String get mediaTypeLive => '電視直播';

  @override
  String get mediaTypeEpisode => '劇集';

  @override
  String get mediaTypeSeason => '季';

  @override
  String mediaSeasonCount(String count) {
    return '共 $count 季';
  }

  @override
  String mediaSeasonNumber(String number) {
    return '第 $number 季';
  }

  @override
  String mediaEpisodeCount(String count) {
    return '共 $count 集';
  }

  @override
  String mediaEpisodeDetail(String season, String episode) {
    return '第 $season 季 · 第 $episode 集';
  }

  @override
  String get cloudStorageBaiduPan => '百度網盤';

  @override
  String get cloudStorageAliyunDrive => '阿里雲盤';

  @override
  String get cloudStorage115 => '115 生活';

  @override
  String get cloudStorageQuark => '夸克網盤';

  @override
  String get cloudStorage123 => '123 雲盤';

  @override
  String get loginRememberPassword => '記住密碼';

  @override
  String get loginWebViewInjectedPlaceholder => '登入頁面';

  @override
  String get updateCurrentVersionLabel => '目前安裝版本';

  @override
  String get updateManualDownloadOpenFailed => '無法開啟手動下載頁面，請稍後重試。';

  @override
  String get updateOpenLinkFailed => '無法開啟連結，請稍後重試。';

  @override
  String updateBadgeSemanticLabel(String version) {
    return '發現新版本 $version，開啟更新詳情';
  }

  @override
  String get updateDialogTitleChecking => '檢查更新';

  @override
  String get updateDialogTitleAvailable => '發現新版本';

  @override
  String get updateDialogTitleDownloading => '正在下載更新';

  @override
  String get updateDialogTitleDownloaded => '下載完成';

  @override
  String get updateDialogTitleVerifying => '正在校驗更新';

  @override
  String get updateDialogTitleReadyToInstall => '更新已準備就緒';

  @override
  String get updateDialogTitleInstalling => '正在啟動安裝';

  @override
  String get updateDialogTitleCheckFailed => '檢查更新失敗';

  @override
  String get updateDialogTitleDownloadFailed => '下載更新失敗';

  @override
  String get updateDialogTitleVerificationFailed => '更新包校驗失敗';

  @override
  String get updateDialogTitleInstallFailed => '啟動安裝失敗';

  @override
  String get updateDialogTitleAutomaticDownloadExhausted => '自動下載未完成';

  @override
  String get updateDialogTitleNone => '應用程式更新';

  @override
  String get updateActionCheckInBackground => '背景下載';

  @override
  String get updateActionSkipVersion => '略過此版本';

  @override
  String get updateActionLater => '稍後再說';

  @override
  String get updateActionDownload => '下載更新';

  @override
  String get updateActionDownloadInBackground => '背景下載';

  @override
  String get updateActionCancelDownload => '取消下載';

  @override
  String get updateActionInstallLater => '稍後安裝';

  @override
  String get updateActionQuitAndInstall => '結束並安裝';

  @override
  String get updateActionRunInBackground => '背景執行';

  @override
  String get updateActionRetryDownload => '重新下載';

  @override
  String get updateActionRetryInstall => '重試安裝';

  @override
  String get updateActionManualDownload => '手動下載';

  @override
  String get updateActionClose => '關閉';

  @override
  String get updateStatusCheckingMessage => '正在從 GitHub Releases 取得更新資訊…';

  @override
  String get updateStatusUpToDate => '目前已是最新版本。';

  @override
  String get updateStatusDownloadedMessage => '更新包已下載完成，可以稍後安裝或立即結束並安裝。';

  @override
  String get updateStatusReadyMessage => '已找到可用的已下載更新包。';

  @override
  String get updateStatusVerifyingMessage => '正在安全校驗更新包，請稍候…';

  @override
  String get updateStatusInstallingMessage => '正在啟動系統安裝程式，請勿重複操作。';

  @override
  String get updateStatusIdleMessage => '尚未執行更新檢查。';

  @override
  String updateVersionLine(String version, String current) {
    return '版本 $version（目前 $current）';
  }

  @override
  String updatePackageSize(String size) {
    return '安裝包大小 $size';
  }

  @override
  String get updateReleaseNotesHeader => '更新內容';

  @override
  String get updateDownloadingPackage => '正在下載更新包';

  @override
  String updateDownloadedSize(String size) {
    return '已下載 $size';
  }

  @override
  String updateDownloadProgress(String received, String total) {
    return '$received / $total';
  }

  @override
  String get updateErrorRateLimited => 'GitHub API 存取頻率超限，通常稍後會自動恢復，請稍後再試。';

  @override
  String get updateErrorVerificationFailed => '更新包未通過安全校驗，請重新下載。';

  @override
  String get updateErrorCheckFailed => '暫時無法取得更新資訊，請檢查網路後重試。';

  @override
  String get updateErrorDownloadFailed => '更新包下載未完成，請稍後重試。';

  @override
  String get updateErrorInstallFailed => '無法啟動系統安裝程式，請稍後重試。';

  @override
  String get updateErrorAutomaticDownloadExhausted =>
      '自動下載多次未完成，你可以稍後重試或前往發佈頁手動下載。';

  @override
  String get updateErrorGeneric => '更新操作未完成，請稍後重試。';

  @override
  String get updateMarkdownEmpty => '本次更新未提供更新說明';

  @override
  String get updateMarkdownRemoteImageAlt => '遠端圖片';

  @override
  String updateMarkdownRemoteImageBlocked(String alt) {
    return '遠端圖片已封鎖：$alt';
  }

  @override
  String get updateMarkdownTruncatedSuffix => '\n\n更新說明過長，已截斷顯示。';

  @override
  String get loginHostOrFnIdPlaceholder => '請輸入 IP:Port、網域或 FN ID';

  @override
  String get loginHostValidationMessage => '請輸入正確的 IP、網域或 FN ID';

  @override
  String get loginHostRequiredMessage => '請輸入 IP、網域或 FN ID';

  @override
  String get loginUsernameRequiredMessage => '請輸入使用者名稱';

  @override
  String get loginPasswordRequiredMessage => '請輸入密碼';

  @override
  String get loginWebViewInitFailed => '瀏覽器元件初始化失敗，請稍後重試。';

  @override
  String get loginHostPlaceholder => '請輸入 IP、網域或 FN ID';

  @override
  String get loginPortPlaceholder => '連接埠';

  @override
  String get loginUsernameLabel => '使用者名稱';

  @override
  String get loginPasswordLabel => '密碼';

  @override
  String get loginUseNasLogin => '使用 NAS 登入';

  @override
  String get loginHttpsSecureAccess => 'HTTPS 安全存取';

  @override
  String get loginNext => '下一步';

  @override
  String get loginSignIn => '登入';

  @override
  String get loginVerifyingServer => '正在驗證伺服器...';

  @override
  String get loginInvalidCredentials => '使用者名稱或密碼錯誤';

  @override
  String loginServerHttpError(String status) {
    return '伺服器傳回錯誤（HTTP $status），請檢查服務狀態。';
  }

  @override
  String get loginSslCertificateFailed => 'SSL 憑證驗證失敗，請檢查 HTTPS 設定或伺服器憑證。';

  @override
  String get loginConnectionTimeout => '連線伺服器逾時，請確認伺服器位址或網路狀態。';

  @override
  String get loginConnectionFailed => '無法連線到伺服器，請檢查位址、連接埠或網路。';

  @override
  String get loginRequestCancelled => '登入要求已取消。';

  @override
  String get loginFailedCheckServer => '登入失敗，請檢查伺服器位址或稍後再試。';

  @override
  String get loginFailedCheckNetwork => '登入失敗，請檢查網路或伺服器設定。';

  @override
  String get loginFailedTokenEmpty => '登入失敗：Token 為空';

  @override
  String loginFailedWithError(String error) {
    return '登入失敗：$error';
  }

  @override
  String get loginAuthFailed => '認證失敗';

  @override
  String get loginAccessCodeInvalid => '存取碼錯誤';

  @override
  String get loginAccessCodeTitle => '請輸入存取碼';

  @override
  String get loginAccessCodeHint => '此伺服器啟用了存取碼，請輸入後繼續。';

  @override
  String get loginFnIdEmpty => 'FN ID 不能為空';

  @override
  String get loginHistoryTitle => '登入歷史';

  @override
  String get loginHistoryEmpty => '尚無歷史記錄';

  @override
  String get homeRetryLoad => '載入失敗，點擊重試';

  @override
  String get homeTitle => '首頁';

  @override
  String get homeContinueWatching => '繼續觀看';

  @override
  String get homeMediaLibrary => '媒體庫';

  @override
  String get homeContinueRemoved => '已從「繼續觀看」中移除';

  @override
  String get homeContinueRemoveFailed => '移除失敗';

  @override
  String homeContinueRemoveError(String error) {
    return '移除失敗：$error';
  }

  @override
  String homeDeleteDialogTitle(String title) {
    return '刪除 《$title》';
  }

  @override
  String get homeDeleteDialogBody =>
      '從媒體庫移除後，所選影片檔案將不再被掃描加入目前媒體庫中。請確認是否同時刪除關聯的影片檔案。';

  @override
  String get homeDeleteRemoveAndDeleteFile => '移除並刪除檔案';

  @override
  String get homeDeleteRemoveOnly => '僅移除';

  @override
  String get homeDeleted => '已刪除';

  @override
  String get homeDeleteFailed => '刪除失敗';

  @override
  String homeDeleteFailedWithError(String error) {
    return '刪除失敗：$error';
  }

  @override
  String get homeFavoriteRemoved => '已取消收藏';

  @override
  String get homeFavorited => '已收藏';

  @override
  String get homeMarkedUnwatched => '標記為未觀看';

  @override
  String get homeMarkedWatched => '標記為已觀看';

  @override
  String get homeActionFailed => '操作失敗';

  @override
  String homeActionFailedWithError(String error) {
    return '操作失敗，$error';
  }

  @override
  String get homeMenuRemoveFromContinue => '從「繼續觀看」中移除';

  @override
  String get homeMenuResume => '繼續播放';

  @override
  String get homeMenuRestart => '從頭開始播放';

  @override
  String get homeMenuDeleteVideo => '刪除影片';

  @override
  String get searchPlaceholder => '搜尋片名、演員';

  @override
  String get searchTabAll => '全部';

  @override
  String get searchTabMovie => '電影';

  @override
  String get searchTabTv => '電視劇';

  @override
  String get searchTabLiveChannel => '電視直播';

  @override
  String get searchTabPerson => '人物';

  @override
  String get searchTabOther => '其他';

  @override
  String get searchNoResults => '搜尋沒有結果';

  @override
  String get searchEnterKeyword => '輸入關鍵字搜尋';

  @override
  String searchWorkCount(String count) {
    return '$count 個作品';
  }

  @override
  String get searchScoreSuffix => '分';

  @override
  String searchEpisodeCount(String count) {
    return '共 $count 集';
  }

  @override
  String get personNoData => '無資料';

  @override
  String get personSectionActor => '作為演員';

  @override
  String get personSectionDirector => '作為導演';

  @override
  String get personSectionWriter => '作為編劇';

  @override
  String get personSectionProducer => '作為製片人';

  @override
  String get personMore => '更多';

  @override
  String get personBiographyTitle => '演員簡介';

  @override
  String get commonDelete => '刪除';

  @override
  String get forgotPasswordTitle => '忘記密碼？';

  @override
  String get storageExternal => '外接儲存';

  @override
  String get storageRemoteMount => '遠端掛載';

  @override
  String storageVolumeName(String number) {
    return '儲存空間 $number';
  }

  @override
  String durationHoursMinutes(String hours, String minutes) {
    return '$hours 小時 $minutes 分鐘';
  }

  @override
  String durationHours(String hours) {
    return '$hours 小時';
  }

  @override
  String durationMinutesSeconds(String minutes, String seconds) {
    return '$minutes 分鐘 $seconds 秒';
  }

  @override
  String durationMinutes(String minutes) {
    return '$minutes 分鐘';
  }

  @override
  String get durationZeroMinutes => '0 分鐘';

  @override
  String authDirUserFiles(String username) {
    return '$username 的檔案';
  }

  @override
  String authDirUnknownUser(String uid) {
    return '使用者 $uid';
  }

  @override
  String get authDirNone => '無';

  @override
  String get authDirUnknown => '未知';

  @override
  String get mediaStreamAudio => '音訊';

  @override
  String get mediaStreamVideo => '視訊';

  @override
  String get mediaStreamSubtitle => '字幕';

  @override
  String get forgotPasswordBody =>
      '1. 如果您是 NAS 使用者，請嘗試以 NAS 帳號登入；\n2. 請聯絡管理員修改密碼。';

  @override
  String tvDetailEpisodeNumberTitle(String number, String title) {
    return '第 $number 集 $title';
  }

  @override
  String get movieDetailSubtitleDefaultSuffix => ' - 預設';

  @override
  String get timeJustNow => '剛剛';

  @override
  String timeMinutesAgo(String count) {
    return '$count 分鐘前';
  }

  @override
  String timeHoursAgo(String count) {
    return '$count 小時前';
  }

  @override
  String timeDaysAgo(String count) {
    return '$count 天前';
  }

  @override
  String timeWeeksAgo(String count) {
    return '$count 週前';
  }

  @override
  String timeMonthsAgo(String count) {
    return '$count 個月前';
  }

  @override
  String timeYearsAgo(String count) {
    return '$count 年前';
  }

  @override
  String get updateNotesEmpty => '暫無更新說明。';

  @override
  String updateNotesTruncated(String url) {
    return '\n\n> 更新說明已截斷。請前往 [Release 頁面]($url) 查看完整內容。';
  }

  @override
  String get navCategories => '分類';

  @override
  String get navFavorites => '收藏';

  @override
  String get navNoMediaLibrary => '暫無媒體庫';

  @override
  String get folderFallbackName => '資料夾';

  @override
  String get folderRescrap => '重新識別';

  @override
  String get folderRescrapStarted => '已發起重新識別';

  @override
  String get folderRescrapFailed => '重新識別失敗';

  @override
  String folderRescrapFailedWithError(String error) {
    return '重新識別失敗：$error';
  }

  @override
  String get metadataRequired => '請輸入標題';

  @override
  String get metadataDecimal => '評分只能保留 1 位小數';

  @override
  String get metadataRange => '評分必須在 0.1 到 10 之間';

  @override
  String get metadataCreateGenre => '新增類型：';

  @override
  String get metadataClear => '清除';

  @override
  String get metadataFutureDate => '日期不能晚於今天';

  @override
  String get metadataEdit => '編輯中繼資料';

  @override
  String get metadataLock => '鎖定全部資料';

  @override
  String get metadataTitle => '標題';

  @override
  String get metadataOverview => '簡介';

  @override
  String get metadataRating => '評分';

  @override
  String get metadataAir => '上映日期';

  @override
  String get metadataFirst => '首次播出日期';

  @override
  String get metadataLast => '最後播出日期';

  @override
  String get metadataCountry => '國家/地區';

  @override
  String get metadataClassification => '分級';

  @override
  String get metadataCast => '演職人員';

  @override
  String get metadataSaved => '儲存成功';

  @override
  String get metadataInvalid => '請輸入標題，評分留空或填寫 0.1 至 10，最多一位小數。';

  @override
  String get metadataInvalidDate => '請檢查日期格式和先後順序。';

  @override
  String get metadataRefresh => '確認重新整理';

  @override
  String get metadataMethod => '請選擇重新整理方式：';

  @override
  String get metadataReplace => '取代所有中繼資料';

  @override
  String get metadataMissing => '僅補充缺少的中繼資料';

  @override
  String get metadataStarted => '正在重新整理中繼資料，請稍後重新整理頁面';

  @override
  String get metadataDescription =>
      '此操作將更新所選影片的中繼資料，包括媒體資訊、海報等圖像、字幕。同一項內容在 10 分鐘內只會重新整理一次。';

  @override
  String get personMetadataDescription =>
      '此操作將更新所選人物的中繼資料，包括人物資訊、海報等圖像。同一項內容在 10 分鐘內只會重新整理一次。';

  @override
  String get metadataProfile => '頭像';

  @override
  String get metadataPersonName => '姓名';

  @override
  String get metadataPersonNameRequired => '不能為空';

  @override
  String get metadataPersonNamePlaceholder => '請輸入姓名';

  @override
  String get personFavoriteToastAdded => '收藏';

  @override
  String get personFavoriteToastRemoved => '取消收藏';

  @override
  String get folderRefreshMetadata => '重新整理中繼資料';

  @override
  String get folderRefreshMetadataStarted => '已發起重新整理中繼資料';

  @override
  String get folderRefreshMetadataFailed => '重新整理中繼資料失敗';

  @override
  String folderRefreshMetadataFailedWithError(String error) {
    return '重新整理中繼資料失敗：$error';
  }

  @override
  String get folderThisFolder => '該資料夾';

  @override
  String get folderDeleteConfirmTitle => '刪除';

  @override
  String folderDeleteConfirmBody(String title) {
    return '確定要從媒體庫刪除「$title」嗎？\n僅移除媒體庫項目，不會刪除磁碟上的檔案。';
  }

  @override
  String folderDeleteFailedWithError(String error) {
    return '刪除失敗：$error';
  }

  @override
  String folderItemCount(String count) {
    return '共 $count 項';
  }

  @override
  String get favoritesTabSingleEpisode => '單集';

  @override
  String get serverUpdateGetVersionFailed => '取得伺服器版本失敗';

  @override
  String get serverUpdateCheckFailed => '檢查伺服器更新異常';

  @override
  String serverUpdateCheckFailedWithError(String error) {
    return '檢查伺服器更新異常: $error';
  }

  @override
  String get serverUpdatePackageNotFound => '找不到伺服器更新套件';

  @override
  String get serverUpdateAssetMissing => '伺服器更新套件資產缺失';

  @override
  String get serverUpdateStarting => '開始伺服器更新...';

  @override
  String get serverUpdateFailed => '伺服器更新失敗';

  @override
  String serverUpdateFailedWithError(String error) {
    return '伺服器更新失敗: $error';
  }

  @override
  String get serverUpdateWaitingRestart => '等待伺服器重新啟動...';

  @override
  String serverUpdateSucceeded(String version) {
    return '伺服器已更新至 $version';
  }

  @override
  String get serverUpdateTimeout => '伺服器更新逾時，請檢查伺服器日誌';

  @override
  String get connectionTestInvalidUrl => 'FlyNarwhal 伺服器位址無效';

  @override
  String get connectionTestNoVersion => 'FlyNarwhal 伺服器未回傳版本號';

  @override
  String get smartAnalysisQueued => '已加入分析佇列';

  @override
  String get smartAnalysisSubmitted => '分析請求已提交';

  @override
  String smartAnalysisFailedSeasons(String seasons) {
    return '失敗劇季：$seasons';
  }

  @override
  String get smartAnalysisSubmitFailed => '分析請求提交失敗';

  @override
  String get shortcutFocusSearch => '聚焦搜尋輸入框';

  @override
  String get shortcutTogglePlayPause => '播放／暫停';

  @override
  String get shortcutMute => '靜音／取消靜音';

  @override
  String get shortcutSeekBackward => '倒轉 10 秒';

  @override
  String get shortcutSeekForward => '快轉 10 秒';

  @override
  String get shortcutVolumeUp => '提高音量';

  @override
  String get shortcutVolumeDown => '降低音量';

  @override
  String get shortcutToggleFullscreen => '切換全螢幕';

  @override
  String get shortcutExitFullscreen => '結束全螢幕';

  @override
  String get shortcutSearchNext => '下一個搜尋項目';

  @override
  String get shortcutSearchPrev => '上一個搜尋項目';

  @override
  String get shortcutSearchSelect => '選取搜尋項目';

  @override
  String get shortcutSearchSwitchTab => '切換搜尋分類';

  @override
  String get shortcutSearchExit => '結束搜尋';

  @override
  String get playerSubtitleExternalSuffix => ' - 外掛';

  @override
  String get playerSubtitleDefaultSuffix => ' - 預設';

  @override
  String playerVolumeLabel(String value) {
    return '目前音量：$value%';
  }

  @override
  String playerVolumeUnmuteLabel(String value) {
    return '解除靜音：$value%';
  }

  @override
  String get playerVolumeMute => '靜音';

  @override
  String get playerSeekRewindTo => '倒轉至';

  @override
  String get playerSeekForwardTo => '快進至';

  @override
  String playerSeekTimeToast(String label, String time) {
    return '$label：$time';
  }

  @override
  String get playerForceH264Disabled => '目前影片為 H.264';

  @override
  String get playerForceSdrDisabled => '目前影片為 SDR';

  @override
  String get playerCloudModeDirect => '網盤直連播放';

  @override
  String get playerCloudModeNasProxy => 'NAS 代理播放';

  @override
  String playerCloudModeSwitchedToast(String label) {
    return '播放方式切換至 $label';
  }

  @override
  String get playerCloudProxyFailedFallbackDirect => 'NAS 代理播放失敗，正在切換為網盤直連播放';

  @override
  String get playerInfoMissingSearchSubtitle => '目前檔案資訊缺失，無法搜尋字幕';

  @override
  String get playerInfoMissingAddNasSubtitle => '目前檔案資訊缺失，無法新增 NAS 字幕';

  @override
  String get playerInfoMissingUploadSubtitle => '目前檔案資訊缺失，無法上傳字幕';

  @override
  String get playerSubtitleDeleteTitle => '刪除外掛字幕';

  @override
  String playerSubtitleDeleteConfirm(String displayName) {
    return '確定要刪除 $displayName 外掛字幕嗎？';
  }

  @override
  String get playerSubtitleDeleteSuccess => '刪除字幕成功';

  @override
  String playerSubtitleDeleteFailed(String error) {
    return '刪除字幕失敗: $error';
  }

  @override
  String get playerSubtitleAddNasTitle => '新增 NAS 字幕檔案';

  @override
  String get playerSubtitleAddNasSuccess => 'NAS 字幕新增成功';

  @override
  String get playerSubtitleAlreadyMarked => '該檔案已被新增為字幕';

  @override
  String playerSubtitleAddNasFailed(String error) {
    return '新增 NAS 字幕失敗: $error';
  }

  @override
  String get playerSubtitleDownloadSuccess => '下載成功';

  @override
  String playerSubtitleDownloadFailed(String error) {
    return '下載字幕失敗: $error';
  }

  @override
  String get playerSubtitleTaskCreated => '已建立字幕下載任務';

  @override
  String get playerSubtitleTaskFailed => '建立字幕下載任務失敗，請重試';

  @override
  String playerSubtitleSwitchFailed(String error) {
    return '切換字幕失敗: $error';
  }

  @override
  String playerSwitchOriginalQualityFailed(String error) {
    return '切換原畫失敗: $error';
  }

  @override
  String playerLoadFailed(String error) {
    return '載入失敗: $error';
  }

  @override
  String playerToggleFullscreenFailed(String error) {
    return '切換全螢幕失敗: $error';
  }

  @override
  String playerSwitchPlaybackSettingsFailed(String error) {
    return '切換播放設定失敗: $error';
  }

  @override
  String get playerNotReady => '播放器尚未準備完成';

  @override
  String playerEnterPipFailed(String error) {
    return '進入子母畫面失敗: $error';
  }

  @override
  String playerExitPipFailed(String error) {
    return '結束子母畫面失敗: $error';
  }

  @override
  String playerSwitchQualityFailed(String error) {
    return '切換畫質失敗: $error';
  }

  @override
  String playerSwitchPlayModeFailed(String error) {
    return '切換播放方式失敗: $error';
  }

  @override
  String playerSwitchAudioFailed(String error) {
    return '切換音訊失敗: $error';
  }

  @override
  String playerSubtitleSwitchingTo(String language) {
    return '字幕正在切換至：$language';
  }

  @override
  String playerSubtitleSwitchingToFormat(String language, String format) {
    return '字幕正在切換至：$language $format';
  }

  @override
  String get playerClose => '關閉';

  @override
  String get playerBack => '返回';

  @override
  String get playerRewindTenSeconds => '倒轉 10 秒';

  @override
  String get playerForwardTenSeconds => '快進 10 秒';

  @override
  String get playerPlayPause => '播放/暫停';

  @override
  String get playerPip => '子母畫面';

  @override
  String get playerExitPip => '結束子母畫面';

  @override
  String get playerDanmakuClose => '關閉彈幕';

  @override
  String get playerDanmakuOpen => '開啟彈幕';

  @override
  String get playerPlaybackDetailsTooltip => '播放詳細資訊';

  @override
  String get playerSkipConfigSaved => '設定成功';

  @override
  String playerSkipConfigSaveFailed(String error) {
    return '設定失敗: $error';
  }

  @override
  String get playerDanmakuRequestFailed => '請求彈幕介面失敗，請檢查飛鯨服務端設定';

  @override
  String get playerSmartSkipRequestFailed => '請求智慧片頭片尾介面失敗，請檢查飛鯨服務端設定';

  @override
  String playerFeatureComingSoon(String feature) {
    return '$feature 暫未接入';
  }

  @override
  String get playerPlayErrorRetrySwitch => '播放出錯,請嘗試切換線路';

  @override
  String get playerNoPlayableLine => '該頻道沒有可用的播放線路';

  @override
  String get playerLoadFailedBackRetry => '載入失敗,請返回重試';

  @override
  String get playerPlayFailedSwitchLine => '播放失敗,請嘗試切換線路';

  @override
  String get playerLive => '直播中';

  @override
  String get playerPause => '暫停';

  @override
  String get playerPlay => '播放';

  @override
  String get playerDanmakuSettingsTooltip => '彈幕設定';

  @override
  String get playerDanmakuSettingsTitle => '彈幕設定';

  @override
  String get playerDanmakuAdvancedSettings => '進階設定';

  @override
  String playerDanmakuDisplayArea(String value) {
    return '顯示區域 $value%';
  }

  @override
  String playerDanmakuOpacity(String value) {
    return '不透明度 $value%';
  }

  @override
  String playerDanmakuFontSize(String value) {
    return '字號 $value%';
  }

  @override
  String playerDanmakuSpeed(String value) {
    return '速度 $value';
  }

  @override
  String get playerDanmakuSpeedVerySlow => '極慢';

  @override
  String get playerDanmakuSpeedSlow => '較慢';

  @override
  String get playerDanmakuSpeedNormal => '適中';

  @override
  String get playerDanmakuSpeedFast => '較快';

  @override
  String get playerDanmakuSpeedVeryFast => '極快';

  @override
  String get playerDanmakuSyncPlaybackSpeed => '彈幕速度同步播放倍速';

  @override
  String get playerDanmakuShowDebugInfo => '顯示彈幕除錯資訊';

  @override
  String get playerStrmDirectPlaying => '正在直連播放 STRM 檔案';

  @override
  String get playerCloudModeDirectDescription => '速度較快、省流';

  @override
  String get playerCloudModeNasProxyDescription => '色調或音訊異常時可嘗試切換';

  @override
  String get playerCloudPlayRecommend => '推薦';

  @override
  String get playerCloudPlayingNotice => '正在播放網盤上的檔案，播放速度和畫質取決於網盤方規則。';

  @override
  String get playerCloudSwitchNotice => '如遇播放異常，可嘗試切換播放方式。';

  @override
  String get playerPlayModeLabel => '播放方式';

  @override
  String get playerCloudFallbackName => '網盤';

  @override
  String get playerCloudPlayErrorTitle => '抱歉，播放出錯了';

  @override
  String get playerCloudSwitchQuality => '播放其他畫質';

  @override
  String get playerCloudSwitchToProxy => '切換 NAS 代理播放';

  @override
  String get playerStrmPlaybackErrorHint =>
      'STRM 直連播放異常，可能原因：網盤掛載連線中斷、觸發網盤風控、網盤限制非會員操作、瀏覽器不支援該檔案類型。';

  @override
  String get playerChannelLineFallback => '線路';

  @override
  String get playerSubtitleAddDialogTitle => '新增字幕';

  @override
  String get playerSubtitleSearchSortHint => '按相關度排序：';

  @override
  String get playerSubtitleSearchNoResults => '未搜尋到相關字幕';

  @override
  String playerSubtitleSearchDownloadCount(String count) {
    return '下載量 $count';
  }

  @override
  String get playerSubtitleSearchDownloading => '下載中';

  @override
  String get playerSubtitleSearchDownloadDone => '下載完成';

  @override
  String get playerSubtitleSearchDownload => '下載字幕';

  @override
  String get playerSubtitleDownloadSimilarForEpisodes => '為其他集下載相似字幕';

  @override
  String get playerSubtitleLanguageSimplifiedChinese => '簡體中文';

  @override
  String get playerSubtitleLanguageEnglish => '英文';

  @override
  String get playerSubtitleAdjust => '調整字幕';

  @override
  String get playerSubtitleReset => '重設';

  @override
  String get playerSubtitleOffset => '偏移';

  @override
  String get playerSubtitleOffsetMin => '-5秒';

  @override
  String get playerSubtitleOffsetMax => '+5秒';

  @override
  String get playerSubtitleSecondsSuffix => '秒';

  @override
  String get playerSubtitlePosition => '位置';

  @override
  String get playerSubtitlePositionBottom => '底部';

  @override
  String get playerSubtitlePositionTop => '頂部';

  @override
  String get playerSubtitlePositionLockedHint => '當前字幕為彈幕/特效字幕（含定位標籤），位置調整不可用';

  @override
  String get playerSubtitleFontSize => '字號';

  @override
  String get playerSubtitleFontSizeMin => '最小';

  @override
  String get playerSubtitleFontSizeMax => '最大';

  @override
  String get playerSubtitlePanelTitle => '字幕';

  @override
  String get playerSubtitleAdjustButton => '調整';

  @override
  String get playerSubtitleAddButton => '新增';

  @override
  String get playerSubtitleOff => '關閉';

  @override
  String get playerSubtitleSearchMenu => '搜尋字幕';

  @override
  String get playerSubtitleAddNasFile => '新增 NAS 字幕檔案';

  @override
  String get playerSubtitleAddLocalFile => '新增電腦字幕檔案';

  @override
  String get playerSubtitleDirectLinkMissingTitle => '直連播放缺失內建字幕';

  @override
  String get playerSubtitleDirectLinkMissingContent =>
      '由於網盤方的限制，直連轉碼播放時可能無法取得內建字幕列表。如需切換內建字幕，請切換播放方式為「NAS 代理播放」。';

  @override
  String get playerDetailSeparator => '：';

  @override
  String get playerPlayType => '播放類型';

  @override
  String get playerPlayTypeStrmDirect => 'STRM 直連播放';

  @override
  String get playerPlayTypeTranscode => '轉碼播放';

  @override
  String get playerPlayTypeDirect => '直接播放';

  @override
  String get playerTranscodeReason => '轉碼原因';

  @override
  String get playerTranscodeReasonSeparator => '；';

  @override
  String get playerPlaybackInfo => '播放資訊';

  @override
  String get playerMediaSourceInfo => '媒體源資訊';

  @override
  String get playerContainerFormat => '封裝容器';

  @override
  String get playerBufferDuration => '緩衝時長';

  @override
  String get playerAudioCodec => '音訊編碼';

  @override
  String get playerGpuEnabled => '啟用 GPU';

  @override
  String get playerDecodeMethod => '解碼方式';

  @override
  String get playerEncodeMethod => '編碼方式';

  @override
  String get playerTranscodeFrameRate => '轉碼幀率';

  @override
  String get playerDroppedFrames => '丟幀';

  @override
  String get playerCorruptedFrames => '壞幀';

  @override
  String get playerCodec => '編碼';

  @override
  String get playerDynamicRange => '動態範圍';

  @override
  String get playerFullscreenEnter => '進入全螢幕';

  @override
  String get playerFullscreenExit => '退出全螢幕';

  @override
  String get playerNextVideo => '下一個影片';

  @override
  String playerEpisodeNumber(String number) {
    return '第 $number 集';
  }

  @override
  String get playerReplay => '重播';

  @override
  String get playerUndo => '復原';

  @override
  String get playerSkipIntroAutoSkipped => '已自動跳過片頭';

  @override
  String playerSkipOutroInSeconds(int seconds) {
    return '$seconds 秒後跳過片尾';
  }

  @override
  String playerSkipOutroNextEpisodeInSeconds(int seconds) {
    return '$seconds 秒後播放下一集';
  }

  @override
  String playerSkipOutroEndInSeconds(int seconds) {
    return '$seconds 秒後結束播放';
  }

  @override
  String get playerUnknown => '未知';

  @override
  String playerAudioDefaultSuffix(String language) {
    return '$language - 預設';
  }

  @override
  String get playerSettingsWindowAspectRatioFollowVideo => '跟隨影片比例';

  @override
  String get playerSettingsWindowAspectRatioFree => '自由';

  @override
  String get playerSettingsAspectRatioDefault => '預設';

  @override
  String get playerSettingsAdvanced => '進階';

  @override
  String get playerSettingsAutoNext => '自動連播';

  @override
  String get playerSettingsSkipIntroOutro => '跳過片頭/片尾';

  @override
  String get playerSettingsWindowRatio => '視窗比例';

  @override
  String get playerSettingsAspectRatio => '畫面比例';

  @override
  String get playerSettingsClientDecodeMode => '客戶端解碼模式';

  @override
  String get playerSettingsAudio => '音訊';

  @override
  String get playerSettingsAudioPassthrough => '音訊直通';

  @override
  String get playerSettingsAudioPassthroughTitle => '音訊直通';

  @override
  String get playerSettingsAudioPassthroughDescription =>
      '將 AC3/DTS/EAC3/TrueHD 等壓縮音訊流原樣輸出到 HDMI/S-PDIF 外接裝置解碼。僅對原始音軌的直連播放生效，轉碼音軌會自動回落為本機解碼。';

  @override
  String get playerSettingsAudioOutputDevice => '輸出裝置';

  @override
  String get playerSettingsAudioOutputDeviceAuto => '自動（預設）';

  @override
  String get playerSettingsAudioOutputDeviceEmpty => '未偵測到可用的音訊輸出裝置';

  @override
  String get playerSettingsAdvancedTitle => '進階設定';

  @override
  String get playerSettingsHevcToH264 => 'HEVC 轉為 H.264';

  @override
  String get playerSettingsHevcToH264Description => '播放有聲音無畫面時可嘗試開啟';

  @override
  String get playerSettingsForceSdr => '色調強制映射為 SDR';

  @override
  String get playerSettingsForceSdrDescription => '畫面偏暗時可嘗試開啟，適用於不支援 HDR 的裝置';

  @override
  String get playerSettingsQuarkCdnSegment => '夸克 CDN 分片直連';

  @override
  String get playerSettingsQuarkCdnSegmentDescription =>
      '開啟後按分片預取夸克網盤直連流；關閉則使用原有直連方式';

  @override
  String get playerSettingsSmartSkip => '智能跳過';

  @override
  String get playerSettingsSkipIntroOutroBoth => '跳過片頭片尾';

  @override
  String get playerSettingsIntroConfigured => '已設定片頭';

  @override
  String get playerSettingsOutroConfigured => '已設定片尾';

  @override
  String get playerSettingsNotSet => '未設定';

  @override
  String playerSettingsSkipScope(String title, String season) {
    return '生效範圍: 《$title》 第 $season 季';
  }

  @override
  String get playerSettingsSmartSkipIntroOutro => '智能跳過片頭/片尾';

  @override
  String get playerSettingsIntroDuration => '片頭時長';

  @override
  String get playerSettingsOutroDuration => '片尾時長';

  @override
  String playerSettingsSetOutroToRemaining(String time) {
    return '將當前剩餘時長 $time 設為片尾';
  }

  @override
  String playerSettingsSetIntroToCurrent(String time) {
    return '將當前時間 $time 設為片頭';
  }

  @override
  String get playerSettingsTenMinutes => '10 分鐘';

  @override
  String get playerSettingsSliderStart => '開始';

  @override
  String get playerSettingsSliderEnd => '結束';

  @override
  String get playerSettingsDecodeAutoTip => '自動選擇硬體解碼，失敗時回退到軟體解碼。推薦。';

  @override
  String get playerSettingsDecodeSoftwareTip => '強制使用軟體解碼，相容性最好；硬解花屏/黑屏時的兜底方案。';

  @override
  String get playerSettingsDecodeCopyTip =>
      '硬體解碼但將幀拷回記憶體，可與所有濾鏡/彈幕/截圖功能共存；略費 CPU。';

  @override
  String get playerSettingsSoftwareDecode => '軟體解碼';

  @override
  String get playerSettingsCopyBackMode => '回拷模式';

  @override
  String get playerSettingsSpecifyHwdec => '指定硬體解碼器';

  @override
  String get playerSettingsNoHwdecAvailable => '未偵測到可用的硬體解碼器';

  @override
  String get playerQualityTitle => '影片畫質';

  @override
  String get playerQualityOriginal => '原畫';

  @override
  String get playerQualityCustom => '自訂';

  @override
  String get playerQualityCustomTitle => '自訂影片畫質';

  @override
  String get playerQualityDirectUnsupported => '直連播放暫不支援此畫質';

  @override
  String get playerQualityLowRiskHint => '此選項風控機率相對較低，建議優先選擇';

  @override
  String get playerQualityOriginalNoAudioHint => '直連播放原畫無聲音';

  @override
  String get playerQualityOriginalNoAudioTooltip =>
      '由於播放器對音訊編碼格式的支援有限，直連播放原畫可能出現無聲音的情況。可嘗試切換播放方式為「NAS 代理播放」。';

  @override
  String get playerSpeedLabel => '倍速';

  @override
  String get playerSettingsAuto => '自動';

  @override
  String get playerTranscodeReasonLowerQuality => '依影片畫質設定降低畫質';

  @override
  String get playerTranscodeReasonSubtitleBurn => '字幕燒錄';

  @override
  String get playerTranscodeReasonSubtitleToVtt => '字幕轉為 vtt 切片';

  @override
  String get playerTranscodeReasonVideoFormat => '視訊格式轉換';

  @override
  String get playerTranscodeReasonAudioFormat => '音訊格式轉換';

  @override
  String get playerTranscodeReasonToneMapping => '色調映射';

  @override
  String get playerDecodeMethodSoftware => '軟解碼';

  @override
  String get playerDecodeMethodQsv => 'QSV 解碼';

  @override
  String get playerDecodeMethodVaapi => 'VAAPI 解碼';

  @override
  String get playerDecodeMethodNvdec => 'NVDEC 解碼';

  @override
  String get playerDecodeMethodRkmpp => 'RKMPP 解碼';

  @override
  String get playerEncodeMethodSoftware => '軟編碼';

  @override
  String get playerEncodeMethodQsv => 'QSV 編碼';

  @override
  String get playerEncodeMethodQsvLowPower => 'QSV 低電壓編碼';

  @override
  String get playerEncodeMethodVaapi => 'VAAPI 編碼';

  @override
  String get playerEncodeMethodNvenc => 'NVENC 編碼';

  @override
  String get playerEncodeMethodRkmpp => 'RKMPP 編碼';

  @override
  String get smartAnalysisQueuedLoading => '片頭／片尾分析任務已提交';

  @override
  String get smartAnalysisCloudOrStrmRejected => '網盤或 STRM 影片無法使用「智慧分析片頭／片尾」功能';

  @override
  String get playerSkipSegmentIntro => '片頭';

  @override
  String get playerSkipSegmentRecap => '前情提要';

  @override
  String get playerSkipSegmentOutro => '片尾';

  @override
  String get playerSkipSegmentPreview => '下集預告';

  @override
  String get playerSkipSegmentCommercial => '廣告';

  @override
  String get playerSkipSegmentGeneric => '片段';

  @override
  String playerSkipSegmentJoined(String parts) {
    return '$parts';
  }

  @override
  String playerSkipSegmentInSeconds(String seconds, String subject) {
    return '$seconds 秒後跳過$subject';
  }

  @override
  String playerSkipAutoSkipped(String subject) {
    return '已自動跳過$subject';
  }

  @override
  String get playerSettingsSkipRecap => '跳過前情提要';

  @override
  String get playerSettingsSkipPreview => '跳過下集預告';

  @override
  String get playerSettingsSkipCommercial => '跳過廣告';

  @override
  String get playerSettingsSmartSkipConfig => '智慧跳過設定';

  @override
  String get playerSettingsSkipIntroOnly => '跳過片頭';

  @override
  String get playerSettingsSkipOutroOnly => '跳過片尾';

  @override
  String get playerSkipSegmentConnector => '與';

  @override
  String get smartSkipConfigTitle => '智慧跳過設定';

  @override
  String get smartSkipSave => '儲存';

  @override
  String get smartSkipSaved => '智慧跳過設定已儲存';

  @override
  String get smartSkipSaveFailed => '儲存失敗';

  @override
  String get smartSkipLoginRequired => '請先登入後再設定';

  @override
  String get smartSkipLoadFailed => '伺服器設定載入失敗，目前顯示預設設定';

  @override
  String get smartSkipDetectMode => '偵測模式';

  @override
  String get smartSkipAnimeMode => '動漫模式';

  @override
  String get smartSkipAnimeModeHelp =>
      '將媒體庫按動漫處理：調整分析器順序，讓音訊指紋比對先於黑畫面分析執行，更貼合動畫 OP/ED 音訊固定、黑畫面較少的特點。一般劇集請保持關閉。';

  @override
  String get smartSkipHardwareD3d11va => 'Direct3D 11';

  @override
  String get smartSkipPreferChromaprint => '優先指紋比對';

  @override
  String get smartSkipPreferChromaprintHelp =>
      '開啟後只採信音訊指紋（Chromaprint）的比對結果，不再執行章節與黑畫面分析。同一部劇有多個檔案、片頭片尾音訊固定重複時辨識最準確；單片電影或只有一集時可能找不到結果。';

  @override
  String get smartSkipAlternativeBlackFrame => '備用黑畫面分析器';

  @override
  String get smartSkipAlternativeBlackFrameHelp =>
      '改用備用的黑畫面偵測演算法辨識片尾，取代預設的片尾黑畫面分析器。預設演算法找不到片尾（例如捲動字幕邊界不清晰）時可以嘗試；同一時間只會執行其中一種分析器。';

  @override
  String get smartSkipDetectIntro => '偵測片頭';

  @override
  String get smartSkipDetectOutro => '偵測片尾';

  @override
  String get smartSkipDetectRecap => '偵測前情提要';

  @override
  String get smartSkipDetectPreview => '偵測下集預告';

  @override
  String get smartSkipDetectCommercial => '偵測廣告';

  @override
  String get smartSkipAdvanced => '進階';

  @override
  String get smartSkipDurationLimit => '時長限制（秒）';

  @override
  String get smartSkipBoundaryOffset => '邊界偏移（秒）';

  @override
  String get smartSkipIntroStartOffset => '片頭開始偏移';

  @override
  String get smartSkipIntroEndOffset => '片頭結束偏移';

  @override
  String get smartSkipIntroMinDuration => '片頭最短時長';

  @override
  String get smartSkipIntroMaxDuration => '片頭最長時長';

  @override
  String get smartSkipOutroMinDuration => '片尾最短時長';

  @override
  String get smartSkipOutroMaxDuration => '片尾最長時長';

  @override
  String get smartSkipOutroEndOffset => '片尾結束偏移';

  @override
  String get smartSkipRestoreDefaults => '還原預設';

  @override
  String get playerSettingsSmartSkipIntro => '跳過片頭';

  @override
  String get playerSettingsSmartSkipOutro => '跳過片尾';

  @override
  String get smartSkipAnalysisFailedRetry => '分析請求提交失敗，請稍後重試';

  @override
  String get smartSkipLoadConfigFailed => '載入智慧跳過設定失敗';

  @override
  String get smartSkipSaveConfigFailed => '儲存智慧跳過設定失敗';

  @override
  String get smartSkipConfigConfigure => '設定';

  @override
  String get settingsSmartSkipConfigCaption => '伺服器智慧分析片頭片尾的參數';

  @override
  String get settingsDanmuDandanSource => '彈彈play 彈幕來源';

  @override
  String get settingsDanmuDandanSourceCaption =>
      '設定彈彈play官方服務與中繼服務，可分別啟用並指定優先使用的來源';

  @override
  String get settingsDanmuFallbackServers => '備援彈幕伺服器';

  @override
  String get settingsDanmuFallbackServersCaption =>
      '所有直連彈幕來源為空時，依序嘗試已啟用的第三方伺服器';

  @override
  String get settingsDanmuFallbackServersHelp =>
      '當伺服器為影片找不到任何彈幕時，會依這裡加入的順序嘗試第三方彈幕伺服器。請填入相容彈彈play協定的彈幕服務位址（以 http:// 或 https:// 開頭的完整網址），只有開啟的伺服器才會被嘗試。沒有現成位址的話，可以在 NAS 上自行部署開源專案 danmu_api 或 misaka_danmu_server，再把部署好的位址填進來。';

  @override
  String get danmuSourceConfigure => '設定';

  @override
  String get danmuSourceSave => '儲存';

  @override
  String get danmuSourceSaved => '已儲存';

  @override
  String get danmuSourceDeleted => '已刪除';

  @override
  String get danmuSourceFallbackDialogTitle => '備援彈幕伺服器';

  @override
  String get danmuSourceFallbackAdd => '新增伺服器';

  @override
  String get danmuSourceFallbackEdit => '編輯伺服器';

  @override
  String get danmuSourceFallbackNameHint => '名稱（選填）';

  @override
  String get danmuSourceFallbackUrlHint => '伺服器位址';

  @override
  String get danmuSourceFallbackEmpty => '尚無備援伺服器';

  @override
  String get danmuSourceFallbackDeleteTitle => '刪除伺服器';

  @override
  String danmuSourceFallbackDeleteMessage(String name) {
    return '確定刪除「$name」？';
  }

  @override
  String get danmuSourceDelete => '刪除';

  @override
  String get danmuSourceUrlInvalid => '位址需以 http:// 或 https:// 開頭';

  @override
  String get danmuSourceUrlMissingHost =>
      '位址缺少主機名稱，請填寫完整網址，例如 http://192.168.1.10:7732';

  @override
  String get danmuSourceUrlRequired => '請填寫伺服器位址';

  @override
  String get danmuSourceUrlMalformed => '位址格式不正確';

  @override
  String get danmuSourceLoadFailed => '讀取彈幕來源設定失敗';

  @override
  String get danmuSourceSaveFailed => '儲存彈幕來源設定失敗';

  @override
  String get danmuSourceDeleteFailed => '刪除備援伺服器失敗';

  @override
  String get danmuSourceEnabled => '啟用';

  @override
  String get danmuSourceRelayRequired => '請輸入彈彈play中繼位址';

  @override
  String get danmuSourceAppIdRequired => '請填寫 AppId';

  @override
  String get danmuSourceAppSecretRequired => '請填寫 AppSecret';

  @override
  String get danmuSourceRelayReachable => '彈彈play中繼可連線';

  @override
  String get danmuSourceRelayUnreachable => '彈彈play中繼無法連線';

  @override
  String get danmuDandanDialogTitle => '彈彈play 彈幕來源';

  @override
  String get danmuDandanOfficialTitle => '官方服務';

  @override
  String get danmuDandanOfficialCaption => '官方開放平台，彈幕更全（含部分美劇）';

  @override
  String get danmuDandanRelayTitle => '中繼服務';

  @override
  String get danmuDandanRelayCaption => '透過第三方 ddp 中繼存取彈彈play';

  @override
  String get danmuDandanEnable => '啟用';

  @override
  String get danmuDandanPreferred => '優先';

  @override
  String get danmuDandanPreferredTooltip => '優先使用該來源搜尋，無符合結果時再嘗試另一個';

  @override
  String get danmuDandanPreferredNeedsEnable => '需先啟用該來源';

  @override
  String get danmuDandanOfficialAppIdHint => 'AppId';

  @override
  String get danmuDandanOfficialAppSecretHint => 'AppSecret';

  @override
  String get danmuDandanOfficialHint =>
      '在 doc.dandanplay.com/open 免費申請應用取得 AppId/AppSecret';

  @override
  String get danmuDandanRelayUrlHint => 'https://example.com/ddp/v1';

  @override
  String get danmuDandanTest => '測試連線';

  @override
  String get danmuDandanTesting => '測試中…';

  @override
  String get danmuDandanOfficialTestOk => '官方服務連線正常';

  @override
  String get danmuDandanOfficialTestFailed => '官方服務無法使用';

  @override
  String get danmuDandanRelayTestOk => '中繼服務連線正常';

  @override
  String get danmuDandanRelayTestFailed => '中繼服務無法使用';

  @override
  String get danmuDandanStatusEnabled => '已啟用';

  @override
  String get danmuDandanStatusDisabled => '已停用';

  @override
  String get danmuDandanStatusPreferred => '優先';

  @override
  String get danmuDandanNoneEnabled => '未啟用任何彈彈play來源';

  @override
  String get movieDetailGenerateThumbnails => '生成預覽圖';

  @override
  String get movieDetailThumbnailQueued => '排隊中';

  @override
  String get movieDetailThumbnailGenerating => '生成中';

  @override
  String get movieDetailThumbnailRegenerate => '重新生成預覽圖';

  @override
  String get movieDetailThumbnailNoFile => '無法取得影片檔案路徑';

  @override
  String movieDetailThumbnailStatus(String status) {
    return '預覽圖：$status';
  }

  @override
  String get movieDetailThumbnailQueuedToast => '預覽圖生成任務已加入佇列';

  @override
  String get movieDetailThumbnailCompletedToast => '預覽圖生成完成，播放時懸浮進度條即可預覽';

  @override
  String movieDetailThumbnailFailed(String error) {
    return '預覽圖生成失敗：$error';
  }

  @override
  String get movieDetailThumbnailFailedGeneric => '預覽圖生成失敗';

  @override
  String get movieDetailThumbnailCompletedShort => '已生成';

  @override
  String get movieDetailThumbnailStale => '已生成，但影片檔案已更新，建議重新生成';

  @override
  String get movieDetailThumbnailFailedShort => '生成失敗';

  @override
  String get movieDetailThumbnailFailureDialogTitle => '預覽圖產生失敗';

  @override
  String get settingsGpuDecodeTitle => 'GPU 硬體加速';

  @override
  String get settingsGpuDecodeCaption => '使用伺服器 GPU 加速智慧跳過分析與影片預覽圖生成';

  @override
  String get settingsGpuDecodeEnable => '啟用 GPU 硬體加速';

  @override
  String get settingsGpuDecodeHelp =>
      '作用於伺服端所有使用 ffmpeg 的功能，包括智慧跳過分析掃描與影片預覽圖生成。新安裝預設選擇獨立顯示卡（沒有時選擇可用的整合顯示卡），未列出裝置時由 CPU 處理。';

  @override
  String get settingsGpuDecodePreferred => '首選 GPU';

  @override
  String get settingsGpuDecodeCpuFallback => 'GPU 不支援該影片格式時，自動切換為 CPU';

  @override
  String get settingsGpuDecodeCpuFallbackHelp =>
      '建議開啟，尤其是低規格 GPU，否則容易導致分析或預覽圖生成失敗。';

  @override
  String get settingsGpuDecodeNone => '不使用 GPU（僅 CPU）';

  @override
  String get settingsGpuDecodeNoneDetected => '未偵測到可用的 GPU，將使用 CPU 處理。';

  @override
  String get settingsGpuDecodeDetecting => '正在偵測伺服器 GPU…';

  @override
  String get settingsGpuDecodeUnavailable => '無法讀取伺服器 GPU 資訊，將使用 CPU 處理。';

  @override
  String get settingsGpuDecodeUnavailableSuffix => '（不可用）';

  @override
  String get settingsGpuDecodeSelectedUnavailable => '該 GPU 目前不可用，將使用 CPU 處理。';

  @override
  String get settingsGpuDecodeDiscrete => '獨立顯示卡';

  @override
  String get settingsGpuDecodeIntegrated => '內建顯示卡';

  @override
  String get settingsGpuDecodeCaptionOff => '已關閉 · 使用 CPU 處理';

  @override
  String settingsGpuDecodeCaptionOn(String gpu) {
    return '已開啟 · $gpu';
  }

  @override
  String get settingsGpuDecodeCaptionCpuFallback => 'GPU 不支援時自動切換為 CPU';

  @override
  String get settingsGpuDecodeSaveFailed => '儲存 GPU 設定失敗，請稍後重試。';

  @override
  String get settingsGpuDecodeSaved => 'GPU 設定已儲存';

  @override
  String get settingsThumbnailScanTitle => '影片預覽圖生成';

  @override
  String get settingsThumbnailScanCaption => '依排程掃描 NAS 目錄，自動為缺少預覽圖的影片產生進度列預覽圖';

  @override
  String get settingsThumbnailScanConfigure => '設定';

  @override
  String get settingsThumbnailScanCaptionNone => '未設定';

  @override
  String settingsThumbnailScanCaptionEnabled(String schedule, int count) {
    return '$schedule · $count 個目錄';
  }

  @override
  String settingsThumbnailScanCaptionDisabled(String schedule, int count) {
    return '已停用 · $schedule · $count 個目錄';
  }

  @override
  String get settingsThumbnailScanCaptionScanning => '掃描中';

  @override
  String get thumbnailScanDialogTitle => '影片預覽圖生成';

  @override
  String get thumbnailScanDialogEnable => '啟用排程掃描';

  @override
  String get thumbnailScanDialogEnableCaption =>
      '開啟後依下方週期自動掃描所選目錄，為缺少預覽圖的影片產生預覽圖';

  @override
  String get thumbnailScanDialogCronLabel => '執行週期（cron 運算式）';

  @override
  String get thumbnailScanDialogCronGenerate => '產生器';

  @override
  String get thumbnailScanDialogCronChecking => '驗證中…';

  @override
  String thumbnailScanDialogCronInvalid(String error) {
    return '運算式無效：$error';
  }

  @override
  String get thumbnailScanDialogCronInvalidShort => 'cron 運算式無效';

  @override
  String get thumbnailScanDialogCronRequired => '請填寫 cron 運算式';

  @override
  String get thumbnailScanDialogCronCustom => '自訂排程';

  @override
  String thumbnailScanDialogCronNextRun(String time) {
    return '下次執行：$time';
  }

  @override
  String get thumbnailScanDialogDirsLabel => '掃描目錄';

  @override
  String get thumbnailScanDialogDirsPick => '選擇目錄';

  @override
  String get thumbnailScanDialogDirsEmpty => '未選擇目錄';

  @override
  String get thumbnailScanDialogDirsRequired => '請至少選擇一個掃描目錄';

  @override
  String get thumbnailScanDialogTooManyDirs => '掃描目錄過多';

  @override
  String thumbnailScanDialogStatusRunning(String dir, int count) {
    return '掃描中：$dir（已發現 $count 部影片）';
  }

  @override
  String thumbnailScanDialogStatusScanning(int count) {
    return '掃描中（已發現 $count 部影片）';
  }

  @override
  String thumbnailScanDialogStatusScanningDir(String dir, int count) {
    return '掃描中：$dir（已發現 $count 部影片）';
  }

  @override
  String thumbnailScanDialogStatusGenerating(int done, int total) {
    return '產生預覽圖中：已完成 $done/$total';
  }

  @override
  String get thumbnailScanDialogStatusGeneratingIdle => '產生預覽圖中：正在等待產生佇列';

  @override
  String thumbnailScanDialogStatusGeneratingFailed(
    int done,
    int total,
    int failed,
  ) {
    return '產生預覽圖中：已完成 $done/$total（失敗 $failed）';
  }

  @override
  String get thumbnailScanDialogStatusQueued => '已加入掃描佇列';

  @override
  String get thumbnailScanDialogStatusTitle => '掃描狀態';

  @override
  String get thumbnailScanDialogStatusNever => '尚未執行過掃描';

  @override
  String thumbnailScanDialogStatusLastOk(
    String time,
    int scanned,
    int queued,
    int generated,
  ) {
    return '上次掃描：$time · 發現 $scanned 部影片 · 排入 $queued 部 · 成功 $generated 部';
  }

  @override
  String thumbnailScanDialogStatusLastOkFailed(
    String time,
    int scanned,
    int queued,
    int generated,
    int failed,
  ) {
    return '上次掃描：$time · 發現 $scanned 部影片 · 排入 $queued 部 · 成功 $generated 部 · 失敗 $failed 部';
  }

  @override
  String thumbnailScanDialogStatusLastFailed(String time) {
    return '上次掃描：$time · 失敗';
  }

  @override
  String get thumbnailScanDialogSaved => '設定已儲存';

  @override
  String get thumbnailScanDialogSaveFailedGeneric => '儲存失敗';

  @override
  String get thumbnailScanDialogScanNow => '立即掃描';

  @override
  String get thumbnailScanDialogScanNowTip => '立即執行一次掃描';

  @override
  String get thumbnailScanDialogTriggerFailedGeneric => '觸發掃描失敗';

  @override
  String get thumbnailScanDialogLoadFailed => '讀取掃描設定失敗';

  @override
  String settingsThumbnailScanFailureBadgeTip(int count) {
    return '上次掃描有 $count 個影片預覽圖產生失敗，點擊設定查看原因';
  }

  @override
  String get thumbnailScanDialogFailureReasonLink => '失敗原因';

  @override
  String get thumbnailScanFailuresDialogTitle => '預覽圖產生失敗原因';

  @override
  String get thumbnailScanFailuresEmpty => '暫無本次掃描的失敗詳情';

  @override
  String thumbnailScanFailuresRawErrorLabel(String error) {
    return '原始錯誤：$error';
  }

  @override
  String get thumbnailScanFailureReasonFileUnreadable =>
      '檔案無法讀取，或已被移動/刪除。請檢查檔案是否仍存在，以及飛牛是否已授予本應用該目錄的存取權限。';

  @override
  String get thumbnailScanFailureReasonFfmpegUnavailable =>
      '伺服器未安裝或找不到 ffmpeg，無法產生預覽圖，請聯絡管理員檢查伺服器環境。';

  @override
  String get thumbnailScanFailureReasonDurationUnreadable =>
      '無法讀取影片時長，檔案可能已損壞或格式不受支援。';

  @override
  String get thumbnailScanFailureReasonTooShort => '影片時長過短（不足 2 秒），無法產生意義的預覽圖。';

  @override
  String get thumbnailScanFailureReasonTimeout =>
      '產生逾時：影片較長或伺服器效能有限，本次未能完成，下次掃描會自動重試。';

  @override
  String get thumbnailScanFailureReasonDecodeFailed =>
      '影片解碼失敗，檔案可能已損壞或編碼格式不受支援。';

  @override
  String get thumbnailScanFailureReasonSheetInvalid =>
      '產生的預覽圖檔案異常，可能是磁碟空間不足或寫入失敗。';

  @override
  String get thumbnailScanFailureReasonDirInaccessible =>
      '無法存取該目錄：目錄不存在，或未在飛牛中授予本應用存取權限。';

  @override
  String get thumbnailScanFailureReasonGeneric => '產生失敗，請稍後重試，或查看伺服器日誌了解詳情。';

  @override
  String get thumbnailScanDialogAlreadyRunning => '已有掃描任務正在進行，請等待完成';

  @override
  String thumbnailScanDialogDirsNotSaved(int count) {
    return '有 $count 個掃描目錄尚未儲存，請先儲存設定';
  }

  @override
  String thumbnailScanDialogDirsInaccessible(String dirs) {
    return '飛鯨影視無法存取「$dirs」，請給飛鯨影視服務端新增目錄存取權限';
  }

  @override
  String thumbnailScanRunFinished(int scanned, int queued, int generated) {
    return '預覽圖掃描完成：發現 $scanned 部影片，$queued 部已加入產生佇列 · 成功 $generated 部';
  }

  @override
  String thumbnailScanRunFinishedFailed(
    int scanned,
    int queued,
    int generated,
    int failed,
  ) {
    return '預覽圖掃描完成：發現 $scanned 部影片，$queued 部已加入產生佇列 · 成功 $generated 部 · 失敗 $failed 部';
  }

  @override
  String thumbnailScanRunFailed(String error) {
    return '預覽圖掃描失敗：$error';
  }

  @override
  String get thumbnailScanRunFailedGeneric => '預覽圖掃描失敗';

  @override
  String get thumbnailScanDialogUnsavedDirsTitle => '發現尚未儲存的掃描目錄修改';

  @override
  String get thumbnailScanDialogUnsavedDirsMessage =>
      '是否儲存修改？點擊「儲存」後將依修改後目錄掃描。';

  @override
  String get thumbnailScanDialogUnsavedDirsSave => '儲存';

  @override
  String get thumbnailScanDialogUnsavedDirsDiscard => '拋棄修改';

  @override
  String get cronGeneratorTitle => 'cron 運算式產生器';

  @override
  String get cronGeneratorTabSecond => '秒';

  @override
  String get cronGeneratorTabMinute => '分';

  @override
  String get cronGeneratorTabHour => '時';

  @override
  String get cronGeneratorTabDayOfMonth => '日';

  @override
  String get cronGeneratorTabMonth => '月';

  @override
  String get cronGeneratorTabDayOfWeek => '週';

  @override
  String get cronGeneratorTabYear => '年';

  @override
  String get cronGeneratorEvery => '每（*）';

  @override
  String get cronGeneratorRangePrefix => '週期 從';

  @override
  String get cronGeneratorRangeTo => '到';

  @override
  String get cronGeneratorIncrementPrefix => '從';

  @override
  String get cronGeneratorIncrementEvery => '開始，每';

  @override
  String get cronGeneratorSpecific => '指定';

  @override
  String get cronGeneratorUnspecified => '不指定';

  @override
  String get cronGeneratorEveryDay => '每日';

  @override
  String get cronGeneratorEveryMonth => '每月';

  @override
  String get cronGeneratorEveryYear => '每年';

  @override
  String get cronGeneratorYearUnspecified => '不指定（可選）';

  @override
  String get cronGeneratorYearHint => '年份留空產生 6 欄運算式，指定後為 7 欄';

  @override
  String get cronGeneratorNearestWeekdayPrefix => '每月';

  @override
  String get cronGeneratorNearestWeekdaySuffix => '號最近的那個工作日';

  @override
  String get cronGeneratorLastDay => '本月最後一日';

  @override
  String get cronGeneratorNthPrefix => '第';

  @override
  String get cronGeneratorNthMiddle => '個';

  @override
  String get cronGeneratorLastWeekdayPrefix => '本月最後一個';

  @override
  String get cronGeneratorPreviewLabel => '運算式預覽';

  @override
  String get cronGeneratorValid => '合法';

  @override
  String get cronGeneratorInvalid => '運算式無效';

  @override
  String cronGeneratorNextRuns(int count) {
    return '最近 $count 次執行時間';
  }

  @override
  String get cronGeneratorUnparseable => '無法解析原運算式，已重設為預設';

  @override
  String get cronGeneratorAm => '上午';

  @override
  String get cronGeneratorPm => '下午';

  @override
  String cronGeneratorMonthN(int n) {
    return '$n月';
  }

  @override
  String get cronWeekdaySun => '週日';

  @override
  String get cronWeekdayMon => '週一';

  @override
  String get cronWeekdayTue => '週二';

  @override
  String get cronWeekdayWed => '週三';

  @override
  String get cronWeekdayThu => '週四';

  @override
  String get cronWeekdayFri => '週五';

  @override
  String get cronWeekdaySat => '週六';

  @override
  String cronDescDaily(String time) {
    return '每天 $time';
  }

  @override
  String cronDescWeekly(String days, String time) {
    return '每週$days $time';
  }

  @override
  String cronDescMonthly(String days, String time) {
    return '每月 $days 號 $time';
  }

  @override
  String cronDescEveryNSeconds(int n) {
    return '每 $n 秒';
  }

  @override
  String cronDescEveryNMinutes(int n) {
    return '每 $n 分鐘';
  }

  @override
  String cronDescEveryNHours(int n) {
    return '每 $n 小時';
  }

  @override
  String get nasDirPickerTitle => '選擇掃描目錄';

  @override
  String nasDirPickerLimitReached(String max) {
    return '最多選擇 $max 個目錄';
  }

  @override
  String get settingsThumbnailScanPermHint =>
      '需要在飛牛 -> 系統設置 -> 應用 -> 飛鯨影視中添加所要掃描的目錄的訪問權限，否則無法獲取視頻預覽圖。';

  @override
  String thumbnailScanScriptSavedToast(String path) {
    return '修復腳本已保存：$path';
  }

  @override
  String thumbnailScanScriptSaveFailedToast(String error) {
    return '保存修復腳本失敗：$error';
  }

  @override
  String get settingsGroupClient => '用戶端';

  @override
  String get settingsGroupServiceSecurity => '服務與安全';

  @override
  String get settingsGroupAppInfo => '應用程式資訊';

  @override
  String get settingsGroupUpdatePreferences => '更新偏好';

  @override
  String get settingsGroupDownloadProxy => '下載代理';

  @override
  String get settingsGroupProjectSupport => '專案與支援';

  @override
  String get settingsGroupConnection => '連線與授權';

  @override
  String get settingsGroupAnalysis => '智慧分析';

  @override
  String get settingsGroupDanmaku => '彈幕';

  @override
  String get settingsGroupPreview => '預覽圖';

  @override
  String get settingsGroupDecode => '硬體加速';

  @override
  String get settingsGroupTheme => '主題';

  @override
  String get settingsGroupPlayer => '播放器';

  @override
  String get cronGeneratorOptionIncrement => '按間隔重複';

  @override
  String get cronGeneratorOptionNthWeekday => '第 N 個星期';

  @override
  String get cronGeneratorOptionLastWeekday => '最後一個星期';

  @override
  String get settingsGroupScanSchedule => '掃描排程';

  @override
  String get settingsGroupManageScanDirectories => '管理掃描目錄';

  @override
  String get settingsScanPermissionRepairHint =>
      '如已配置目錄訪問權限仍然出現無法訪問的情況，請連接 NAS SSH，切換到 root 用戶下，執行此腳本進行修復。';

  @override
  String get settingsScanPermissionRepair => '目錄權限修復';

  @override
  String get settingsScanExportRepairScript => '匯出修復指令碼';

  @override
  String get settingsThemeDefault => '預設';

  @override
  String get settingsThemeGlass => '霧面玻璃';

  @override
  String get settingsThemeAmber => '琥珀光暈';

  @override
  String get settingsThemeIce => '冰藍霧面';

  @override
  String get settingsThemeJade => '松林暗場';

  @override
  String get settingsThemeVelvet => '紅幕絨影';

  @override
  String get settingsThemePrism => '稜鏡折光';

  @override
  String get settingsThemeFilm => '底片漏光';

  @override
  String get settingsThemeEmulsion => '磷光暗房';

  @override
  String get settingsThemeGrit => '炭砂銀幕';

  @override
  String get settingsThemeRelief => '赤砂等高線';

  @override
  String get settingsThemeFoil => '斜紋金屬';

  @override
  String get settingsThemeAurora => '極光流綢';

  @override
  String get settingsThemeAmethyst => '紫晶夜幕';

  @override
  String get settingsThemeDamask => '赤絹織紋';

  @override
  String get settingsThemeDarkOnly => '僅深色';

  @override
  String get settingsThemeFlexible => '深淺可切換';

  @override
  String get settingsThemeMacOnly => '僅 macOS';

  @override
  String get settingsThemeVeryPeri => '長春花藍';

  @override
  String get settingsThemeRhone => '羅訥星夜';

  @override
  String get settingsThemeWaterLilies => '睡蓮·雲朵';

  @override
  String get settingsThemeAlmondBlossom => '杏花';

  @override
  String get settingsThemeStarryNight => '星月夜';

  @override
  String get settingsThemeImpressionSunrise => '日出·印象';

  @override
  String get settingsThemeDynamic => '動態';

  @override
  String get settingsThemeMorandiRose => '玫瑰灰霧';

  @override
  String get settingsThemeMorandiBlue => '霧海灰藍';

  @override
  String get settingsThemeMorandiSage => '鼠尾草綠';

  @override
  String get settingsThemeMorandiMauve => '暮色灰紫';

  @override
  String get settingsThemeMorandiCream => '奶油黃昏';

  @override
  String get settingsThemeMorandiClay => '陶土餘溫';

  @override
  String get settingsThemeMorandiTeal => '靜謐灰青';

  @override
  String get settingsThemeMorandiTaupe => '淺咖薄暮';

  @override
  String get settingsThemeOrientalTianqing => '汝窯天青';

  @override
  String get settingsThemeOrientalRouge => '胭脂水紅';

  @override
  String get settingsThemeOrientalBamboo => '竹青煙雨';

  @override
  String get settingsThemeOrientalApricot => '緗色杏黃';

  @override
  String get settingsThemeOrientalIndigo => '黛藍遠山';

  @override
  String get settingsThemeOrientalLotus => '藕荷暮雲';

  @override
  String get settingsThemeCandySolidMint => '青綠 · 單色';

  @override
  String get settingsThemeCandySolidLime => '黃綠 · 單色';

  @override
  String get settingsThemeCandySolidCream => '奶油黃 · 單色';

  @override
  String get settingsThemeCandySolidCoral => '珊瑚粉 · 單色';

  @override
  String get settingsThemeCandySolidTaro => '香芋紫 · 單色';

  @override
  String get settingsThemeCandyGradMint => '青綠黃綠 · 漸層';

  @override
  String get settingsThemeCandyGradLime => '奶油黃綠 · 漸層';

  @override
  String get settingsThemeCandyGradCream => '珊瑚奶黃 · 漸層';

  @override
  String get settingsThemeCandyGradCoral => '香芋珊瑚 · 漸層';

  @override
  String get settingsThemeCandyGradTaro => '香芋青綠 · 漸層';

  @override
  String get settingsThemeFixed => '固定配色';

  @override
  String get settingsThemePagePrevious => '上一頁';

  @override
  String get settingsThemePageNext => '下一頁';

  @override
  String get settingsThemePantoneRoseSerenity => '粉藍織夢';

  @override
  String get settingsThemePantonePeach => '桃絨晨光';

  @override
  String get settingsThemePantonePeri => '長春花幻藍';

  @override
  String get settingsThemePantoneMocha => '慕斯暖棕';

  @override
  String get settingsThemePantoneAqua => '晴海水光';

  @override
  String get settingsCustomGlass => '使用 Liquid Glass 元件';

  @override
  String get settingsAccentWheel => '色輪';

  @override
  String get settingsAccentSliders => '滑桿';

  @override
  String get settingsCustomAccent => '強調色';

  @override
  String get settingsCustomThemes => '自訂主題';

  @override
  String get settingsCustomThemesCaption => '選擇本機圖片作為背景，圖片不會上傳。';

  @override
  String get settingsCustomAdd => '選擇本機圖片';

  @override
  String get settingsCustomImportError => '圖片讀取失敗，請選擇有效圖片。';

  @override
  String get settingsCustomBlur => '背景模糊';

  @override
  String get settingsCustomBlurCaption => '只調整背景圖片，不影響文字。';

  @override
  String get settingsCustomOpacity => '前景色透明度';

  @override
  String get settingsCustomOpacityCaption => '調整覆蓋在圖片上的主題色強度。';

  @override
  String get settingsAppearanceLiquidGlass => '液態玻璃';

  @override
  String get settingsAppearanceLiquidGlassTint => '色調';

  @override
  String get settingsAppearanceLiquidGlassTintCaption => '統一調節液態玻璃著色程度。';

  @override
  String get settingsAppearanceLiquidGlassClear => '清澈';

  @override
  String get settingsAppearanceLiquidGlassTinted => '濃郁';

  @override
  String get libraryCoverEdit => '編輯封面';

  @override
  String get libraryCoverTitleBelow => '在封面下方顯示媒體庫名稱';

  @override
  String get libraryCoverTitle => '編輯媒體庫封面';

  @override
  String get libraryCoverDefault => '預設';

  @override
  String get libraryCoverCustom => '自訂';

  @override
  String get libraryCoverUpload => '上傳圖片';

  @override
  String get libraryCoverUploadHint => '支援 JPG、JPEG、PNG、WEBP 格式，大小 ≤ 5MB';

  @override
  String get libraryCoverLoadFailed => '無法載入媒體庫封面。';

  @override
  String get libraryCoverRetry => '重試';

  @override
  String get libraryCoverInvalidImage =>
      '請選擇不超過 5 MB 的 JPG、JPEG、PNG 或 WEBP 圖片。';

  @override
  String get libraryCoverSaveFailed => '無法儲存媒體庫封面，請重試。';

  @override
  String get libraryCoverCropTitle => '裁剪圖片';

  @override
  String get libraryCoverCropHint => '16:9 · 拖曳調整裁剪位置';

  @override
  String get libraryCoverCropSave => '儲存';

  @override
  String get loginLanDiscoveryEntry => '發現區域網路內伺服器';

  @override
  String get lanDiscoveryTitle => '區域網路內伺服器';

  @override
  String get lanDiscoveryScanning => '正在搜尋區域網路內伺服器…';

  @override
  String get lanDiscoveryScanningHint => '請確保裝置與 NAS 連線在同一區域網路';

  @override
  String get lanDiscoveryEmptyTitle => '未發現區域網路內伺服器';

  @override
  String get lanDiscoveryEmptyHint => '請確認 NAS 已開機，且與目前裝置處於同一區域網路';

  @override
  String get lanDiscoveryErrorTitle => '搜尋失敗';

  @override
  String get lanDiscoveryErrorHint => '無法啟動區域網路裝置搜尋，請稍後重試';

  @override
  String get lanDiscoveryRetry => '重新搜尋';

  @override
  String get lanDiscoveryClose => '關閉';

  @override
  String get lanDiscoverySelectHint => '點擊裝置即可自動填入登入位址';

  @override
  String get settingsPrivacyProxyPreset => '代理線路';

  @override
  String get settingsPrivacyProxyPresetCustom => '自訂';

  @override
  String get settingsPrivacyProxyUrlPlaceholder => 'https://example.com/';

  @override
  String get settingsPrivacyProxyInvalidUrl => '請輸入有效的 HTTPS 代理位址';

  @override
  String get settingsGroupNativeComposition => '原生合成';

  @override
  String get settingsNativeCompositionTitle => '原生 HDR 合成';

  @override
  String get settingsNativeCompositionCaption =>
      '使用 macOS 原生合成輸出影片、字幕與彈幕（僅 macOS 生效，其他平台始終走紋理輸出）';

  @override
  String get settingsNativeCompositionModeOff => '關閉';

  @override
  String get settingsNativeCompositionModeProbe => '探測';

  @override
  String get settingsNativeCompositionModeAuto => '自動';

  @override
  String settingsNativeCompositionEffective(
    String effective,
    String buildDefault,
  ) {
    return '目前生效：$effective（建置預設：$buildDefault）';
  }
}
