"""Portable application backup; standard library only. Never overwrites a restore target."""
import argparse
import hashlib
import json
import shutil
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

ROOT_FILES = {'.firebaserc', '.gitignore', '.metadata', 'README.md',
              'analysis_options.yaml', 'firebase.json', 'firestore.rules',
              'firestore.indexes.json', 'pubspec.yaml', 'pubspec.lock'}
SOURCE_DIRS = {'android', 'assets', 'docs', 'functions', 'ios', 'lib', 'linux',
               'macos', 'scripts', 'test', 'web', 'windows'}
EXCLUDED_DIRS = {'.git', '.dart_tool', '.gradle', '.symlinks', 'node_modules',
                 'build', 'ephemeral', 'Pods', '__pycache__', '.idea'}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def safe_name(name):
    path = PurePosixPath(name)
    if path.is_absolute() or not path.parts or any(p in {'.', '..'} for p in path.parts) or '\\' in name or ':' in name:
        raise ValueError(f'Unsafe archive path: {name}')
    return path


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args], text=True, encoding='utf-8').strip()


def source_files(root):
    # Git inventory includes tracked and untracked source, respects platform
    # gitignores, and avoids local SDK paths, generated registries and caches.
    names = subprocess.check_output(['git', '-C', str(root), 'ls-files', '-z',
                                     '--cached', '--others', '--exclude-standard']).decode('utf-8').split('\0')
    for name in sorted(set(filter(None, names))):
        path = safe_name(name)
        if name not in ROOT_FILES and path.parts[0] not in SOURCE_DIRS:
            continue
        if any(part in EXCLUDED_DIRS for part in path.parts):
            continue
        if (path.name.startswith('.env') and path.name != '.env.example') or path.suffix.lower() in {'.jks', '.keystore', '.p12', '.pem', '.key'} or path.name in {'key.properties', 'local.properties'}:
            continue
        file = root / name
        if not file.exists():  # tracked deletion in the working tree
            continue
        if file.is_symlink() or not file.resolve().is_relative_to(root):
            raise ValueError(f'Symlink or external source: {name}')
        yield name, file


def write_archive(target, files):
    inventory = {}
    with zipfile.ZipFile(target, 'x', compression=zipfile.ZIP_DEFLATED) as archive:
        for name, file in files:
            safe_name(name)
            data = file.read_bytes()
            archive.writestr(name, data)
            inventory[name] = {'sha256': digest(data), 'bytes': len(data)}
    return inventory


def create(root):
    stamp = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S-UTC')
    target = root / 'backups' / stamp
    files = list(source_files(root))
    if not {'lib/main.dart', 'functions/index.js', 'pubspec.lock', 'functions/package-lock.json'}.issubset({n for n, _ in files}):
        raise ValueError('Missing required source or lock files.')
    hosting = root / 'build' / 'web'
    if not (hosting / 'main.dart.js').is_file():
        raise ValueError('Build the web application before creating the backup.')
    target.mkdir(parents=True, exist_ok=False)
    source = write_archive(target / 'source.zip', files)
    web = write_archive(target / 'hosting.zip', ((p.relative_to(hosting).as_posix(), p)
                        for p in sorted(hosting.rglob('*')) if p.is_file() and not p.is_symlink()))
    shutil.copyfile(Path(__file__), target / 'backup_tool.py')
    manifest = {'format': 1, 'createdAt': datetime.now(timezone.utc).isoformat(),
                'project': 'grupo-juvenil-morados', 'database': 'mora2',
                'gitHead': git(root, 'rev-parse', 'HEAD'),
                'workingTreeStatus': git(root, 'status', '--short'),
                'scope': 'Application source and compiled Hosting; no live data, accounts, credentials or Git history.',
                'archives': {'source.zip': source, 'hosting.zip': web},
                'artifacts': {name: digest((target / name).read_bytes())
                              for name in ['source.zip', 'hosting.zip', 'backup_tool.py']}}
    (target / 'manifest.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding='utf-8')
    (target / 'README.md').write_text(
        '# Respaldo de aplicación ' + stamp + '\n\n'
        'Incluye código del árbol de trabajo y Hosting compilado. El commit del manifiesto '
        'es una referencia: también se incluyeron los cambios locales y archivos nuevos.\n\n'
        'Desde esta carpeta, con Python 3.10 o superior:\n\n'
        '```powershell\npython backup_tool.py verify --backup .\n'
        'python backup_tool.py restore --backup . --destination C:/ruta/nueva/jv-restaurado\n```\n\n'
        'El destino debe ser nuevo. La herramienta verifica los hashes antes de extraer '
        'y después de restaurar. No elimina, sobrescribe ni despliega nada. '
        'Hosting se restaura en build/web. Consulta docs/RESPALDOS.md dentro del proyecto '
        'restaurado para instalar dependencias y validar.\n\n'
        'No incluye Firestore, Authentication, secretos, variables de entorno reales, '
        'IAM, claves de firma, node_modules, SDK ni historial Git. Las configuraciones '
        'públicas de Firebase sí están incluidas. Los hashes detectan corrupción, '
        'pero no sustituyen una firma de autenticidad.\n', encoding='utf-8')
    verify(target)
    return {'backup': str(target), 'sourceFiles': len(source), 'hostingFiles': len(web)}


def verify(backup):
    manifest = json.loads((backup / 'manifest.json').read_text(encoding='utf-8'))
    if manifest['format'] != 1 or set(manifest['archives']) != {'source.zip', 'hosting.zip'}:
        raise ValueError('Unsupported manifest.')
    if set(manifest['artifacts']) != {'source.zip', 'hosting.zip', 'backup_tool.py'}:
        raise ValueError('Invalid artifact inventory.')
    for name, checksum in manifest['artifacts'].items():
        if digest((backup / name).read_bytes()) != checksum:
            raise ValueError(f'Artifact checksum mismatch: {name}')
    for name, files in manifest['archives'].items():
        with zipfile.ZipFile(backup / name) as archive:
            members = archive.namelist()
            if len(members) != len(set(members)) or set(members) != set(files):
                raise ValueError(f'Archive inventory mismatch: {name}')
            for member in members:
                safe_name(member)
                data = archive.read(member)
                if digest(data) != files[member]['sha256'] or len(data) != files[member]['bytes']:
                    raise ValueError(f'File checksum mismatch: {member}')
    return manifest


def restore(backup, destination):
    manifest = verify(backup)
    if destination.exists():
        raise ValueError('Restore destination must not exist; existing folders are never overwritten.')
    destination.mkdir(parents=True, exist_ok=False)
    for name, files in manifest['archives'].items():
        base = destination if name == 'source.zip' else destination / 'build' / 'web'
        with zipfile.ZipFile(backup / name) as archive:
            for member in files:
                target = base / safe_name(member)
                if not target.resolve().is_relative_to(destination):
                    raise ValueError('Restore path escapes destination.')
                target.parent.mkdir(parents=True, exist_ok=True)
                with target.open('xb') as output:
                    output.write(archive.read(member))
                if digest(target.read_bytes()) != files[member]['sha256']:
                    raise ValueError(f'Restored file checksum mismatch: {member}')
    return {'restored': str(destination), 'verified': True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['create', 'verify', 'restore'])
    parser.add_argument('--root', type=Path, default=Path.cwd())
    parser.add_argument('--backup', type=Path)
    parser.add_argument('--destination', type=Path)
    args = parser.parse_args()
    if args.action == 'create':
        result = create(args.root.resolve())
    elif args.backup is None:
        parser.error('--backup is required')
    elif args.action == 'verify':
        verify(args.backup.resolve())
        result = {'verified': True}
    elif args.destination is None:
        parser.error('--destination is required')
    else:
        result = restore(args.backup.resolve(), args.destination.resolve())
    print(json.dumps(result, ensure_ascii=False))


if __name__ == '__main__':
    main()
