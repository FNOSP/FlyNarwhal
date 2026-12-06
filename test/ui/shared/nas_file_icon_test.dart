import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/ui/shared/nas/nas_file_icon.dart';

void main() {
  group('fnOS file icon mapping', () {
    const cases = <String, String>{
      'photo.CR3': 'assets/images/file_image.png',
      'movie.m2ts': 'assets/images/file_video.png',
      'album.dsf': 'assets/images/file_audio.png',
      'manual.pdf': 'assets/images/file_pdf.png',
      'document.docm': 'assets/images/file_document.png',
      'budget.xlsb': 'assets/images/file_spreadsheet.png',
      'slides.ppsm': 'assets/images/file_presentation.png',
      'source.swift': 'assets/images/file_code.png',
      'readme.markdown': 'assets/images/file_text.png',
      'backup.tbz': 'assets/images/file_archive.png',
      'download.torrent': 'assets/images/file_torrent.png',
      'disk.qcow2': 'assets/images/file_iso.png',
      'map.mindnode': 'assets/images/file_mindmap.png',
      'installer.exe': 'assets/images/file_executable.png',
      'package.fpk': 'assets/images/file_fpk.png',
      'application.apk': 'assets/images/file_apk.png',
      'captions.sup': 'assets/images/file_other.png',
      'no-extension': 'assets/images/file_other.png',
    };

    for (final entry in cases.entries) {
      test('${entry.key} uses ${entry.value}', () {
        expect(nasFileIconAssetForName(entry.key), entry.value);
      });
    }

    test('directories use the fnOS folder icon', () {
      expect(
        nasFileIconAssetForName('movies', isDirectory: true),
        'assets/images/file_folder.png',
      );
    });
  });
}
