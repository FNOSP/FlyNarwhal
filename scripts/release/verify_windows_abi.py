"""Run on Windows with Python of the same architecture as the CI DLL."""
import argparse
import ctypes
import hashlib
import os
import shutil
import struct
import sys
import tempfile
import zipfile
from pathlib import Path


# CI run 49251366991: installer and portable DLLs were byte-identical.
TARGETS = {
    'x64': (0x8664, 'bb0a25817d8c307916645e0a8b35a3215a13736d62d03781797cd305ee3a9910'),
    'arm64': (0xAA64, '17e3e41721656d35ab7a98a46bfbd60eb8c8cf09b77bb3daac6f698d0e534c50'),
}


def pe_machine(path):
    with path.open('rb') as binary:
        dos = binary.read(64)
        if len(dos) != 64 or dos[:2] != b'MZ':
            raise ValueError(f'Not a PE file: {path}')
        binary.seek(struct.unpack_from('<I', dos, 60)[0])
        pe = binary.read(6)
        if len(pe) != 6 or pe[:4] != b'PE\x00\x00':
            raise ValueError(f'Invalid PE header: {path}')
        return struct.unpack_from('<H', pe, 4)[0]


def extract_library(artifact, output):
    portable, = artifact.rglob('FlyNarwhal_Portable_Windows_*.zip')
    name = 'fly_narwhal_obfuscator.dll'
    with zipfile.ZipFile(portable) as archive:
        entry, = [member for member in archive.infolist() if member.filename == name]
        if entry.is_dir() or entry.file_size > 16 * 1024 * 1024:
            raise ValueError('Unexpected packaged library size or type')
        with archive.open(entry) as source, output.open('xb') as dest:
            shutil.copyfileobj(source, dest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('arch', choices=TARGETS)
    parser.add_argument('artifact', type=Path)
    args = parser.parse_args()
    if sys.platform != 'win32':
        parser.error('This runtime test requires Windows')
    if sys.getwindowsversion().build < 10240:
        parser.error('This runtime test requires Windows 10 or later')
    machine, expected = TARGETS[args.arch]
    if pe_machine(Path(sys.executable)) != machine:
        parser.error('Python must match the requested PE architecture')
    # Windows holds the loaded DLL open until this short-lived process exits.
    # The GitHub-hosted runner discards its temporary files afterwards.
    directory = Path(tempfile.mkdtemp(prefix='fn-abi-'))
    path = directory / 'fly_narwhal_obfuscator.dll'
    extract_library(args.artifact, path)
    if pe_machine(path) != machine:
        parser.error('DLL must match the requested PE architecture')
    with path.open('rb') as binary:
        actual = hashlib.file_digest(binary, 'sha256').hexdigest()
    if actual != expected:
        parser.error(f'DLL hash differs from CI run 49251366991: {actual}')
    lib = ctypes.CDLL(os.fspath(path), winmode=0x1100)
    print(f'{args.arch}: Windows DLL loaded, SHA-256 verified')
    for name, accepted in (('fnob_get_abi_version', (1, 2)),
                           ('fnwb_get_abi_version', (1,))):
        fn = getattr(lib, name)
        fn.argtypes = []
        fn.restype = ctypes.c_uint32
        version = fn()
        if version not in accepted:
            raise SystemExit(f'{name}() expected {accepted}, got {version}')
        print(f'{name}() = {version}')
        if name == 'fnob_get_abi_version' and version >= 2:
            sign_report = getattr(lib, 'fnob_sign_report')
            sign_report.restype = ctypes.c_int32
            print('fnob_sign_report export present')


if __name__ == '__main__':
    main()
