// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get videoDownloadPaused => 'Paused';

  @override
  String get videoDownloadResume => 'Resume';

  @override
  String get videoDownloadSelect => 'Select';

  @override
  String get videoDownloadSelectAll => 'Select all';

  @override
  String get videoDownloadUnselect => 'Deselect all';

  @override
  String get videoDownloadConfirm => 'Confirm';

  @override
  String get videoDownloadRemoveHint =>
      'Unfinished transfers will stop. Saved files will be kept.';

  @override
  String get videoDownloadAction => 'Download';

  @override
  String get videoDownloadDisclaimer => 'Disclaimer';

  @override
  String get videoDownloadTerms =>
      'You are solely responsible for any copyright violations arising from downloading, sharing or distributing content. Feiniu and FlyNarwhal are not liable for any consequences of using this application or the downloaded content.\nPlease read and accept this disclaimer before continuing.';

  @override
  String get videoDownloadAgree => 'Agree and continue';

  @override
  String get videoDownloadTitle => 'Download video';

  @override
  String get videoDownloadQuality => 'Download resolution';

  @override
  String get videoDownloadDirectory => 'Save to';

  @override
  String get videoDownloadInvalidDirectory =>
      'Choose an existing folder or enter its full path.';

  @override
  String get videoDownloadPickerFailed =>
      'Could not open the folder picker. Enter the path manually.';

  @override
  String get videoDownloadChooseFolder => 'Choose folder';

  @override
  String get videoDownloadChooseShort => 'Choose…';

  @override
  String get videoDownloadLoadFailed => 'Could not load download options';

  @override
  String get videoDownloadError => 'Could not start the download. Try again.';

  @override
  String get videoDownloadAdded =>
      'Download added. Check progress in the title bar.';

  @override
  String get videoDownloadDuplicate => 'This quality is already downloading.';

  @override
  String get videoDownloadTasks => 'Downloads';

  @override
  String get videoDownloadActive => 'Downloading';

  @override
  String get videoDownloadCompleted => 'Downloaded';

  @override
  String get videoDownloadEmpty => 'No downloads in progress';

  @override
  String get videoDownloadEmptyCompleted => 'No completed downloads';

  @override
  String get videoDownloadPreparing => 'Preparing';

  @override
  String get videoDownloadWaitingForTranscode => 'Waiting to transcode';

  @override
  String videoDownloadTranscoding(int percent) {
    return 'Transcoding $percent%';
  }

  @override
  String get videoDownloadFailed => 'Download failed';

  @override
  String get videoDownloadCancelled => 'Cancelled';

  @override
  String get videoDownloadRemove => 'Delete task';

  @override
  String get videoDownloadDeleteTitle => 'Delete download task';

  @override
  String videoDownloadDeleteBody(String title) {
    return 'Delete the download task \"$title\"?';
  }

  @override
  String get videoDownloadDeleteFiles => 'Also delete downloaded files';

  @override
  String get videoDownloadDeleteFilesHint =>
      'Includes unfinished temporary files and completed video files. This cannot be undone.';

  @override
  String get videoDownloadDanmaku => 'Also download danmaku';

  @override
  String get videoDownloadDanmakuFailed =>
      'Danmaku download failed; only the video was downloaded.';

  @override
  String get localPlayerAudio => 'Audio';

  @override
  String get localPlayerSubtitle => 'Subtitle';

  @override
  String get localPlayerTrackOff => 'Off';

  @override
  String get localPlayerTrackAuto => 'Auto';

  @override
  String get localPlayerDanmakuUnavailable => 'No danmaku available';

  @override
  String get posterRematched => 'Matched again';

  @override
  String get posterRefreshToView => 'Refresh to view';

  @override
  String get manualMatchMovie => 'Match movie manually';

  @override
  String get manualMatchSearchHint => 'Enter a movie title';

  @override
  String get manualMatchCollapse => 'Collapse';

  @override
  String get manualMatchSearchTitle => 'Search for a match';

  @override
  String get manualMatchFailed => 'Matching failed. Try again.';

  @override
  String get manualMatchOptional => 'Optional';

  @override
  String get manualMatchSpecials => '(Use 0 for specials)';

  @override
  String get manageVersionsTitle => 'Manage versions';

  @override
  String manageVersionsCount(int count) {
    return '$count versions';
  }

  @override
  String get manageVersionsLoading => 'Loading versions';

  @override
  String get manageVersionsEmpty => 'No versions';

  @override
  String get manageVersionsFailed => 'Could not load versions';

  @override
  String get manageVersionsUnmatch => 'Unmatch from current movie';

  @override
  String get manageVersionsMatch => 'Match to another movie';

  @override
  String manageVersionsDeleteTitle(String title, int count) {
    return 'Delete $count versions of $title';
  }

  @override
  String get manageVersionsDeleteDescription =>
      'After removal, the selected videos will no longer be scanned into this library. Choose whether to delete the associated video files as well.';

  @override
  String get manageVersionsRemoveAndDelete => 'Remove and delete files';

  @override
  String get manageVersionsRemoveOnly => 'Remove only';

  @override
  String get manageVersionsUnmatchTitle => 'Unmatch movie';

  @override
  String get manageVersionsUnmatchDescription =>
      'The videos will appear as files in Other. They will no longer be matched automatically, but can be matched manually.';

  @override
  String get manageVersionsConfirmUnmatch => 'Unmatch';

  @override
  String get manageVersionsManualMatch => 'Manual match';

  @override
  String get manageVersionsLocation => 'File location';

  @override
  String manageVersionsFileCount(int count) {
    return '$count files';
  }

  @override
  String get manageVersionsViewAll => 'View all';

  @override
  String get manageVersionsMatchInfo => 'Matching information';

  @override
  String get manageVersionsType => 'Type';

  @override
  String get manageVersionsMovie => 'Movie';

  @override
  String get manageVersionsTv => 'TV show';

  @override
  String get manageVersionsName => 'Movie title';

  @override
  String get manageVersionsNoResults => 'No results';

  @override
  String get manageVersionsSeason => 'Season';

  @override
  String get manageVersionsEpisode => 'Episode';

  @override
  String get manageVersionsSeasonHint => 'Enter season number';

  @override
  String get manageVersionsEpisodeHint => 'Enter episode number';

  @override
  String get manageVersionsInvalidEpisode => 'Episode number cannot be 0';

  @override
  String manageVersionsAddedAt(String date) {
    return 'Added $date';
  }

  @override
  String get appTitle => 'FlyNarwhal';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsScanDirectoriesSearch => 'Find scan folders';

  @override
  String settingsScanDirectoriesCount(int count) {
    return '$count selected';
  }

  @override
  String get settingsSearchPlaceholder => 'Find settings';

  @override
  String get settingsSectionAccount => 'Account';

  @override
  String get settingsSectionAppearance => 'Appearance';

  @override
  String get settingsSectionGeneral => 'General';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsLanguageCaption =>
      'Choose the display language of the app';

  @override
  String get settingsSectionServer => 'Server';

  @override
  String get settingsSectionPrivacy => 'Privacy and Security';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsAccountUnloaded => 'User info not loaded';

  @override
  String get settingsAccountUnloadedCaption =>
      'Sign in to verify the account automatically on the home page';

  @override
  String get settingsAccountAdminBadge => 'Admin';

  @override
  String get settingsAccountSignOut => 'Sign out';

  @override
  String get settingsAccountSignOutCaption => 'Sign out of the current account';

  @override
  String get settingsAccountSignOutConfirm =>
      'Sign out of the current account?';

  @override
  String get settingsAppearanceThemeMode => 'Theme';

  @override
  String get settingsAppearanceThemeModeCaption =>
      'Choose light, dark, or follow the system appearance';

  @override
  String get settingsAppearanceFollowSystem => 'Follow system';

  @override
  String get settingsAppearanceManual => 'Manual';

  @override
  String get settingsAppearanceColor => 'Theme color';

  @override
  String get settingsAppearanceColorCaption => 'Choose the theme color';

  @override
  String get settingsAppearanceDark => 'Dark';

  @override
  String get settingsAppearanceLight => 'Light';

  @override
  String get settingsAppearanceNavStyle => 'Navigation layout';

  @override
  String get settingsAppearanceNavStyleCaption =>
      'Choose the navigation view layout';

  @override
  String get settingsAppearanceShellFrostedGlass => 'Frosted glass effect';

  @override
  String get settingsAppearanceShellFrostedGlassCaption =>
      'Use a translucent background for the title bar and sidebar';

  @override
  String get settingsAppearanceDetailsLiquidGlass =>
      'Enable liquid glass for the playback details panel';

  @override
  String get settingsAppearanceDetailsLiquidGlassCaption =>
      'When on, the playback details panel uses the animated liquid glass style; when off, it uses the static frosted glass style';

  @override
  String get settingsGeneralFontSize => 'Font size';

  @override
  String get settingsGeneralFontSizeCaption =>
      'Adjust the overall text size of the app';

  @override
  String get settingsGeneralShortcuts => 'Keyboard shortcuts';

  @override
  String get settingsGeneralShortcutsCaption => 'Customize keyboard shortcuts';

  @override
  String get settingsGeneralCustomize => 'Customize';

  @override
  String get settingsGeneralResetImageCache => 'Reset image cache';

  @override
  String get settingsGeneralResetImageCacheCaption =>
      'Clear cached images; they will be loaded from the server again while browsing';

  @override
  String get settingsGeneralResetImageCacheButton => 'Reset';

  @override
  String get settingsGeneralResetImageCacheSuccess => 'Image cache reset';

  @override
  String get settingsServerEnable => 'Enable the FlyNarwhal server';

  @override
  String get settingsServerEnableCaption =>
      'Connect to the FlyNarwhal server for intro/outro detection, danmaku and more';

  @override
  String get settingsServerAddress => 'FlyNarwhal server address';

  @override
  String get settingsServerAddressHttpsRequired =>
      'An HTTPS address is required';

  @override
  String get settingsServerAddressIncomplete => 'Enter the complete server URL';

  @override
  String get settingsServerAuthCode => 'Auth code';

  @override
  String get settingsServerAuthCodePlaceholder => 'Enter auth code';

  @override
  String get settingsServerAuthCodeFilled => 'Auth code is set';

  @override
  String get settingsServerAuthCodePrompt =>
      'Enter the FlyNarwhal server auth code';

  @override
  String get settingsServerAuthCodeLabel =>
      'Enter the FlyNarwhal server auth code:';

  @override
  String get settingsServerAuthCodeHint =>
      'On the FlyNarwhal server page, click \"Manage auth codes\", generate a code and paste it here.';

  @override
  String get settingsServerAuthCodeHelp =>
      'Open \"FlyNarwhal\" on the fnOS desktop, click \"Manage auth codes\" to enter the admin page, and generate a new code for this client (shown only once); copy it and paste it here. Legacy codes still connect, but danmaku, intro/outro skip and previews require a new code.\\nNew codes need server version >= 2.1.0; on older servers keep using the legacy code.';

  @override
  String get authCodeInvalid =>
      'Invalid authorization code; check it and try again';

  @override
  String get authCodeExpired =>
      'This authorization code has expired; generate a new one in the server admin page';

  @override
  String get authCodeDisabled =>
      'This authorization code was disabled; contact the server administrator';

  @override
  String get authCodeDeviceMismatch =>
      'This code is bound to another device and cannot be moved; ask the administrator for a new code for this device';

  @override
  String get authCodeRateLimited => 'Too many failed attempts; try again later';

  @override
  String get authCodeReplayed => 'Request expired or duplicated; please retry';

  @override
  String get authCodeReadOnly =>
      'This code is read-only and cannot edit server configuration';

  @override
  String get authCodeActivateSuccess => 'Authorization code activated';

  @override
  String get authCodeActivateFailed =>
      'Failed to activate the authorization code';

  @override
  String get authCodeServerTooOld =>
      'This server does not support the new authorization codes; upgrade the server first';

  @override
  String get settingsServerAuthCodeName => 'Code name';

  @override
  String get settingsServerAuthCodeExpiry => 'Expires';

  @override
  String get settingsServerAuthCodePermanent => 'Permanent';

  @override
  String get settingsServerAuthCodeScope => 'Scope';

  @override
  String get settingsServerAuthCodeScopeReadOnly => 'Read-only';

  @override
  String get settingsServerAuthCodeScopeReadWrite => 'Read/write';

  @override
  String get settingsServerAuthCodeActivating =>
      'Activating authorization code…';

  @override
  String get legacyAuthBannerTitle => 'Authorization system updated';

  @override
  String get legacyAuthBannerBody =>
      'Generate a new authorization code on the server to restore full server features (danmaku, intro/outro skip, previews).';

  @override
  String get legacyAuthPromptTitle => 'Authorization system updated';

  @override
  String get legacyAuthPromptBody =>
      'The legacy authorization code in use is now limited: danmaku, intro/outro detection and previews are turned off. Generate a new code in the server admin page and replace it in Settings to restore all features.';

  @override
  String get legacyAuthPromptDismiss => 'Later';

  @override
  String get legacyAuthPromptGoSettings => 'Open Settings';

  @override
  String get legacyAuthDeprecatingBannerTitle =>
      'Legacy authorization will be discontinued';

  @override
  String get legacyAuthDeprecatingBannerBody =>
      'The legacy authorization method you are using will be discontinued in a future version. Generate a new authorization code on the server admin page and replace it in settings as soon as possible.';

  @override
  String get legacyAuthDeprecatingPromptTitle =>
      'Legacy authorization will be discontinued';

  @override
  String get legacyAuthDeprecatingPromptBody =>
      'The legacy authorization method you are using will be discontinued in a future version. Generate a new authorization code on the server admin page and replace it in settings as soon as possible.';

  @override
  String get authCodeLegacyDisabled =>
      'Legacy authorization is disabled. Generate a new authorization code on the server admin page and replace it in settings.';

  @override
  String get settingsServerTest => 'Test';

  @override
  String get settingsServerTesting => 'Testing';

  @override
  String settingsServerTestSuccess(String version) {
    return 'Connected to the FlyNarwhal server. Server version: $version';
  }

  @override
  String settingsServerTestConnectFailed(String error) {
    return 'Could not connect to the FlyNarwhal server: $error';
  }

  @override
  String get settingsServerUnreachable =>
      'The FlyNarwhal server is unreachable';

  @override
  String settingsServerUpdateAvailable(String version) {
    return 'A new FlyNarwhal server version $version is available. Update the server from the fnOS app center. If no update is listed there yet, please wait for the server to pass review.';
  }

  @override
  String settingsServerVersionProbeFailed(String error) {
    return 'Could not fetch the FlyNarwhal server version: $error';
  }

  @override
  String get settingsPrivacySslTitle => 'Trusted SSL certificates';

  @override
  String get settingsPrivacySslCaption =>
      'Trust a server certificate when validation fails; manage them here';

  @override
  String settingsPrivacySslTrustedCount(String count) {
    return '$count trusted certificates';
  }

  @override
  String get settingsPrivacyManage => 'Manage';

  @override
  String get settingsPrivacyDescription =>
      'Manage trusted certificates and learn how device information is used.';

  @override
  String get settingsPrivacyStatementCaption =>
      'Learn how the app collects and uses hardware information';

  @override
  String get settingsPrivacyStatement => 'Privacy statement';

  @override
  String get settingsPrivacyStatementBody =>
      'To improve performance we collect some hardware information (such as CPU and GPU models) for reference. It is used only to optimize the software and does not involve personal privacy.';

  @override
  String get settingsPrivacyGitHubProxy => 'GitHub asset proxy';

  @override
  String get settingsPrivacyGitHubProxyCaption =>
      'Used only for installer downloads';

  @override
  String get settingsPrivacyProxyAddress => 'Proxy address';

  @override
  String get settingsAboutVersion => 'Current version';

  @override
  String get settingsAboutCheckUpdate => 'Check for updates';

  @override
  String get settingsAboutChangelog => 'Changelog';

  @override
  String get settingsAboutChangelogCaption =>
      'See what changed in each version';

  @override
  String get settingsAboutPrerelease => 'Receive pre-release updates';

  @override
  String get settingsAboutPrereleaseEarly => 'Early access';

  @override
  String get settingsAboutAutoDownload => 'Download updates automatically';

  @override
  String get settingsAboutAutoDownloadCaption =>
      'Download and verify an installer in the background when an update is found';

  @override
  String get settingsAboutOpen => 'On';

  @override
  String get settingsAboutClose => 'Off';

  @override
  String get settingsAboutExportLogs => 'Export error logs';

  @override
  String get settingsAboutExportLogsCaption =>
      'Export the last three days of error logs to help developers diagnose issues';

  @override
  String get settingsAboutExport => 'Export';

  @override
  String get settingsAboutExportError => 'Export failed';

  @override
  String get settingsAboutVersionLoading => 'Reading version information…';

  @override
  String get settingsAboutVersionUnavailable =>
      'Could not read version information';

  @override
  String get commonLoading => 'Loading';

  @override
  String get commonConfirm => 'OK';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonGotIt => 'Got it';

  @override
  String get commonUserInfoLoadFailed => 'Failed to load user info';

  @override
  String get commonUserInfoLoading => 'Loading user info…';

  @override
  String get shortcutsTitle => 'Keyboard shortcuts';

  @override
  String get shortcutsTabKeyboard => 'Keyboard';

  @override
  String get shortcutsTabPlayback => 'Playback';

  @override
  String get shortcutsTabHelp => 'Help';

  @override
  String get shortcutsRestoreDefaults => 'Restore defaults';

  @override
  String get shortcutsSearch => 'Search';

  @override
  String get shortcutsPrompt => 'Press a key or combination on the keyboard';

  @override
  String get sslTrustedTitle => 'Trusted SSL certificates';

  @override
  String get sslTrustedEmpty =>
      'No trusted certificates. When server certificate validation fails, you can choose \"Trust this certificate\" in the prompt.';

  @override
  String sslTrustedAddedAt(String time) {
    return 'Added: $time';
  }

  @override
  String get sslTrustedRemove => 'Remove';

  @override
  String get sslTrustedRemoveAll => 'Clear all';

  @override
  String get sslTrustedRemoveTitle => 'Remove trusted certificate';

  @override
  String sslTrustedRemoveBody(String host) {
    return 'After removal, the certificate for \"$host\" will be validated again on the next visit.';
  }

  @override
  String get sslTrustedClearTitle => 'Clear all trusted certificates';

  @override
  String get sslTrustedClearBody =>
      'After clearing, every server certificate will be validated again.';

  @override
  String get supportAuthorTitle => 'Support the author';

  @override
  String get supportAuthorBody =>
      'Your support keeps this project going. If you think this software is well made, please give it a Star ⭐, or you can tip the developer\'s blue big fat fish to keep her working harder. Thank you! (^_−)☆';

  @override
  String get supportAuthorIssues =>
      'The project admittedly still has plenty of room for improvement. If you hit a problem or a bug, feel free to open an Issue or a PR.';

  @override
  String get supportAuthorOpenRepo => 'Open the GitHub repository';

  @override
  String get supportAuthorLater => 'Maybe later';

  @override
  String get supportAuthorDonated => 'I\'ve Donated';

  @override
  String get donationThanks => 'Thank you, boss!';

  @override
  String get fontScaleSmall => 'Small';

  @override
  String get fontScaleMedium => 'Medium';

  @override
  String get fontScaleLarge => 'Large';

  @override
  String get filterTitle => 'Filter';

  @override
  String get filterReset => 'Reset';

  @override
  String get filterCollapse => 'Collapse';

  @override
  String get filterOptionAll => 'All';

  @override
  String get filterOptionMovie => 'Movie';

  @override
  String get filterOptionTv => 'TV series';

  @override
  String get filterOptionWatched => 'Watched';

  @override
  String get filterOptionUnwatched => 'Unwatched';

  @override
  String get filterOptionMatched => 'Matched';

  @override
  String get filterOptionUnmatched => 'Unmatched';

  @override
  String get filterOptionNfoMatched => 'NFO matched';

  @override
  String get filterOptionOthers => 'Others';

  @override
  String get filterOptionThisYear => 'This year';

  @override
  String filterOptionDecade(String decade) {
    return '${decade}s';
  }

  @override
  String get filterOptionDolbyVision => 'Dolby Vision';

  @override
  String get filterOptionDolbySurround => 'Dolby Surround';

  @override
  String get filterOptionDolbyAtmos => 'Dolby Atmos';

  @override
  String get filterOptionStereo => 'Stereo';

  @override
  String get filterRowMediaType => 'Media type';

  @override
  String get filterRowGenre => 'Genre';

  @override
  String get filterRowResolution => 'Resolution';

  @override
  String get filterRowColorRange => 'Dynamic range';

  @override
  String get filterRowAudioType => 'Audio';

  @override
  String get filterRowLocation => 'Country/Region';

  @override
  String get filterRowDecade => 'Release year';

  @override
  String get filterRowRecognitionStatus => 'Match status';

  @override
  String get filterRowWatched => 'Watched';

  @override
  String get mediaInfoTitle => 'File media info';

  @override
  String get mediaInfoEmpty => 'No data';

  @override
  String get mediaInfoSectionVideo => 'Video';

  @override
  String get mediaInfoSectionAudio => 'Audio';

  @override
  String get mediaInfoSectionSubtitle => 'Subtitles';

  @override
  String get mediaInfoFieldResolution => 'Resolution';

  @override
  String get mediaInfoFieldDynamicRange => 'Dynamic range';

  @override
  String get mediaInfoFieldCodec => 'Codec';

  @override
  String get mediaInfoFieldProfile => 'Profile';

  @override
  String get mediaInfoFieldLevel => 'Level';

  @override
  String get mediaInfoFieldFrameRate => 'Frame rate';

  @override
  String get mediaInfoFieldBitRate => 'Bit rate';

  @override
  String get mediaInfoFieldAspectRatio => 'Aspect ratio';

  @override
  String get mediaInfoFieldPixelFormat => 'Pixel format';

  @override
  String get mediaInfoFieldBitDepth => 'Bit depth';

  @override
  String get mediaInfoFieldColorSpace => 'Color space';

  @override
  String get mediaInfoFieldColorPrimaries => 'Color primaries';

  @override
  String get mediaInfoFieldColorTransfer => 'Color transfer';

  @override
  String get mediaInfoFieldReferenceFrames => 'Reference frames';

  @override
  String get mediaInfoFieldInterlaced => 'Interlaced';

  @override
  String get mediaInfoFieldLayout => 'Layout';

  @override
  String get mediaInfoFieldChannels => 'Channels';

  @override
  String get mediaInfoFieldSampleRate => 'Sample rate';

  @override
  String get mediaInfoFieldLanguage => 'Language';

  @override
  String get mediaInfoFieldDefault => 'Default';

  @override
  String get mediaInfoFieldForced => 'Forced';

  @override
  String get mediaInfoFieldExternal => 'External';

  @override
  String get mediaInfoYes => 'Yes';

  @override
  String get mediaInfoNo => 'No';

  @override
  String get subtitleUploadFileTypeName => 'Subtitle file';

  @override
  String get subtitleUploadSelect => 'Select';

  @override
  String get subtitleUploadAdded => 'Subtitles added';

  @override
  String get subtitleUploadFailed => 'Could not add the subtitles. Try again.';

  @override
  String subtitleUploadPartial(String count) {
    return 'Some subtitles were added; $count failed';
  }

  @override
  String subtitleUploadTooMany(String count) {
    return 'Select at most $count files';
  }

  @override
  String get subtitleUploadMissingUser =>
      'User info is missing; cannot restore the file picker state';

  @override
  String subtitleUploadPickerFailed(String error) {
    return 'Could not pick subtitle files: $error';
  }

  @override
  String subtitleUploadFormatSuffix(String formats) {
    return '$formats files';
  }

  @override
  String get captionBack => 'Back';

  @override
  String get captionRefresh => 'Refresh';

  @override
  String get captionToggleNav => 'Toggle navigation pane';

  @override
  String get captionAlwaysOnTop => 'Keep window on top';

  @override
  String get captionUnpin => 'Stop keeping on top';

  @override
  String get toastInfo => 'Info';

  @override
  String get toastSuccess => 'Success';

  @override
  String get toastWarning => 'Warning';

  @override
  String get toastError => 'Error';

  @override
  String get toastServerUrlRequired => 'Enter the FlyNarwhal server URL';

  @override
  String get toastServerAuthCodeRequired =>
      'Enter the FlyNarwhal server auth code';

  @override
  String get toastServerCredentialsRequired =>
      'Enter the FlyNarwhal server URL and auth code';

  @override
  String get sslPromptTitle => 'Certificate validation failed';

  @override
  String sslPromptBody(String host) {
    return 'Certificate validation failed for \"$host\". It may be expired, have a mismatched domain, or be self-signed.';
  }

  @override
  String sslPromptFingerprint(String fingerprint) {
    return 'Certificate fingerprint SHA-256: $fingerprint';
  }

  @override
  String get sslPromptQuestion =>
      'Continuing bypasses the security check. Continue anyway?';

  @override
  String get sslPromptTrustPersistent => 'Trust this certificate';

  @override
  String get sslPromptTrustOnce => 'Trust once';

  @override
  String get sslPromptCancel => 'Cancel';

  @override
  String get layoutTitle => 'Layout';

  @override
  String get layoutPosterWall => 'Poster wall';

  @override
  String get layoutVerticalPoster => 'Vertical posters';

  @override
  String get layoutBannerPoster => 'Banner posters';

  @override
  String get layoutList => 'List';

  @override
  String get castTitle => 'Cast & crew';

  @override
  String get castRoleDirector => 'Director';

  @override
  String get castRoleActor => 'Actor';

  @override
  String get castRoleWriter => 'Writer';

  @override
  String get castRoleProducer => 'Producer';

  @override
  String castCharacter(String role) {
    return 'as $role';
  }

  @override
  String get sortTitle => 'Title';

  @override
  String get sortAddedDate => 'Date added';

  @override
  String get sortReleaseYear => 'Release year';

  @override
  String get sortScore => 'Rating';

  @override
  String get sortAscending => 'Ascending';

  @override
  String get sortDescending => 'Descending';

  @override
  String get nasSubtitleStorageLocation => 'Video location';

  @override
  String get nasSubtitleSelectStorage => 'Choose a storage volume';

  @override
  String nasSubtitleTooMany(String count) {
    return 'Select at most $count files';
  }

  @override
  String get loadFailedTitle => 'Loading failed';

  @override
  String get loadFailedUnknown => 'Unknown error';

  @override
  String get loadFailedRetry => 'Retry';

  @override
  String get episodeViewCard => 'Switch to card view';

  @override
  String get episodeViewButton => 'Switch to numbered view';

  @override
  String get nasBrowserEmpty => 'Nothing here';

  @override
  String get actionPlay => 'Play';

  @override
  String get actionContinuePlay => 'Continue playing';

  @override
  String get actionFavoriteAdd => 'Add to favorites';

  @override
  String get actionFavoriteRemove => 'Remove from favorites';

  @override
  String get actionMarkWatched => 'Mark as watched';

  @override
  String get actionMarkUnwatched => 'Mark as unwatched';

  @override
  String get actionMore => 'More actions';

  @override
  String get actionMore2 => 'More';

  @override
  String get toastFavoriteAdded => 'Added to favorites';

  @override
  String get toastFavoriteRemoved => 'Removed from favorites';

  @override
  String get toastMarkedUnwatched => 'Marked as unwatched';

  @override
  String get toastMarkedWatched => 'Marked as watched';

  @override
  String get toastOperationFailed => 'Operation failed';

  @override
  String toastOperationFailedReason(String message) {
    return 'Operation failed: $message';
  }

  @override
  String get mediaInfoNoOverview => 'No overview available';

  @override
  String get mediaInfoNoInfo => 'No information';

  @override
  String get mediaInfoNoContent => 'No content';

  @override
  String get mediaInfoFileInfo => 'File info';

  @override
  String get mediaInfoFileLocation => 'File location';

  @override
  String get mediaInfoFileSize => 'File size';

  @override
  String get mediaInfoCreatedDate => 'Created';

  @override
  String get mediaInfoAddedDate => 'Added';

  @override
  String get mediaInfoStreamSection => 'Video/Audio info';

  @override
  String get linkLabel => 'Link:  ';

  @override
  String get imdbLinkLabel => 'IMDB link';

  @override
  String defaultSuffix(String title) {
    return '$title - Default';
  }

  @override
  String get actionViewAll => 'View all';

  @override
  String get movieDetailNotFound => 'Movie information not found';

  @override
  String get movieDetailDescriptionTitle => 'Movie overview';

  @override
  String get movieDetailEpisodeDescriptionTitle => 'Episode overview';

  @override
  String get movieDetailSubtitleAddTitle => 'Add subtitle';

  @override
  String get movieDetailSubtitleAlreadyAdded =>
      'This file is already added as a subtitle';

  @override
  String get movieDetailSubtitleAddFailed => 'Failed to add subtitle';

  @override
  String movieDetailSubtitleRetry(String error) {
    return 'Please try again later: $error';
  }

  @override
  String get movieDetailSubtitleSearchMissingFile =>
      'File information is missing; cannot search subtitles';

  @override
  String get movieDetailSubtitleUploadMissingFile =>
      'File information is missing; cannot upload subtitles';

  @override
  String get movieDetailSubtitleDownloadSuccess => 'Downloaded';

  @override
  String movieDetailSubtitleDownloadFailed(String error) {
    return 'Failed to download subtitle: $error';
  }

  @override
  String get movieDetailSubtitleTaskCreated => 'Subtitle download task created';

  @override
  String get movieDetailSubtitleTaskFailed =>
      'Failed to create subtitle download task; please retry';

  @override
  String get movieDetailSubtitleExternalSuffix => ' - External';

  @override
  String get movieDetailSubtitleDeleteTitle => 'Delete external subtitle';

  @override
  String movieDetailSubtitleDeleteConfirm(String name) {
    return 'Delete the external subtitle $name?';
  }

  @override
  String get movieDetailSubtitleDeleteSuccess => 'Subtitle deleted';

  @override
  String movieDetailSubtitleDeleteFailed(String error) {
    return 'Failed to delete subtitle: $error';
  }

  @override
  String get movieDetailSubtitleNone => 'No subtitles';

  @override
  String movieDetailSubtitleLanguageLabel(String language) {
    return '$language subtitles';
  }

  @override
  String get movieDetailAudioLabel => 'Audio';

  @override
  String movieDetailAudioLanguageLabel(String language) {
    return '$language audio';
  }

  @override
  String get movieDetailAudioStereo => 'Stereo';

  @override
  String movieDetailRemaining(String time) {
    return '$time left';
  }

  @override
  String movieDetailSmartAnalysisStatus(String status) {
    return 'Intro/outro detection status: $status';
  }

  @override
  String get movieDetailDolbyVision => 'Dolby Vision';

  @override
  String get movieDetailSubtitleLabel => 'Subtitles';

  @override
  String get tvDetailNotFound => 'TV series information not found';

  @override
  String get tvDetailSeasonNotFound => 'Season information not found';

  @override
  String get tvDetailDescriptionTitle => 'Series overview';

  @override
  String get tvDetailSmartAnalysis => 'Analyze intro/outro';

  @override
  String get tvDetailSeasonListTitle => 'Seasons';

  @override
  String tvDetailEpisodeNumber(String number) {
    return 'Episode $number';
  }

  @override
  String tvDetailSeasonNumber(String number) {
    return 'Season $number';
  }

  @override
  String tvDetailSeasonEpisodeNumbers(String season, String episode) {
    return 'Season $season Episode $episode';
  }

  @override
  String tvDetailEpisodeCount(String count) {
    return '$count episodes';
  }

  @override
  String get tvDetailEpisodeSectionTitle => 'Episodes';

  @override
  String get tvDetailSpecials => 'Specials';

  @override
  String get tvDetailUnknownSeason => 'Unknown season';

  @override
  String tvDetailSeasonTitleSummary(String title, String count) {
    return '$title · $count seasons';
  }

  @override
  String get tvDetailEpisodeNoneOverview => 'No episode overview';

  @override
  String tvDetailEpisodeRuntime(String minutes) {
    return '$minutes min';
  }

  @override
  String get tvDetailRuntimeUnknown => 'Unknown duration';

  @override
  String tvDetailScore(String score) {
    return '$score';
  }

  @override
  String get tvDetailPlayEpisode => 'Play this episode';

  @override
  String tvDetailSmartAnalysisStatus(String status) {
    return 'Smart analysis: $status';
  }

  @override
  String get tvDetailAnalysisFetching => 'Fetching';

  @override
  String get tvDetailAnalysisNotDetected => 'Not detected';

  @override
  String get tvDetailAnalysisFailed => 'Fetch failed';

  @override
  String get tvDetailAnalysisPreparing => 'Preparing';

  @override
  String get tvDetailAnalysisPending => 'Pending';

  @override
  String get tvDetailAnalysisInProgress => 'Analyzing';

  @override
  String get tvDetailAnalysisPartialSuccess => 'Partially succeeded';

  @override
  String get tvDetailAnalysisCompleted => 'Completed';

  @override
  String get tvDetailAnalysisStatusFailed => 'Failed';

  @override
  String get mediaTypeMovie => 'Movie';

  @override
  String get mediaTypeTv => 'TV show';

  @override
  String get mediaTypeDirectory => 'Folder';

  @override
  String get mediaTypeOther => 'Other';

  @override
  String get mediaTypeLive => 'Live TV';

  @override
  String get mediaTypeEpisode => 'Episode';

  @override
  String get mediaTypeSeason => 'Season';

  @override
  String mediaSeasonCount(String count) {
    return '$count seasons';
  }

  @override
  String mediaSeasonNumber(String number) {
    return 'Season $number';
  }

  @override
  String mediaEpisodeCount(String count) {
    return '$count episodes';
  }

  @override
  String mediaEpisodeDetail(String season, String episode) {
    return 'Season $season · Episode $episode';
  }

  @override
  String get cloudStorageBaiduPan => 'Baidu Netdisk';

  @override
  String get cloudStorageAliyunDrive => 'Aliyun Drive';

  @override
  String get cloudStorage115 => '115 Life';

  @override
  String get cloudStorageQuark => 'Quark Drive';

  @override
  String get cloudStorage123 => '123 Cloud Drive';

  @override
  String get loginRememberPassword => 'Remember password';

  @override
  String get loginWebViewInjectedPlaceholder => 'Login page';

  @override
  String get updateCurrentVersionLabel => 'Currently installed version';

  @override
  String get updateManualDownloadOpenFailed =>
      'Could not open the manual download page. Please try again later.';

  @override
  String get updateOpenLinkFailed =>
      'Could not open the link. Please try again later.';

  @override
  String updateBadgeSemanticLabel(String version) {
    return 'New version $version available. Open update details.';
  }

  @override
  String get updateDialogTitleChecking => 'Check for updates';

  @override
  String get updateDialogTitleAvailable => 'Update available';

  @override
  String get updateDialogTitleDownloading => 'Downloading update';

  @override
  String get updateDialogTitleDownloaded => 'Download complete';

  @override
  String get updateDialogTitleVerifying => 'Verifying update';

  @override
  String get updateDialogTitleReadyToInstall => 'Ready to install';

  @override
  String get updateDialogTitleInstalling => 'Starting installation';

  @override
  String get updateDialogTitleCheckFailed => 'Update check failed';

  @override
  String get updateDialogTitleDownloadFailed => 'Update download failed';

  @override
  String get updateDialogTitleVerificationFailed =>
      'Update verification failed';

  @override
  String get updateDialogTitleInstallFailed => 'Installation failed';

  @override
  String get updateDialogTitleAutomaticDownloadExhausted =>
      'Automatic download incomplete';

  @override
  String get updateDialogTitleNone => 'App update';

  @override
  String get updateActionCheckInBackground => 'Check in background';

  @override
  String get updateActionSkipVersion => 'Skip this version';

  @override
  String get updateActionLater => 'Later';

  @override
  String get updateActionDownload => 'Download update';

  @override
  String get updateActionDownloadInBackground => 'Download in background';

  @override
  String get updateActionCancelDownload => 'Cancel download';

  @override
  String get updateActionInstallLater => 'Install later';

  @override
  String get updateActionQuitAndInstall => 'Quit and install';

  @override
  String get updateActionRunInBackground => 'Run in background';

  @override
  String get updateActionRetryDownload => 'Download again';

  @override
  String get updateActionRetryInstall => 'Retry installation';

  @override
  String get updateActionManualDownload => 'Manual download';

  @override
  String get updateActionClose => 'Close';

  @override
  String get updateStatusCheckingMessage =>
      'Fetching update information from GitHub Releases…';

  @override
  String get updateStatusUpToDate => 'You are on the latest version.';

  @override
  String get updateStatusDownloadedMessage =>
      'The update has been downloaded. You can install it later or quit and install now.';

  @override
  String get updateStatusReadyMessage =>
      'A downloaded update is ready to install.';

  @override
  String get updateStatusVerifyingMessage =>
      'Verifying the update package securely, please wait…';

  @override
  String get updateStatusInstallingMessage =>
      'Launching the system installer. Do not repeat this action.';

  @override
  String get updateStatusIdleMessage => 'No update check has been run yet.';

  @override
  String updateVersionLine(String version, String current) {
    return 'Version $version (current $current)';
  }

  @override
  String updatePackageSize(String size) {
    return 'Package size $size';
  }

  @override
  String get updateReleaseNotesHeader => 'What\'s new';

  @override
  String get updateDownloadingPackage => 'Downloading update package';

  @override
  String updateDownloadedSize(String size) {
    return 'Downloaded $size';
  }

  @override
  String updateDownloadProgress(String received, String total) {
    return '$received / $total';
  }

  @override
  String get updateErrorRateLimited =>
      'The GitHub API rate limit was reached. It usually recovers automatically, so please try again later.';

  @override
  String get updateErrorVerificationFailed =>
      'The update package failed the security check. Please download it again.';

  @override
  String get updateErrorCheckFailed =>
      'Could not fetch update information. Check your network and try again.';

  @override
  String get updateErrorDownloadFailed =>
      'The update download did not finish. Please try again later.';

  @override
  String get updateErrorInstallFailed =>
      'Could not launch the system installer. Please try again later.';

  @override
  String get updateErrorAutomaticDownloadExhausted =>
      'The automatic download did not finish after several attempts. You can retry later or download manually from the release page.';

  @override
  String get updateErrorGeneric =>
      'The update did not complete. Please try again later.';

  @override
  String get updateMarkdownEmpty =>
      'No release notes were provided for this update.';

  @override
  String get updateMarkdownRemoteImageAlt => 'Remote image';

  @override
  String updateMarkdownRemoteImageBlocked(String alt) {
    return 'Remote image blocked: $alt';
  }

  @override
  String get updateMarkdownTruncatedSuffix =>
      '\n\nRelease notes were too long and have been truncated.';

  @override
  String get loginHostOrFnIdPlaceholder => 'Enter IP:Port, domain, or FN ID';

  @override
  String get loginHostValidationMessage => 'Enter a valid IP, domain, or FN ID';

  @override
  String get loginHostRequiredMessage => 'Enter IP, domain, or FN ID';

  @override
  String get loginUsernameRequiredMessage => 'Enter your username';

  @override
  String get loginPasswordRequiredMessage => 'Enter your password';

  @override
  String get loginWebViewInitFailed =>
      'The browser component failed to initialize. Please try again later.';

  @override
  String get loginHostPlaceholder => 'Enter IP, domain, or FN ID';

  @override
  String get loginPortPlaceholder => 'Port';

  @override
  String get loginUsernameLabel => 'Username';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginUseNasLogin => 'Sign in with NAS';

  @override
  String get loginHttpsSecureAccess => 'HTTPS secure access';

  @override
  String get loginNext => 'Next';

  @override
  String get loginSignIn => 'Sign in';

  @override
  String get loginVerifyingServer => 'Verifying server…';

  @override
  String get loginInvalidCredentials => 'Incorrect username or password';

  @override
  String loginServerHttpError(String status) {
    return 'The server returned an error (HTTP $status). Check the service status.';
  }

  @override
  String get loginSslCertificateFailed =>
      'SSL certificate verification failed. Check the HTTPS setting or the server certificate.';

  @override
  String get loginConnectionTimeout =>
      'Timed out connecting to the server. Check the server address or your network.';

  @override
  String get loginConnectionFailed =>
      'Could not connect to the server. Check the address, port, or network.';

  @override
  String get loginRequestCancelled => 'The sign-in request was cancelled.';

  @override
  String get loginFailedCheckServer =>
      'Sign-in failed. Check the server address or try again later.';

  @override
  String get loginFailedCheckNetwork =>
      'Sign-in failed. Check your network or server settings.';

  @override
  String get loginFailedTokenEmpty => 'Sign-in failed: empty token';

  @override
  String loginFailedWithError(String error) {
    return 'Sign-in failed: $error';
  }

  @override
  String get loginAuthFailed => 'Authentication failed';

  @override
  String get loginAccessCodeInvalid => 'Incorrect access code';

  @override
  String get loginAccessCodeTitle => 'Enter access code';

  @override
  String get loginAccessCodeHint =>
      'This server requires an access code to continue.';

  @override
  String get loginFnIdEmpty => 'FN ID cannot be empty';

  @override
  String get loginHistoryTitle => 'Login history';

  @override
  String get loginHistoryEmpty => 'No history yet';

  @override
  String get homeRetryLoad => 'Failed to load. Click to retry';

  @override
  String get homeTitle => 'Home';

  @override
  String get homeContinueWatching => 'Continue watching';

  @override
  String get homeMediaLibrary => 'Media library';

  @override
  String get homeContinueRemoved => 'Removed from Continue watching';

  @override
  String get homeContinueRemoveFailed => 'Failed to remove';

  @override
  String homeContinueRemoveError(String error) {
    return 'Failed to remove: $error';
  }

  @override
  String homeDeleteDialogTitle(String title) {
    return 'Delete \"$title\"';
  }

  @override
  String get homeDeleteDialogBody =>
      'After removing it from the library, the selected video files will no longer be scanned into this library. Choose whether to also delete the associated video files.';

  @override
  String get homeDeleteRemoveAndDeleteFile => 'Remove and delete files';

  @override
  String get homeDeleteRemoveOnly => 'Remove only';

  @override
  String get homeDeleted => 'Deleted';

  @override
  String get homeDeleteFailed => 'Delete failed';

  @override
  String homeDeleteFailedWithError(String error) {
    return 'Delete failed: $error';
  }

  @override
  String get homeFavoriteRemoved => 'Removed from favorites';

  @override
  String get homeFavorited => 'Added to favorites';

  @override
  String get homeMarkedUnwatched => 'Marked as unwatched';

  @override
  String get homeMarkedWatched => 'Marked as watched';

  @override
  String get homeActionFailed => 'Operation failed';

  @override
  String homeActionFailedWithError(String error) {
    return 'Operation failed: $error';
  }

  @override
  String get homeMenuRemoveFromContinue => 'Remove from Continue watching';

  @override
  String get homeMenuResume => 'Resume playback';

  @override
  String get homeMenuRestart => 'Play from the beginning';

  @override
  String get homeMenuDeleteVideo => 'Delete video';

  @override
  String get searchPlaceholder => 'Search titles or actors';

  @override
  String get searchTabAll => 'All';

  @override
  String get searchTabMovie => 'Movies';

  @override
  String get searchTabTv => 'TV series';

  @override
  String get searchTabLiveChannel => 'Live channels';

  @override
  String get searchTabPerson => 'People';

  @override
  String get searchTabOther => 'Other';

  @override
  String get searchNoResults => 'No results found';

  @override
  String get searchEnterKeyword => 'Type a keyword to search';

  @override
  String searchWorkCount(String count) {
    return '$count works';
  }

  @override
  String get searchScoreSuffix => 'pts';

  @override
  String searchEpisodeCount(String count) {
    return '$count episodes';
  }

  @override
  String get personNoData => 'No data';

  @override
  String get personSectionActor => 'As actor';

  @override
  String get personSectionDirector => 'As director';

  @override
  String get personSectionWriter => 'As writer';

  @override
  String get personSectionProducer => 'As producer';

  @override
  String get personMore => 'More';

  @override
  String get personBiographyTitle => 'Biography';

  @override
  String get commonDelete => 'Delete';

  @override
  String get forgotPasswordTitle => 'Forgot password?';

  @override
  String get storageExternal => 'External storage';

  @override
  String get storageRemoteMount => 'Remote mount';

  @override
  String storageVolumeName(String number) {
    return 'Volume $number';
  }

  @override
  String durationHoursMinutes(String hours, String minutes) {
    return '$hours h $minutes min';
  }

  @override
  String durationHours(String hours) {
    return '$hours h';
  }

  @override
  String durationMinutesSeconds(String minutes, String seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String durationMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get durationZeroMinutes => '0 min';

  @override
  String authDirUserFiles(String username) {
    return '$username\'s files';
  }

  @override
  String authDirUnknownUser(String uid) {
    return 'User $uid';
  }

  @override
  String get authDirNone => 'None';

  @override
  String get authDirUnknown => 'Unknown';

  @override
  String get mediaStreamAudio => 'Audio';

  @override
  String get mediaStreamVideo => 'Video';

  @override
  String get mediaStreamSubtitle => 'Subtitle';

  @override
  String get forgotPasswordBody =>
      '1. If you are a NAS user, try signing in with your NAS account.\n2. Otherwise, contact an administrator to reset your password.';

  @override
  String tvDetailEpisodeNumberTitle(String number, String title) {
    return 'Episode $number $title';
  }

  @override
  String get movieDetailSubtitleDefaultSuffix => ' - Default';

  @override
  String get timeJustNow => 'Just now';

  @override
  String timeMinutesAgo(String count) {
    return '$count min ago';
  }

  @override
  String timeHoursAgo(String count) {
    return '$count h ago';
  }

  @override
  String timeDaysAgo(String count) {
    return '$count d ago';
  }

  @override
  String timeWeeksAgo(String count) {
    return '$count wk ago';
  }

  @override
  String timeMonthsAgo(String count) {
    return '$count mo ago';
  }

  @override
  String timeYearsAgo(String count) {
    return '$count y ago';
  }

  @override
  String get updateNotesEmpty => 'No release notes.';

  @override
  String updateNotesTruncated(String url) {
    return '\n\n> Release notes were truncated. See the [Release page]($url) for the full content.';
  }

  @override
  String get navCategories => 'Categories';

  @override
  String get navFavorites => 'Favorites';

  @override
  String get navNoMediaLibrary => 'No media library';

  @override
  String get folderFallbackName => 'Folder';

  @override
  String get folderRescrap => 'Re-identify';

  @override
  String get folderRescrapStarted => 'Re-identification started';

  @override
  String get folderRescrapFailed => 'Re-identification failed';

  @override
  String folderRescrapFailedWithError(String error) {
    return 'Re-identification failed: $error';
  }

  @override
  String get metadataRequired => 'Enter a title.';

  @override
  String get metadataDecimal => 'Use at most one decimal place.';

  @override
  String get metadataRange => 'Enter a rating from 0.1 to 10.';

  @override
  String get metadataCreateGenre => 'Create genre: ';

  @override
  String get metadataClear => 'Clear';

  @override
  String get metadataFutureDate => 'Date cannot be in the future.';

  @override
  String get metadataEdit => 'Edit metadata';

  @override
  String get metadataLock => 'Lock all metadata';

  @override
  String get metadataTitle => 'Title';

  @override
  String get metadataOverview => 'Overview';

  @override
  String get metadataRating => 'Rating';

  @override
  String get metadataAir => 'Release date';

  @override
  String get metadataFirst => 'First air date';

  @override
  String get metadataLast => 'Last air date';

  @override
  String get metadataCountry => 'Country/region';

  @override
  String get metadataClassification => 'Content rating';

  @override
  String get metadataCast => 'Cast and crew';

  @override
  String get metadataSaved => 'Saved';

  @override
  String get metadataInvalid =>
      'Enter a title. Leave rating empty or use 0.1–10 with at most one decimal place.';

  @override
  String get metadataInvalidDate => 'Check the date format and order.';

  @override
  String get metadataRefresh => 'Refresh';

  @override
  String get metadataMethod => 'Choose a refresh method:';

  @override
  String get metadataReplace => 'Replace all metadata';

  @override
  String get metadataMissing => 'Fill missing metadata only';

  @override
  String get metadataStarted => 'Refreshing metadata. Reload the page later.';

  @override
  String get metadataDescription =>
      'This updates media information, posters and other images, and subtitles. Each item can only be refreshed once every 10 minutes.';

  @override
  String get personMetadataDescription =>
      'This updates the person\'s information, profile image and other images. Each person can only be refreshed once every 10 minutes.';

  @override
  String get metadataProfile => 'Profile';

  @override
  String get metadataPersonName => 'Name';

  @override
  String get metadataPersonNameRequired => 'Cannot be empty';

  @override
  String get metadataPersonNamePlaceholder => 'Enter a name';

  @override
  String get personFavoriteToastAdded => 'Added to favorites';

  @override
  String get personFavoriteToastRemoved => 'Removed from favorites';

  @override
  String get folderRefreshMetadata => 'Refresh metadata';

  @override
  String get folderRefreshMetadataStarted => 'Metadata refresh started';

  @override
  String get folderRefreshMetadataFailed => 'Metadata refresh failed';

  @override
  String folderRefreshMetadataFailedWithError(String error) {
    return 'Metadata refresh failed: $error';
  }

  @override
  String get folderThisFolder => 'this folder';

  @override
  String get folderDeleteConfirmTitle => 'Delete';

  @override
  String folderDeleteConfirmBody(String title) {
    return 'Remove \"$title\" from the media library?\nOnly the media library entry is removed; files on disk are kept.';
  }

  @override
  String folderDeleteFailedWithError(String error) {
    return 'Delete failed: $error';
  }

  @override
  String folderItemCount(String count) {
    return '$count items in total';
  }

  @override
  String get favoritesTabSingleEpisode => 'Episode';

  @override
  String get serverUpdateGetVersionFailed => 'Failed to get the server version';

  @override
  String get serverUpdateCheckFailed => 'Server update check failed';

  @override
  String serverUpdateCheckFailedWithError(String error) {
    return 'Server update check failed: $error';
  }

  @override
  String get serverUpdatePackageNotFound => 'Server update package not found';

  @override
  String get serverUpdateAssetMissing =>
      'Server update package asset is missing';

  @override
  String get serverUpdateStarting => 'Starting server update...';

  @override
  String get serverUpdateFailed => 'Server update failed';

  @override
  String serverUpdateFailedWithError(String error) {
    return 'Server update failed: $error';
  }

  @override
  String get serverUpdateWaitingRestart =>
      'Waiting for the server to restart...';

  @override
  String serverUpdateSucceeded(String version) {
    return 'Server updated to $version';
  }

  @override
  String get serverUpdateTimeout =>
      'Server update timed out; check the server logs';

  @override
  String get connectionTestInvalidUrl => 'Invalid FlyNarwhal server address';

  @override
  String get connectionTestNoVersion => 'FlyNarwhal server returned no version';

  @override
  String get smartAnalysisQueued => 'Added to the analysis queue';

  @override
  String get smartAnalysisSubmitted => 'Analysis request submitted';

  @override
  String smartAnalysisFailedSeasons(String seasons) {
    return 'Failed seasons: $seasons';
  }

  @override
  String get smartAnalysisSubmitFailed =>
      'Failed to submit the analysis request';

  @override
  String get shortcutFocusSearch => 'Focus the search box';

  @override
  String get shortcutTogglePlayPause => 'Play/Pause';

  @override
  String get shortcutMute => 'Mute/Unmute';

  @override
  String get shortcutSeekBackward => 'Rewind 10 seconds';

  @override
  String get shortcutSeekForward => 'Forward 10 seconds';

  @override
  String get shortcutVolumeUp => 'Volume up';

  @override
  String get shortcutVolumeDown => 'Volume down';

  @override
  String get shortcutToggleFullscreen => 'Enter fullscreen';

  @override
  String get shortcutExitFullscreen => 'Exit fullscreen';

  @override
  String get shortcutSearchNext => 'Next search result';

  @override
  String get shortcutSearchPrev => 'Previous search result';

  @override
  String get shortcutSearchSelect => 'Select search result';

  @override
  String get shortcutSearchSwitchTab => 'Switch search category';

  @override
  String get shortcutSearchExit => 'Exit search';

  @override
  String get playerSubtitleExternalSuffix => ' - External';

  @override
  String get playerSubtitleDefaultSuffix => ' - Default';

  @override
  String playerVolumeLabel(String value) {
    return 'Volume: $value%';
  }

  @override
  String playerVolumeUnmuteLabel(String value) {
    return 'Unmuted: $value%';
  }

  @override
  String get playerVolumeMute => 'Mute';

  @override
  String get playerSeekRewindTo => 'Rewind to';

  @override
  String get playerSeekForwardTo => 'Fast-forward to';

  @override
  String playerSeekTimeToast(String label, String time) {
    return '$label: $time';
  }

  @override
  String get playerForceH264Disabled => 'This video is already H.264';

  @override
  String get playerForceSdrDisabled => 'This video is already SDR';

  @override
  String get playerCloudModeDirect => 'Netdisk direct link';

  @override
  String get playerCloudModeNasProxy => 'NAS proxy';

  @override
  String playerCloudModeSwitchedToast(String label) {
    return 'Playback mode switched to $label';
  }

  @override
  String get playerCloudProxyFailedFallbackDirect =>
      'NAS proxy playback failed, switching to netdisk direct link';

  @override
  String get playerInfoMissingSearchSubtitle =>
      'Current file info is missing; cannot search subtitles';

  @override
  String get playerInfoMissingAddNasSubtitle =>
      'Current file info is missing; cannot add a NAS subtitle';

  @override
  String get playerInfoMissingUploadSubtitle =>
      'Current file info is missing; cannot upload a subtitle';

  @override
  String get playerSubtitleDeleteTitle => 'Delete external subtitle';

  @override
  String playerSubtitleDeleteConfirm(String displayName) {
    return 'Delete the external subtitle $displayName?';
  }

  @override
  String get playerSubtitleDeleteSuccess => 'Subtitle deleted';

  @override
  String playerSubtitleDeleteFailed(String error) {
    return 'Failed to delete subtitle: $error';
  }

  @override
  String get playerSubtitleAddNasTitle => 'Add NAS subtitle file';

  @override
  String get playerSubtitleAddNasSuccess => 'NAS subtitle added';

  @override
  String get playerSubtitleAlreadyMarked =>
      'This file has already been added as a subtitle';

  @override
  String playerSubtitleAddNasFailed(String error) {
    return 'Failed to add NAS subtitle: $error';
  }

  @override
  String get playerSubtitleDownloadSuccess => 'Downloaded';

  @override
  String playerSubtitleDownloadFailed(String error) {
    return 'Failed to download subtitle: $error';
  }

  @override
  String get playerSubtitleTaskCreated => 'Subtitle download task created';

  @override
  String get playerSubtitleTaskFailed =>
      'Failed to create subtitle download task; please retry';

  @override
  String playerSubtitleSwitchFailed(String error) {
    return 'Failed to switch subtitle: $error';
  }

  @override
  String playerSwitchOriginalQualityFailed(String error) {
    return 'Failed to switch to original quality: $error';
  }

  @override
  String playerLoadFailed(String error) {
    return 'Load failed: $error';
  }

  @override
  String playerToggleFullscreenFailed(String error) {
    return 'Failed to toggle fullscreen: $error';
  }

  @override
  String playerSwitchPlaybackSettingsFailed(String error) {
    return 'Failed to switch playback settings: $error';
  }

  @override
  String get playerNotReady => 'The player is not ready yet';

  @override
  String playerEnterPipFailed(String error) {
    return 'Failed to enter picture-in-picture: $error';
  }

  @override
  String playerExitPipFailed(String error) {
    return 'Failed to exit picture-in-picture: $error';
  }

  @override
  String playerSwitchQualityFailed(String error) {
    return 'Failed to switch quality: $error';
  }

  @override
  String playerSwitchPlayModeFailed(String error) {
    return 'Failed to switch playback mode: $error';
  }

  @override
  String playerSwitchAudioFailed(String error) {
    return 'Failed to switch audio: $error';
  }

  @override
  String playerSubtitleSwitchingTo(String language) {
    return 'Switching subtitle to: $language';
  }

  @override
  String playerSubtitleSwitchingToFormat(String language, String format) {
    return 'Switching subtitle to: $language $format';
  }

  @override
  String get playerClose => 'Close';

  @override
  String get playerBack => 'Back';

  @override
  String get playerRewindTenSeconds => 'Rewind 10 seconds';

  @override
  String get playerForwardTenSeconds => 'Forward 10 seconds';

  @override
  String get playerPlayPause => 'Play/Pause';

  @override
  String get playerPip => 'Picture-in-picture';

  @override
  String get playerExitPip => 'Exit picture-in-picture';

  @override
  String get playerDanmakuClose => 'Hide danmaku';

  @override
  String get playerDanmakuOpen => 'Show danmaku';

  @override
  String get playerPlaybackDetailsTooltip => 'Playback details';

  @override
  String get playerSkipConfigSaved => 'Saved';

  @override
  String playerSkipConfigSaveFailed(String error) {
    return 'Failed to save: $error';
  }

  @override
  String get playerDanmakuRequestFailed =>
      'Danmaku API request failed; please check the FlyNarwhal server configuration';

  @override
  String get playerSmartSkipRequestFailed =>
      'Smart intro/credits API request failed; please check the FlyNarwhal server configuration';

  @override
  String playerFeatureComingSoon(String feature) {
    return '$feature is not available yet';
  }

  @override
  String get playerPlayErrorRetrySwitch =>
      'Playback error, please try switching lines';

  @override
  String get playerNoPlayableLine =>
      'This channel has no available playback line';

  @override
  String get playerLoadFailedBackRetry =>
      'Load failed, please go back and retry';

  @override
  String get playerPlayFailedSwitchLine =>
      'Playback failed, please try switching lines';

  @override
  String get playerLive => 'LIVE';

  @override
  String get playerPause => 'Pause';

  @override
  String get playerPlay => 'Play';

  @override
  String get playerDanmakuSettingsTooltip => 'Danmaku settings';

  @override
  String get playerDanmakuSettingsTitle => 'Danmaku settings';

  @override
  String get playerDanmakuAdvancedSettings => 'Advanced settings';

  @override
  String playerDanmakuDisplayArea(String value) {
    return 'Display area $value%';
  }

  @override
  String playerDanmakuOpacity(String value) {
    return 'Opacity $value%';
  }

  @override
  String playerDanmakuFontSize(String value) {
    return 'Font size $value%';
  }

  @override
  String playerDanmakuSpeed(String value) {
    return 'Speed $value';
  }

  @override
  String get playerDanmakuSpeedVerySlow => 'Very slow';

  @override
  String get playerDanmakuSpeedSlow => 'Slow';

  @override
  String get playerDanmakuSpeedNormal => 'Normal';

  @override
  String get playerDanmakuSpeedFast => 'Fast';

  @override
  String get playerDanmakuSpeedVeryFast => 'Very fast';

  @override
  String get playerDanmakuSyncPlaybackSpeed =>
      'Sync danmaku speed with playback rate';

  @override
  String get playerDanmakuShowDebugInfo => 'Show danmaku debug info';

  @override
  String get playerStrmDirectPlaying => 'Playing STRM file via direct link';

  @override
  String get playerCloudModeDirectDescription => 'Faster, saves bandwidth';

  @override
  String get playerCloudModeNasProxyDescription =>
      'Try switching when color or audio is abnormal';

  @override
  String get playerCloudPlayRecommend => 'Recommended';

  @override
  String get playerCloudPlayingNotice =>
      'Playing a file on the netdisk. Playback speed and quality depend on the netdisk provider\'s rules.';

  @override
  String get playerCloudSwitchNotice =>
      'If playback is abnormal, try switching the play mode.';

  @override
  String get playerPlayModeLabel => 'Play Mode';

  @override
  String get playerCloudFallbackName => 'Netdisk';

  @override
  String get playerCloudPlayErrorTitle => 'Sorry, playback failed';

  @override
  String get playerCloudSwitchQuality => 'Play another quality';

  @override
  String get playerCloudSwitchToProxy => 'Switch to NAS proxy playback';

  @override
  String get playerStrmPlaybackErrorHint =>
      'STRM direct playback failed. Possible causes: the netdisk mount is disconnected, netdisk risk control was triggered, netdisk restrictions on non-members, or the browser does not support this file type.';

  @override
  String get playerChannelLineFallback => 'Line';

  @override
  String get playerSubtitleAddDialogTitle => 'Add Subtitle';

  @override
  String get playerSubtitleSearchSortHint => 'Sorted by relevance:';

  @override
  String get playerSubtitleSearchNoResults => 'No matching subtitles found';

  @override
  String playerSubtitleSearchDownloadCount(String count) {
    return 'Downloads $count';
  }

  @override
  String get playerSubtitleSearchDownloading => 'Downloading';

  @override
  String get playerSubtitleSearchDownloadDone => 'Downloaded';

  @override
  String get playerSubtitleSearchDownload => 'Download Subtitle';

  @override
  String get playerSubtitleDownloadSimilarForEpisodes =>
      'Download similar subtitles for other episodes';

  @override
  String get playerSubtitleLanguageSimplifiedChinese => 'Simplified Chinese';

  @override
  String get playerSubtitleLanguageEnglish => 'English';

  @override
  String get playerSubtitleAdjust => 'Adjust Subtitle';

  @override
  String get playerSubtitleReset => 'Reset';

  @override
  String get playerSubtitleOffset => 'Offset';

  @override
  String get playerSubtitleOffsetMin => '-5s';

  @override
  String get playerSubtitleOffsetMax => '+5s';

  @override
  String get playerSubtitleSecondsSuffix => 's';

  @override
  String get playerSubtitlePosition => 'Position';

  @override
  String get playerSubtitlePositionBottom => 'Bottom';

  @override
  String get playerSubtitlePositionTop => 'Top';

  @override
  String get playerSubtitlePositionLockedHint =>
      'This subtitle is a danmaku/effect subtitle (with positioning tags); position adjustment is unavailable.';

  @override
  String get playerSubtitleFontSize => 'Font Size';

  @override
  String get playerSubtitleFontSizeMin => 'Min';

  @override
  String get playerSubtitleFontSizeMax => 'Max';

  @override
  String get playerSubtitlePanelTitle => 'Subtitles';

  @override
  String get playerSubtitleAdjustButton => 'Adjust';

  @override
  String get playerSubtitleAddButton => 'Add';

  @override
  String get playerSubtitleOff => 'Off';

  @override
  String get playerSubtitleSearchMenu => 'Search Subtitles';

  @override
  String get playerSubtitleAddNasFile => 'Add NAS Subtitle File';

  @override
  String get playerSubtitleAddLocalFile => 'Add Computer Subtitle File';

  @override
  String get playerSubtitleDirectLinkMissingTitle =>
      'Built-in subtitles missing in direct-link playback';

  @override
  String get playerSubtitleDirectLinkMissingContent =>
      'Due to cloud storage restrictions, the built-in subtitle list may be unavailable during direct-link transcoded playback. To switch built-in subtitles, change the playback mode to \"NAS proxy playback\".';

  @override
  String get playerDetailSeparator => ':';

  @override
  String get playerPlayType => 'Play type';

  @override
  String get playerPlayTypeStrmDirect => 'STRM direct playback';

  @override
  String get playerPlayTypeTranscode => 'Transcode playback';

  @override
  String get playerPlayTypeDirect => 'Direct playback';

  @override
  String get playerTranscodeReason => 'Transcode reason';

  @override
  String get playerTranscodeReasonSeparator => '; ';

  @override
  String get playerPlaybackInfo => 'Playback info';

  @override
  String get playerMediaSourceInfo => 'Media source info';

  @override
  String get playerContainerFormat => 'Container';

  @override
  String get playerBufferDuration => 'Buffer duration';

  @override
  String get playerAudioCodec => 'Audio codec';

  @override
  String get playerGpuEnabled => 'GPU enabled';

  @override
  String get playerDecodeMethod => 'Decode method';

  @override
  String get playerEncodeMethod => 'Encode method';

  @override
  String get playerTranscodeFrameRate => 'Transcode frame rate';

  @override
  String get playerDroppedFrames => 'Dropped frames';

  @override
  String get playerCorruptedFrames => 'Corrupted frames';

  @override
  String get playerCodec => 'Codec';

  @override
  String get playerDynamicRange => 'Dynamic range';

  @override
  String get playerFullscreenEnter => 'Enter fullscreen';

  @override
  String get playerFullscreenExit => 'Exit fullscreen';

  @override
  String get playerNextVideo => 'Next video';

  @override
  String playerEpisodeNumber(String number) {
    return 'Episode $number';
  }

  @override
  String get playerReplay => 'Replay';

  @override
  String get playerUndo => 'Undo';

  @override
  String get playerSkipIntroAutoSkipped => 'Intro automatically skipped';

  @override
  String playerSkipOutroInSeconds(int seconds) {
    return 'Skipping outro in ${seconds}s';
  }

  @override
  String playerSkipOutroNextEpisodeInSeconds(int seconds) {
    return 'Playing next episode in ${seconds}s';
  }

  @override
  String playerSkipOutroEndInSeconds(int seconds) {
    return 'Ending playback in ${seconds}s';
  }

  @override
  String get playerUnknown => 'Unknown';

  @override
  String playerAudioDefaultSuffix(String language) {
    return '$language - Default';
  }

  @override
  String get playerSettingsWindowAspectRatioFollowVideo => 'Follow video';

  @override
  String get playerSettingsWindowAspectRatioFree => 'Free';

  @override
  String get playerSettingsAspectRatioDefault => 'Default';

  @override
  String get playerSettingsAdvanced => 'Advanced';

  @override
  String get playerSettingsAutoNext => 'Auto next';

  @override
  String get playerSettingsSkipIntroOutro => 'Skip intro/outro';

  @override
  String get playerSettingsWindowRatio => 'Window ratio';

  @override
  String get playerSettingsAspectRatio => 'Aspect ratio';

  @override
  String get playerSettingsClientDecodeMode => 'Client decode mode';

  @override
  String get playerSettingsAudio => 'Audio';

  @override
  String get playerSettingsAudioPassthrough => 'Audio passthrough';

  @override
  String get playerSettingsAudioPassthroughTitle => 'Audio passthrough';

  @override
  String get playerSettingsAudioPassthroughDescription =>
      'Send compressed audio (AC3/DTS/EAC3/TrueHD) as-is to an HDMI/S-PDIF receiver to decode. Applies only to original audio in direct-link playback; transcoded audio falls back to local decoding.';

  @override
  String get playerSettingsAudioOutputDevice => 'Output device';

  @override
  String get playerSettingsAudioOutputDeviceAuto => 'Auto (default)';

  @override
  String get playerSettingsAudioOutputDeviceEmpty =>
      'No audio output devices detected';

  @override
  String get playerSettingsAdvancedTitle => 'Advanced settings';

  @override
  String get playerSettingsHevcToH264 => 'Convert HEVC to H.264';

  @override
  String get playerSettingsHevcToH264Description =>
      'Try enabling it when playback has audio but no video.';

  @override
  String get playerSettingsForceSdr => 'Force tone mapping to SDR';

  @override
  String get playerSettingsForceSdrDescription =>
      'Try enabling it when the image looks too dark; for devices that do not support HDR.';

  @override
  String get playerSettingsQuarkCdnSegment => 'Quark CDN segment direct link';

  @override
  String get playerSettingsQuarkCdnSegmentDescription =>
      'When on, prefetches the Quark netdisk direct stream by segment; when off, uses the original direct link method.';

  @override
  String get playerSettingsSmartSkip => 'Smart skip';

  @override
  String get playerSettingsSkipIntroOutroBoth => 'Skip intro and outro';

  @override
  String get playerSettingsIntroConfigured => 'Intro set';

  @override
  String get playerSettingsOutroConfigured => 'Outro set';

  @override
  String get playerSettingsNotSet => 'Not set';

  @override
  String playerSettingsSkipScope(String title, String season) {
    return 'Applies to: $title Season $season';
  }

  @override
  String get playerSettingsSmartSkipIntroOutro => 'Smart skip intro/outro';

  @override
  String get playerSettingsIntroDuration => 'Intro duration';

  @override
  String get playerSettingsOutroDuration => 'Outro duration';

  @override
  String playerSettingsSetOutroToRemaining(String time) {
    return 'Set outro to the current remaining time $time';
  }

  @override
  String playerSettingsSetIntroToCurrent(String time) {
    return 'Set intro to the current time $time';
  }

  @override
  String get playerSettingsTenMinutes => '10 minutes';

  @override
  String get playerSettingsSliderStart => 'Start';

  @override
  String get playerSettingsSliderEnd => 'End';

  @override
  String get playerSettingsDecodeAutoTip =>
      'Automatically selects hardware decoding and falls back to software decoding on failure. Recommended.';

  @override
  String get playerSettingsDecodeSoftwareTip =>
      'Forces software decoding; best compatibility and a fallback when hardware decoding shows artifacts or a black screen.';

  @override
  String get playerSettingsDecodeCopyTip =>
      'Hardware decoding with frames copied back to memory; works with all filters, danmaku and screenshot features at a slight CPU cost.';

  @override
  String get playerSettingsSoftwareDecode => 'Software decoding';

  @override
  String get playerSettingsCopyBackMode => 'Copy-back mode';

  @override
  String get playerSettingsSpecifyHwdec => 'Specify hardware decoder';

  @override
  String get playerSettingsNoHwdecAvailable =>
      'No usable hardware decoder was detected';

  @override
  String get playerQualityTitle => 'Video quality';

  @override
  String get playerQualityOriginal => 'Original';

  @override
  String get playerQualityCustom => 'Custom';

  @override
  String get playerQualityCustomTitle => 'Custom video quality';

  @override
  String get playerQualityDirectUnsupported =>
      'This quality is not yet supported for direct-link playback';

  @override
  String get playerQualityLowRiskHint =>
      'This option carries a relatively lower risk-control chance; choosing it first is recommended';

  @override
  String get playerQualityOriginalNoAudioHint =>
      'Original quality may have no sound via direct link';

  @override
  String get playerQualityOriginalNoAudioTooltip =>
      'Because the player has limited support for audio codec formats, the original quality may have no sound in direct-link playback. Try switching the playback mode to “NAS proxy”.';

  @override
  String get playerSpeedLabel => 'Speed';

  @override
  String get playerSettingsAuto => 'Auto';

  @override
  String get playerTranscodeReasonLowerQuality =>
      'Lower quality per video quality setting';

  @override
  String get playerTranscodeReasonSubtitleBurn => 'Subtitle burn-in';

  @override
  String get playerTranscodeReasonSubtitleToVtt =>
      'Subtitle converted to vtt segments';

  @override
  String get playerTranscodeReasonVideoFormat => 'Video format conversion';

  @override
  String get playerTranscodeReasonAudioFormat => 'Audio format conversion';

  @override
  String get playerTranscodeReasonToneMapping => 'Tone mapping';

  @override
  String get playerDecodeMethodSoftware => 'Software decoding';

  @override
  String get playerDecodeMethodQsv => 'QSV decoding';

  @override
  String get playerDecodeMethodVaapi => 'VAAPI decoding';

  @override
  String get playerDecodeMethodNvdec => 'NVDEC decoding';

  @override
  String get playerDecodeMethodRkmpp => 'RKMPP decoding';

  @override
  String get playerEncodeMethodSoftware => 'Software encoding';

  @override
  String get playerEncodeMethodQsv => 'QSV encoding';

  @override
  String get playerEncodeMethodQsvLowPower => 'QSV low-power encoding';

  @override
  String get playerEncodeMethodVaapi => 'VAAPI encoding';

  @override
  String get playerEncodeMethodNvenc => 'NVENC encoding';

  @override
  String get playerEncodeMethodRkmpp => 'RKMPP encoding';

  @override
  String get smartAnalysisQueuedLoading => 'Intro/outro analysis submitted';

  @override
  String get smartAnalysisCloudOrStrmRejected =>
      'Smart intro/outro analysis is unavailable for netdisk or STRM videos';

  @override
  String get playerSkipSegmentIntro => 'intro';

  @override
  String get playerSkipSegmentRecap => 'recap';

  @override
  String get playerSkipSegmentOutro => 'outro';

  @override
  String get playerSkipSegmentPreview => 'next-episode preview';

  @override
  String get playerSkipSegmentCommercial => 'advertisement';

  @override
  String get playerSkipSegmentGeneric => 'segment';

  @override
  String playerSkipSegmentJoined(String parts) {
    return '$parts';
  }

  @override
  String playerSkipSegmentInSeconds(String seconds, String subject) {
    return 'Skipping $subject in ${seconds}s';
  }

  @override
  String playerSkipAutoSkipped(String subject) {
    return 'Automatically skipped $subject';
  }

  @override
  String get playerSettingsSkipRecap => 'Skip recaps';

  @override
  String get playerSettingsSkipPreview => 'Skip next-episode previews';

  @override
  String get playerSettingsSkipCommercial => 'Skip advertisements';

  @override
  String get playerSettingsSmartSkipConfig => 'Smart skip settings';

  @override
  String get playerSettingsSkipIntroOnly => 'Skip intros';

  @override
  String get playerSettingsSkipOutroOnly => 'Skip outros';

  @override
  String get playerSkipSegmentConnector => ' and ';

  @override
  String get smartSkipConfigTitle => 'Smart skip settings';

  @override
  String get smartSkipSave => 'Save';

  @override
  String get smartSkipSaved => 'Smart skip settings saved';

  @override
  String get smartSkipSaveFailed => 'Could not save';

  @override
  String get smartSkipLoginRequired => 'Sign in to configure';

  @override
  String get smartSkipLoadFailed =>
      'Could not load the server settings; showing defaults';

  @override
  String get smartSkipDetectMode => 'Detection mode';

  @override
  String get smartSkipAnimeMode => 'Anime mode';

  @override
  String get smartSkipAnimeModeHelp =>
      'Treat the library as anime: reorders detectors so audio-fingerprint matching runs before black-frame analysis, which suits anime OP/EDs with fixed audio and few black frames. Keep this off for regular shows.';

  @override
  String get smartSkipHardwareD3d11va => 'Direct3D 11';

  @override
  String get smartSkipPreferChromaprint => 'Prefer fingerprint matching';

  @override
  String get smartSkipPreferChromaprintHelp =>
      'Only trust audio-fingerprint (Chromaprint) matches and skip chapter and black-frame analysis. Works best when a show has multiple files with recurring intro/credits audio; single movies or a lone episode may find nothing.';

  @override
  String get smartSkipAlternativeBlackFrame =>
      'Alternative black-frame analyzer';

  @override
  String get smartSkipAlternativeBlackFrameHelp =>
      'Use the alternative black-frame algorithm to find credits instead of the default credits analyzer. Try it when the default analyzer misses the credits, such as unclear rolling-credit boundaries; only one analyzer runs at a time.';

  @override
  String get smartSkipDetectIntro => 'Detect intros';

  @override
  String get smartSkipDetectOutro => 'Detect outros';

  @override
  String get smartSkipDetectRecap => 'Detect recaps';

  @override
  String get smartSkipDetectPreview => 'Detect next-episode previews';

  @override
  String get smartSkipDetectCommercial => 'Detect advertisements';

  @override
  String get smartSkipAdvanced => 'Advanced';

  @override
  String get smartSkipDurationLimit => 'Duration limit (seconds)';

  @override
  String get smartSkipBoundaryOffset => 'Boundary offset (seconds)';

  @override
  String get smartSkipIntroStartOffset => 'Intro start offset';

  @override
  String get smartSkipIntroEndOffset => 'Intro end offset';

  @override
  String get smartSkipIntroMinDuration => 'Minimum intro duration';

  @override
  String get smartSkipIntroMaxDuration => 'Maximum intro duration';

  @override
  String get smartSkipOutroMinDuration => 'Minimum outro duration';

  @override
  String get smartSkipOutroMaxDuration => 'Maximum outro duration';

  @override
  String get smartSkipOutroEndOffset => 'Outro end offset';

  @override
  String get smartSkipRestoreDefaults => 'Restore defaults';

  @override
  String get playerSettingsSmartSkipIntro => 'Skip intros';

  @override
  String get playerSettingsSmartSkipOutro => 'Skip outros';

  @override
  String get smartSkipAnalysisFailedRetry =>
      'Could not submit the analysis request. Try again later.';

  @override
  String get smartSkipLoadConfigFailed =>
      'Could not load the smart skip settings';

  @override
  String get smartSkipSaveConfigFailed =>
      'Could not save the smart skip settings';

  @override
  String get smartSkipConfigConfigure => 'Configure';

  @override
  String get settingsSmartSkipConfigCaption =>
      'Server-side parameters for smart intro/outro analysis';

  @override
  String get settingsDanmuDandanSource => 'Dandanplay danmu source';

  @override
  String get settingsDanmuDandanSourceCaption =>
      'Configure the dandanplay official and relay sources, enable them independently and pick which one is tried first';

  @override
  String get settingsDanmuFallbackServers => 'Fallback danmu servers';

  @override
  String get settingsDanmuFallbackServersCaption =>
      'Third-party servers tried in order when every direct danmu source comes back empty';

  @override
  String get settingsDanmuFallbackServersHelp =>
      'When the server finds no danmaku for a video, it tries the third-party servers added here, in order. Add the URL of a dandanplay-compatible danmaku service (must start with http:// or https://); only enabled servers are tried. If you don\'t have one, self-host the open source danmu_api or misaka_danmu_server and use the address you deploy.';

  @override
  String get danmuSourceConfigure => 'Configure';

  @override
  String get danmuSourceSave => 'Save';

  @override
  String get danmuSourceSaved => 'Saved';

  @override
  String get danmuSourceDeleted => 'Deleted';

  @override
  String get danmuSourceFallbackDialogTitle => 'Fallback Danmu Servers';

  @override
  String get danmuSourceFallbackAdd => 'Add server';

  @override
  String get danmuSourceFallbackEdit => 'Edit server';

  @override
  String get danmuSourceFallbackNameHint => 'Name (optional)';

  @override
  String get danmuSourceFallbackUrlHint => 'Server URL';

  @override
  String get danmuSourceFallbackEmpty => 'No fallback servers yet';

  @override
  String get danmuSourceFallbackDeleteTitle => 'Delete server';

  @override
  String danmuSourceFallbackDeleteMessage(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get danmuSourceDelete => 'Delete';

  @override
  String get danmuSourceUrlInvalid => 'URL must start with http:// or https://';

  @override
  String get danmuSourceUrlMissingHost =>
      'The address is missing a host name; enter a full URL such as http://192.168.1.10:7732';

  @override
  String get danmuSourceUrlRequired => 'Enter the server address';

  @override
  String get danmuSourceUrlMalformed => 'The address format is invalid';

  @override
  String get danmuSourceLoadFailed => 'Failed to load danmu source config';

  @override
  String get danmuSourceSaveFailed => 'Failed to save danmu source config';

  @override
  String get danmuSourceDeleteFailed => 'Failed to delete the fallback server';

  @override
  String get danmuSourceEnabled => 'Enabled';

  @override
  String get danmuSourceRelayRequired => 'Enter the dandanplay relay URL';

  @override
  String get danmuSourceAppIdRequired => 'Enter the AppId';

  @override
  String get danmuSourceAppSecretRequired => 'Enter the AppSecret';

  @override
  String get danmuSourceRelayReachable => 'Dandanplay relay reachable';

  @override
  String get danmuSourceRelayUnreachable => 'Dandanplay relay unreachable';

  @override
  String get danmuDandanDialogTitle => 'Dandanplay danmu source';

  @override
  String get danmuDandanOfficialTitle => 'Official service';

  @override
  String get danmuDandanOfficialCaption =>
      'The official open platform, with more danmaku (incl. some western shows)';

  @override
  String get danmuDandanRelayTitle => 'Relay service';

  @override
  String get danmuDandanRelayCaption =>
      'Reach dandanplay through a third-party ddp relay';

  @override
  String get danmuDandanEnable => 'Enable';

  @override
  String get danmuDandanPreferred => 'Preferred';

  @override
  String get danmuDandanPreferredTooltip =>
      'Search this source first, falling back to the other only when it finds nothing';

  @override
  String get danmuDandanPreferredNeedsEnable => 'Enable this source first';

  @override
  String get danmuDandanOfficialAppIdHint => 'AppId';

  @override
  String get danmuDandanOfficialAppSecretHint => 'AppSecret';

  @override
  String get danmuDandanOfficialHint =>
      'Register a free application at doc.dandanplay.com/open to get AppId/AppSecret';

  @override
  String get danmuDandanRelayUrlHint => 'https://example.com/ddp/v1';

  @override
  String get danmuDandanTest => 'Test connection';

  @override
  String get danmuDandanTesting => 'Testing…';

  @override
  String get danmuDandanOfficialTestOk => 'Official service reachable';

  @override
  String get danmuDandanOfficialTestFailed => 'Official service unavailable';

  @override
  String get danmuDandanRelayTestOk => 'Relay service reachable';

  @override
  String get danmuDandanRelayTestFailed => 'Relay service unavailable';

  @override
  String get danmuDandanStatusEnabled => 'enabled';

  @override
  String get danmuDandanStatusDisabled => 'disabled';

  @override
  String get danmuDandanStatusPreferred => 'preferred';

  @override
  String get danmuDandanNoneEnabled => 'No dandanplay source is enabled';

  @override
  String get movieDetailGenerateThumbnails => 'Generate previews';

  @override
  String get movieDetailThumbnailQueued => 'Queued';

  @override
  String get movieDetailThumbnailGenerating => 'Generating';

  @override
  String get movieDetailThumbnailRegenerate => 'Regenerate previews';

  @override
  String get movieDetailThumbnailNoFile => 'Video file path is unavailable';

  @override
  String movieDetailThumbnailStatus(String status) {
    return 'Preview: $status';
  }

  @override
  String get movieDetailThumbnailQueuedToast =>
      'Preview generation task added to queue';

  @override
  String get movieDetailThumbnailCompletedToast =>
      'Previews generated — hover the progress bar during playback to preview';

  @override
  String movieDetailThumbnailFailed(String error) {
    return 'Preview generation failed: $error';
  }

  @override
  String get movieDetailThumbnailFailedGeneric => 'Preview generation failed';

  @override
  String get movieDetailThumbnailCompletedShort => 'Generated';

  @override
  String get movieDetailThumbnailStale =>
      'Generated, but the video file changed — regenerating is recommended';

  @override
  String get movieDetailThumbnailFailedShort => 'Failed';

  @override
  String get movieDetailThumbnailFailureDialogTitle =>
      'Preview generation failed';

  @override
  String get settingsGpuDecodeTitle => 'GPU hardware acceleration';

  @override
  String get settingsGpuDecodeCaption =>
      'Use the server\'s GPU to accelerate smart skip analysis and video preview generation';

  @override
  String get settingsGpuDecodeEnable => 'Enable GPU hardware acceleration';

  @override
  String get settingsGpuDecodeHelp =>
      'Applies to every server feature that uses ffmpeg, including smart skip analysis scans and video preview generation. A fresh install selects a discrete GPU (or an available integrated one), and the CPU is used when no device is listed.';

  @override
  String get settingsGpuDecodePreferred => 'Preferred GPU';

  @override
  String get settingsGpuDecodeCpuFallback =>
      'Switch to CPU when the GPU does not support the video format';

  @override
  String get settingsGpuDecodeCpuFallbackHelp =>
      'Recommended, especially on low-end GPUs; otherwise analysis or preview generation can fail.';

  @override
  String get settingsGpuDecodeNone => 'CPU only (no GPU)';

  @override
  String get settingsGpuDecodeNoneDetected =>
      'No usable GPU was found; processing uses the CPU.';

  @override
  String get settingsGpuDecodeDetecting => 'Detecting the server\'s GPU…';

  @override
  String get settingsGpuDecodeUnavailable =>
      'Could not read the server\'s GPU information; processing uses the CPU.';

  @override
  String get settingsGpuDecodeUnavailableSuffix => ' (unavailable)';

  @override
  String get settingsGpuDecodeSelectedUnavailable =>
      'This GPU is currently unavailable; processing uses the CPU.';

  @override
  String get settingsGpuDecodeDiscrete => 'discrete GPU';

  @override
  String get settingsGpuDecodeIntegrated => 'integrated GPU';

  @override
  String get settingsGpuDecodeCaptionOff => 'Off · using the CPU';

  @override
  String settingsGpuDecodeCaptionOn(String gpu) {
    return 'On · $gpu';
  }

  @override
  String get settingsGpuDecodeCaptionCpuFallback =>
      'fallback to the CPU when unsupported';

  @override
  String get settingsGpuDecodeSaveFailed =>
      'Could not save the GPU setting; please try again.';

  @override
  String get settingsGpuDecodeSaved => 'GPU setting saved';

  @override
  String get settingsThumbnailScanTitle => 'Video previews';

  @override
  String get settingsThumbnailScanCaption =>
      'Scan NAS folders on a schedule and generate progress-bar previews for videos that have none';

  @override
  String get settingsThumbnailScanConfigure => 'Configure';

  @override
  String get settingsThumbnailScanCaptionNone => 'Not configured';

  @override
  String settingsThumbnailScanCaptionEnabled(String schedule, int count) {
    return '$schedule · $count folder(s)';
  }

  @override
  String settingsThumbnailScanCaptionDisabled(String schedule, int count) {
    return 'Disabled · $schedule · $count folder(s)';
  }

  @override
  String get settingsThumbnailScanCaptionScanning => 'scanning';

  @override
  String get thumbnailScanDialogTitle => 'Video previews';

  @override
  String get thumbnailScanDialogEnable => 'Enable scheduled scan';

  @override
  String get thumbnailScanDialogEnableCaption =>
      'When on, the server scans the selected folders on the schedule below and generates previews for videos missing them';

  @override
  String get thumbnailScanDialogCronLabel => 'Schedule (cron expression)';

  @override
  String get thumbnailScanDialogCronGenerate => 'Generator';

  @override
  String get thumbnailScanDialogCronChecking => 'Checking…';

  @override
  String thumbnailScanDialogCronInvalid(String error) {
    return 'Invalid expression: $error';
  }

  @override
  String get thumbnailScanDialogCronInvalidShort => 'Invalid cron expression';

  @override
  String get thumbnailScanDialogCronRequired => 'A cron expression is required';

  @override
  String get thumbnailScanDialogCronCustom => 'Custom schedule';

  @override
  String thumbnailScanDialogCronNextRun(String time) {
    return 'Next run: $time';
  }

  @override
  String get thumbnailScanDialogDirsLabel => 'Scan folders';

  @override
  String get thumbnailScanDialogDirsPick => 'Select folders';

  @override
  String get thumbnailScanDialogDirsEmpty => 'No folder selected';

  @override
  String get thumbnailScanDialogDirsRequired =>
      'Select at least one scan folder';

  @override
  String get thumbnailScanDialogTooManyDirs => 'Too many scan folders';

  @override
  String thumbnailScanDialogStatusRunning(String dir, int count) {
    return 'Scanning: $dir ($count videos found)';
  }

  @override
  String thumbnailScanDialogStatusScanning(int count) {
    return 'Scanning ($count videos found)';
  }

  @override
  String thumbnailScanDialogStatusScanningDir(String dir, int count) {
    return 'Scanning: $dir ($count videos found)';
  }

  @override
  String thumbnailScanDialogStatusGenerating(int done, int total) {
    return 'Generating previews: $done/$total done';
  }

  @override
  String get thumbnailScanDialogStatusGeneratingIdle =>
      'Generating previews: waiting for the generation queue';

  @override
  String thumbnailScanDialogStatusGeneratingFailed(
    int done,
    int total,
    int failed,
  ) {
    return 'Generating previews: $done/$total done ($failed failed)';
  }

  @override
  String get thumbnailScanDialogStatusQueued => 'Added to the scan queue';

  @override
  String get thumbnailScanDialogStatusTitle => 'Scan status';

  @override
  String get thumbnailScanDialogStatusNever => 'No scan has run yet';

  @override
  String thumbnailScanDialogStatusLastOk(
    String time,
    int scanned,
    int queued,
    int generated,
  ) {
    return 'Last scan: $time · $scanned videos found · $queued queued · $generated succeeded';
  }

  @override
  String thumbnailScanDialogStatusLastOkFailed(
    String time,
    int scanned,
    int queued,
    int generated,
    int failed,
  ) {
    return 'Last scan: $time · $scanned videos found · $queued queued · $generated succeeded · $failed failed';
  }

  @override
  String thumbnailScanDialogStatusLastFailed(String time) {
    return 'Last scan: $time · failed';
  }

  @override
  String get thumbnailScanDialogSaved => 'Configuration saved';

  @override
  String get thumbnailScanDialogSaveFailedGeneric => 'Save failed';

  @override
  String get thumbnailScanDialogScanNow => 'Scan now';

  @override
  String get thumbnailScanDialogScanNowTip => 'Run one scan immediately';

  @override
  String get thumbnailScanDialogTriggerFailedGeneric =>
      'Failed to trigger the scan';

  @override
  String get thumbnailScanDialogLoadFailed =>
      'Failed to load the scan configuration';

  @override
  String settingsThumbnailScanFailureBadgeTip(int count) {
    return '$count video(s) failed to generate previews in the last scan. Open the configuration to see why.';
  }

  @override
  String get thumbnailScanDialogFailureReasonLink => 'Failure reason';

  @override
  String get thumbnailScanFailuresDialogTitle =>
      'Preview generation failure reasons';

  @override
  String get thumbnailScanFailuresEmpty =>
      'No failure details are available for this scan';

  @override
  String thumbnailScanFailuresRawErrorLabel(String error) {
    return 'Raw error: $error';
  }

  @override
  String get thumbnailScanFailureReasonFileUnreadable =>
      'The file could not be read, or was moved/deleted. Check that it still exists and that fnOS has granted this app access to its folder.';

  @override
  String get thumbnailScanFailureReasonFfmpegUnavailable =>
      'ffmpeg is not installed or could not be found on the server, so previews cannot be generated. Ask the administrator to check the server environment.';

  @override
  String get thumbnailScanFailureReasonDurationUnreadable =>
      'The video\'s duration could not be read; the file may be corrupted or in an unsupported format.';

  @override
  String get thumbnailScanFailureReasonTooShort =>
      'The video is too short (under 2 seconds) to produce a meaningful preview.';

  @override
  String get thumbnailScanFailureReasonTimeout =>
      'Generation timed out: the video is long or the server is slow. It did not finish this time; the next scan will retry automatically.';

  @override
  String get thumbnailScanFailureReasonDecodeFailed =>
      'Video decoding failed; the file may be corrupted or use an unsupported codec.';

  @override
  String get thumbnailScanFailureReasonSheetInvalid =>
      'The generated preview image was invalid, possibly due to insufficient disk space or a failed write.';

  @override
  String get thumbnailScanFailureReasonDirInaccessible =>
      'This directory could not be opened: it does not exist, or fnOS has not granted this app access to it.';

  @override
  String get thumbnailScanFailureReasonGeneric =>
      'Generation failed. Try again later, or check the server logs for details.';

  @override
  String get thumbnailScanDialogAlreadyRunning =>
      'A scan is already running, please wait for it to finish';

  @override
  String thumbnailScanDialogDirsNotSaved(int count) {
    return '$count scan folder(s) are not saved yet, save the configuration first';
  }

  @override
  String thumbnailScanDialogDirsInaccessible(String dirs) {
    return 'FlyNarwhal cannot access \"$dirs\". Grant the FlyNarwhal server access to this folder';
  }

  @override
  String thumbnailScanRunFinished(int scanned, int queued, int generated) {
    return 'Scan finished: $scanned video(s) found, $queued queued for generation · $generated succeeded';
  }

  @override
  String thumbnailScanRunFinishedFailed(
    int scanned,
    int queued,
    int generated,
    int failed,
  ) {
    return 'Scan finished: $scanned video(s) found, $queued queued for generation · $generated succeeded · $failed failed';
  }

  @override
  String thumbnailScanRunFailed(String error) {
    return 'Preview scan failed: $error';
  }

  @override
  String get thumbnailScanRunFailedGeneric => 'Preview scan failed';

  @override
  String get thumbnailScanDialogUnsavedDirsTitle =>
      'Unsaved scan folder changes';

  @override
  String get thumbnailScanDialogUnsavedDirsMessage =>
      'Save the changes and scan the modified folders?';

  @override
  String get thumbnailScanDialogUnsavedDirsSave => 'Save';

  @override
  String get thumbnailScanDialogUnsavedDirsDiscard => 'Discard changes';

  @override
  String get cronGeneratorTitle => 'Cron expression generator';

  @override
  String get cronGeneratorTabSecond => 'Second';

  @override
  String get cronGeneratorTabMinute => 'Minute';

  @override
  String get cronGeneratorTabHour => 'Hour';

  @override
  String get cronGeneratorTabDayOfMonth => 'Day';

  @override
  String get cronGeneratorTabMonth => 'Month';

  @override
  String get cronGeneratorTabDayOfWeek => 'Week';

  @override
  String get cronGeneratorTabYear => 'Year';

  @override
  String get cronGeneratorEvery => 'Every (*)';

  @override
  String get cronGeneratorRangePrefix => 'Range from';

  @override
  String get cronGeneratorRangeTo => 'to';

  @override
  String get cronGeneratorIncrementPrefix => 'From';

  @override
  String get cronGeneratorIncrementEvery => 'on, every';

  @override
  String get cronGeneratorSpecific => 'Specified';

  @override
  String get cronGeneratorUnspecified => 'Unspecified';

  @override
  String get cronGeneratorEveryDay => 'Every day';

  @override
  String get cronGeneratorEveryMonth => 'Every month';

  @override
  String get cronGeneratorEveryYear => 'Every year';

  @override
  String get cronGeneratorYearUnspecified => 'Unspecified (optional)';

  @override
  String get cronGeneratorYearHint =>
      'Leave the year empty for a 6-field expression; specifying it produces 7 fields';

  @override
  String get cronGeneratorNearestWeekdayPrefix => 'Nearest weekday to day';

  @override
  String get cronGeneratorNearestWeekdaySuffix => 'of the month';

  @override
  String get cronGeneratorLastDay => 'Last day of the month';

  @override
  String get cronGeneratorNthPrefix => 'The';

  @override
  String get cronGeneratorNthMiddle => '№';

  @override
  String get cronGeneratorLastWeekdayPrefix => 'Last';

  @override
  String get cronGeneratorPreviewLabel => 'Expression preview';

  @override
  String get cronGeneratorValid => 'Valid';

  @override
  String get cronGeneratorInvalid => 'Invalid expression';

  @override
  String cronGeneratorNextRuns(int count) {
    return 'Next $count run times';
  }

  @override
  String get cronGeneratorUnparseable =>
      'Cannot parse the original expression; it was reset to the default';

  @override
  String get cronGeneratorAm => 'AM';

  @override
  String get cronGeneratorPm => 'PM';

  @override
  String cronGeneratorMonthN(int n) {
    return '$n';
  }

  @override
  String get cronWeekdaySun => 'Sun';

  @override
  String get cronWeekdayMon => 'Mon';

  @override
  String get cronWeekdayTue => 'Tue';

  @override
  String get cronWeekdayWed => 'Wed';

  @override
  String get cronWeekdayThu => 'Thu';

  @override
  String get cronWeekdayFri => 'Fri';

  @override
  String get cronWeekdaySat => 'Sat';

  @override
  String cronDescDaily(String time) {
    return 'Daily at $time';
  }

  @override
  String cronDescWeekly(String days, String time) {
    return 'Weekly on $days at $time';
  }

  @override
  String cronDescMonthly(String days, String time) {
    return 'Monthly on day $days at $time';
  }

  @override
  String cronDescEveryNSeconds(int n) {
    return 'Every $n seconds';
  }

  @override
  String cronDescEveryNMinutes(int n) {
    return 'Every $n minutes';
  }

  @override
  String cronDescEveryNHours(int n) {
    return 'Every $n hours';
  }

  @override
  String get nasDirPickerTitle => 'Select scan folders';

  @override
  String nasDirPickerLimitReached(String max) {
    return 'At most $max folders can be selected';
  }

  @override
  String get settingsThumbnailScanPermHint =>
      'Access permission for the directories to be scanned must be added in fnOS -> System Settings -> Apps -> FlyNarwhal; otherwise video previews cannot be generated. ';

  @override
  String thumbnailScanScriptSavedToast(String path) {
    return 'Repair script saved: $path';
  }

  @override
  String thumbnailScanScriptSaveFailedToast(String error) {
    return 'Failed to save the repair script: $error';
  }

  @override
  String get settingsGroupClient => 'Client';

  @override
  String get settingsGroupServiceSecurity => 'Services & Security';

  @override
  String get settingsGroupAppInfo => 'App Information';

  @override
  String get settingsGroupUpdatePreferences => 'Update preferences';

  @override
  String get settingsGroupDownloadProxy => 'Download proxy';

  @override
  String get settingsGroupProjectSupport => 'Project and support';

  @override
  String get settingsGroupConnection => 'Connection & Authorization';

  @override
  String get settingsGroupAnalysis => 'Smart Analysis';

  @override
  String get settingsGroupDanmaku => 'Danmaku';

  @override
  String get settingsGroupPreview => 'Previews';

  @override
  String get settingsGroupDecode => 'Hardware Acceleration';

  @override
  String get settingsGroupTheme => 'Theme';

  @override
  String get settingsGroupPlayer => 'Player';

  @override
  String get cronGeneratorOptionIncrement => 'Repeat at interval';

  @override
  String get cronGeneratorOptionNthWeekday => 'Nth weekday';

  @override
  String get cronGeneratorOptionLastWeekday => 'Last weekday';

  @override
  String get settingsGroupScanSchedule => 'Scan Schedule';

  @override
  String get settingsGroupManageScanDirectories => 'Manage Scan Directories';

  @override
  String get settingsScanPermissionRepairHint =>
      'If access still fails after granting directory permissions, connect to the NAS over SSH, switch to the root user, and run this script to fix it.';

  @override
  String get settingsScanPermissionRepair => 'Directory Permission Repair';

  @override
  String get settingsScanExportRepairScript => 'Export Repair Script';

  @override
  String get settingsThemeDefault => 'Default';

  @override
  String get settingsThemeGlass => 'Frosted glass';

  @override
  String get settingsThemeAmber => 'Amber glow';

  @override
  String get settingsThemeIce => 'Ice blue haze';

  @override
  String get settingsThemeJade => 'Pine shadows';

  @override
  String get settingsThemeVelvet => 'Velvet curtain';

  @override
  String get settingsThemePrism => 'Prism refraction';

  @override
  String get settingsThemeFilm => 'Film light leak';

  @override
  String get settingsThemeEmulsion => 'Phosphor darkroom';

  @override
  String get settingsThemeGrit => 'Charcoal grain';

  @override
  String get settingsThemeRelief => 'Red sand contours';

  @override
  String get settingsThemeFoil => 'Brushed metal';

  @override
  String get settingsThemeAurora => 'Aurora silk';

  @override
  String get settingsThemeAmethyst => 'Amethyst night';

  @override
  String get settingsThemeDamask => 'Crimson weave';

  @override
  String get settingsThemeDarkOnly => 'Dark only';

  @override
  String get settingsThemeFlexible => 'Light / dark';

  @override
  String get settingsThemeMacOnly => 'macOS only';

  @override
  String get settingsThemeVeryPeri => 'Very Peri';

  @override
  String get settingsThemeRhone => 'Starry Night Over the Rhône';

  @override
  String get settingsThemeWaterLilies => 'Water Lilies – The Clouds';

  @override
  String get settingsThemeAlmondBlossom => 'Almond Blossom';

  @override
  String get settingsThemeStarryNight => 'Starry Night';

  @override
  String get settingsThemeImpressionSunrise => 'Impression, Sunrise';

  @override
  String get settingsThemeDynamic => 'Animated';

  @override
  String get settingsThemeMorandiRose => 'Rose mist';

  @override
  String get settingsThemeMorandiBlue => 'Misty blue';

  @override
  String get settingsThemeMorandiSage => 'Sage green';

  @override
  String get settingsThemeMorandiMauve => 'Mauve dusk';

  @override
  String get settingsThemeMorandiCream => 'Cream dusk';

  @override
  String get settingsThemeMorandiClay => 'Warm clay';

  @override
  String get settingsThemeMorandiTeal => 'Quiet teal';

  @override
  String get settingsThemeMorandiTaupe => 'Taupe dusk';

  @override
  String get settingsThemeOrientalTianqing => 'Ru ware azure';

  @override
  String get settingsThemeOrientalRouge => 'Rouge blossom';

  @override
  String get settingsThemeOrientalBamboo => 'Bamboo rain';

  @override
  String get settingsThemeOrientalApricot => 'Apricot silk';

  @override
  String get settingsThemeOrientalIndigo => 'Indigo hills';

  @override
  String get settingsThemeOrientalLotus => 'Lotus dusk';

  @override
  String get settingsThemeCandySolidMint => 'Mint · solid';

  @override
  String get settingsThemeCandySolidLime => 'Lime · solid';

  @override
  String get settingsThemeCandySolidCream => 'Cream · solid';

  @override
  String get settingsThemeCandySolidCoral => 'Coral · solid';

  @override
  String get settingsThemeCandySolidTaro => 'Taro · solid';

  @override
  String get settingsThemeCandyGradMint => 'Mint lime · gradient';

  @override
  String get settingsThemeCandyGradLime => 'Cream lime · gradient';

  @override
  String get settingsThemeCandyGradCream => 'Coral cream · gradient';

  @override
  String get settingsThemeCandyGradCoral => 'Taro coral · gradient';

  @override
  String get settingsThemeCandyGradTaro => 'Taro mint · gradient';

  @override
  String get settingsThemeFixed => 'Fixed colors';

  @override
  String get settingsThemePagePrevious => 'Previous';

  @override
  String get settingsThemePageNext => 'Next';

  @override
  String get settingsThemePantoneRoseSerenity => 'Rose and serenity';

  @override
  String get settingsThemePantonePeach => 'Peach dawn';

  @override
  String get settingsThemePantonePeri => 'Periwinkle blue';

  @override
  String get settingsThemePantoneMocha => 'Mocha warmth';

  @override
  String get settingsThemePantoneAqua => 'Aqua shimmer';

  @override
  String get settingsCustomGlass => 'Use Liquid Glass components';

  @override
  String get settingsAccentWheel => 'Color wheel';

  @override
  String get settingsAccentSliders => 'Sliders';

  @override
  String get settingsCustomAccent => 'Accent color';

  @override
  String get settingsCustomThemes => 'Custom themes';

  @override
  String get settingsCustomThemesCaption =>
      'Choose local images as backgrounds. Images are not uploaded.';

  @override
  String get settingsCustomAdd => 'Choose local images';

  @override
  String get settingsCustomImportError =>
      'Could not read the image. Choose a valid image.';

  @override
  String get settingsCustomBlur => 'Background blur';

  @override
  String get settingsCustomBlurCaption =>
      'Adjusts the background image, not the text.';

  @override
  String get settingsCustomOpacity => 'Foreground opacity';

  @override
  String get settingsCustomOpacityCaption =>
      'Adjust the strength of the color over the image.';

  @override
  String get settingsAppearanceLiquidGlass => 'Liquid Glass';

  @override
  String get settingsAppearanceLiquidGlassTint => 'Tint';

  @override
  String get settingsAppearanceLiquidGlassTintCaption =>
      'Adjusts how strongly liquid glass is tinted across the four painting themes.';

  @override
  String get settingsAppearanceLiquidGlassClear => 'Clear';

  @override
  String get settingsAppearanceLiquidGlassTinted => 'Tinted';

  @override
  String get libraryCoverEdit => 'Edit cover';

  @override
  String get libraryCoverTitleBelow => 'Show library name below cover';

  @override
  String get libraryCoverTitle => 'Edit media library cover';

  @override
  String get libraryCoverDefault => 'Default';

  @override
  String get libraryCoverCustom => 'Custom';

  @override
  String get libraryCoverUpload => 'Upload image';

  @override
  String get libraryCoverUploadHint =>
      'Supports JPG, JPEG, PNG and WEBP, up to 5 MB';

  @override
  String get libraryCoverLoadFailed => 'Could not load the cover.';

  @override
  String get libraryCoverRetry => 'Retry';

  @override
  String get libraryCoverInvalidImage =>
      'Choose a valid JPG, JPEG, PNG or WEBP image up to 5 MB.';

  @override
  String get libraryCoverSaveFailed => 'Could not save the cover. Try again.';

  @override
  String get libraryCoverCropTitle => 'Crop image';

  @override
  String get libraryCoverCropHint => '16:9 · Drag to reposition';

  @override
  String get libraryCoverCropSave => 'Save';

  @override
  String get loginLanDiscoveryEntry => 'Discover LAN servers';

  @override
  String get lanDiscoveryTitle => 'LAN servers';

  @override
  String get lanDiscoveryScanning => 'Searching for LAN servers…';

  @override
  String get lanDiscoveryScanningHint =>
      'Make sure this device and the NAS are on the same LAN';

  @override
  String get lanDiscoveryEmptyTitle => 'No LAN servers found';

  @override
  String get lanDiscoveryEmptyHint =>
      'Check that the NAS is powered on and on the same LAN as this device';

  @override
  String get lanDiscoveryErrorTitle => 'Search failed';

  @override
  String get lanDiscoveryErrorHint =>
      'Could not start the LAN device search. Try again later.';

  @override
  String get lanDiscoveryRetry => 'Search again';

  @override
  String get lanDiscoveryClose => 'Close';

  @override
  String get lanDiscoverySelectHint =>
      'Tap a device to fill in the login address';

  @override
  String get settingsPrivacyProxyPreset => 'Proxy route';

  @override
  String get settingsPrivacyProxyPresetCustom => 'Custom';

  @override
  String get settingsPrivacyProxyUrlPlaceholder => 'https://example.com/';

  @override
  String get settingsPrivacyProxyInvalidUrl =>
      'Enter a valid HTTPS proxy address';

  @override
  String get settingsGroupNativeComposition => 'Native composition';

  @override
  String get settingsNativeCompositionTitle => 'Native HDR composition';

  @override
  String get settingsNativeCompositionCaption =>
      'Render video, subtitles and danmaku through the macOS native composition host (macOS only; other platforms always use the texture output)';

  @override
  String get settingsNativeCompositionModeOff => 'Off';

  @override
  String get settingsNativeCompositionModeProbe => 'Probe';

  @override
  String get settingsNativeCompositionModeAuto => 'Auto';

  @override
  String settingsNativeCompositionEffective(
    String effective,
    String buildDefault,
  ) {
    return 'Effective: $effective (build default: $buildDefault)';
  }
}
