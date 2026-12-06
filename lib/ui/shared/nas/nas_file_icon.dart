/// File icons and extension groups mirrored from fnOS File Manager's Web UI.
///
/// The order of the checks is significant and follows the Web classifier.
const String _fileIconRoot = 'assets/images';

const Set<String> _imageExtensions = {
  'png', 'jpg', 'jpeg', 'jpe', 'gif', 'ico', 'bmp', 'webp', 'jfif', 'svg',
  'tif', 'tiff', 'heic', 'heif', 'dng', 'cr2', 'crw', 'dcr', 'erf', 'k25',
  'kdc', 'mef', 'mos', 'mrw', 'nef', 'orf', 'pef', 'ptx', 'raf', 'raw',
  'rw2', 'sr2', 'srf', 'x3f', 'ufo', '3fr', 'arw', 'cr3', 'livp', 'nrw',
  'srw',
};
const Set<String> _videoExtensions = {
  'mp4', 'mov', 'mkv', 'avi', 'wmv', 'flv', 'rm', 'rmvb', '3gp', 'mpg',
  'mpeg', 'webm', 'ogv', 'ts', 'mts', 'm2ts', 'm2t', 'vob', 'ifo', 'vdr',
  'trp', 'tp', 'dat', 'psb', 'dvr-ms', 'smi', 'divx', 'xvid', 'm4v', 'f4v',
  'asf', 'qt', '3g2',
};
const Set<String> _audioExtensions = {
  'mp3', 'm4a', 'ogg', 'wma', 'ram', 'wav', 'aac', 'opus', 'amr', 'flac',
  'ape', 'dff', 'dsf', 'aiff', 'aif', 'm3u', 'pls', 'wpl', 'm4b', 'm4p',
  'ac3', 'pcm', 'mp1', 'mp2', 'mpa',
};
const Set<String> _wordExtensions = {
  'doc', 'docx', 'docm', 'dotm', 'dotx', 'pages', 'odoc',
};
const Set<String> _spreadsheetExtensions = {
  'xls', 'xlsx', 'xlsm', 'xlsb', 'xlt', 'xltx', 'xltm', 'csv', 'numbers',
  'osheet',
};
const Set<String> _presentationExtensions = {
  'ppt', 'pptx', 'pptm', 'pps', 'ppsx', 'ppsm', 'potx', 'potm', 'key',
  'oslides',
};
const Set<String> _codeExtensions = {
  'js', 'py', 'java', 'cpp', 'c', 'h', 'cs', 'go', 'rs', 'php', 'rb',
  'swift', 'kt', 'sh', 'html', 'css', 'sql', 'dart', 'lua',
};
const Set<String> _textExtensions = {
  'txt', 'text', 'lst', 'log', 'nfo', 'rtf', 'json', 'xml', 'sml', 'yaml',
  'yml', 'toml', 'md', 'markdown', 'mdown', 'mkdn', 'erl', 'ini', 'conf',
  'patch', 'diff', 'srt', 'ssa', 'ass', 'vtt', 'strm', 'lrc', 'cue',
};
const Set<String> _archiveExtensions = {
  'zip', 'rar', '7z', 'gz', 'gzip', 'bz2', 'xz', 'tar', 'tgz', 'tbz', 'txz',
  'wim', 'z', 'apm',
};
const Set<String> _mindMapExtensions = {'xmind', 'mindnode'};
const Set<String> _diskImageExtensions = {
  'iso', 'img', 'bin', 'mds', 'nrg', 'daa', 'dmg', 'vhd', 'vdi', 'qcow2',
};

String nasFileIconAssetForName(String name, {bool isDirectory = false}) {
  if (isDirectory) return '$_fileIconRoot/file_folder.png';

  final dot = name.lastIndexOf('.');
  final extension = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';

  // fnOS handles these exact types before checking the extension groups.
  switch (extension) {
    case 'code':
    case 'html':
      return '$_fileIconRoot/file_code.png';
    case 'exe':
      return '$_fileIconRoot/file_executable.png';
    case 'fpk':
      return '$_fileIconRoot/file_fpk.png';
    case 'apk':
      return '$_fileIconRoot/file_apk.png';
    case 'torrent':
      return '$_fileIconRoot/file_torrent.png';
  }

  if (_imageExtensions.contains(extension)) {
    return '$_fileIconRoot/file_image.png';
  }
  if (_videoExtensions.contains(extension)) {
    return '$_fileIconRoot/file_video.png';
  }
  if (_audioExtensions.contains(extension)) {
    return '$_fileIconRoot/file_audio.png';
  }
  if (extension == 'pdf') return '$_fileIconRoot/file_pdf.png';
  if (_wordExtensions.contains(extension)) {
    return '$_fileIconRoot/file_document.png';
  }
  if (_spreadsheetExtensions.contains(extension)) {
    return '$_fileIconRoot/file_spreadsheet.png';
  }
  if (_presentationExtensions.contains(extension)) {
    return '$_fileIconRoot/file_presentation.png';
  }
  if (_codeExtensions.contains(extension)) {
    return '$_fileIconRoot/file_code.png';
  }
  if (_textExtensions.contains(extension)) {
    return '$_fileIconRoot/file_text.png';
  }
  if (_archiveExtensions.contains(extension)) {
    return '$_fileIconRoot/file_archive.png';
  }
  if (_mindMapExtensions.contains(extension)) {
    return '$_fileIconRoot/file_mindmap.png';
  }
  if (_diskImageExtensions.contains(extension)) {
    return '$_fileIconRoot/file_iso.png';
  }
  return '$_fileIconRoot/file_other.png';
}
