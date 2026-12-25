#!/usr/bin/env python3
"""capture.py — files behind the capture overlay and the finished recordings.

  freeze <output>…               a still of each screen, in a private folder
  crop <still> x y w h <kind>    cut a piece out: kind "save" (Pictures/Screenshots) or "temp"
  clean <folder>                 forget one capture's stills
  clip <video>                   length, size and a preview picture
  trim <video> <from> <to>       a new file with only that part
  gif <video> [<from> <to>]      an animated GIF beside it
  copy-file <file>               the file itself on the clipboard (paste it into a chat)
  bin <file>                     to the Bin, where it can be put back

Each prints one JSON line; {"error": …} when it didn't work. Originals are never changed.
"""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

GIF_SECONDS = 60


def runtime():
    base = Path(os.environ.get('XDG_RUNTIME_DIR', tempfile.gettempdir())) / 'lumen-capture'
    base.mkdir(mode=0o700, exist_ok=True)
    if base.is_symlink() or base.stat().st_uid != os.getuid():
        raise ValueError('Unsafe capture folder')
    return base


def private(value):
    p = Path(value).resolve()
    base = runtime().resolve()
    if p == base or not p.is_relative_to(base):
        raise ValueError('Outside the capture folder')
    return p


def run(args, timeout=600):
    try:
        return subprocess.run(args, capture_output=True, text=True, check=True, timeout=timeout).stdout.strip()
    except FileNotFoundError as exc:
        raise ValueError(f'{args[0]} is not installed') from exc
    except subprocess.TimeoutExpired as exc:
        raise ValueError(f'{args[0]} took too long') from exc
    except subprocess.CalledProcessError as exc:
        lines = (exc.stderr or '').strip().splitlines()
        raise ValueError(lines[-1][-200:] if lines else f'{args[0]} could not finish') from exc


def user_dir(name, fallback):
    try:
        value = subprocess.check_output(['xdg-user-dir', name], text=True).strip()
    except (OSError, subprocess.CalledProcessError):
        value = ''
    return Path(value) if value else Path.home() / fallback


def free_name(p):
    """p, or p-2, p-3… : never on top of something that's there."""
    n, q = 2, p
    while q.exists():
        q = p.with_name(f'{p.stem}-{n}{p.suffix}')
        n += 1
    return q


def freeze(outputs):
    base = runtime()
    for old in base.iterdir():      # left by a shell that stopped halfway
        if old.is_dir() and time.time() - old.stat().st_mtime > 600:
            shutil.rmtree(old, ignore_errors=True)
    folder = base / uuid.uuid4().hex[:12]
    folder.mkdir(mode=0o700)
    # uncompressed: the screen has to freeze the moment you press the key
    jobs = {name: subprocess.Popen(['grim', '-t', 'ppm', '-o', name, str(folder / f'{i}.ppm')], stderr=subprocess.DEVNULL)
            for i, name in enumerate(outputs)}
    shots = {name: str(folder / f'{i}.ppm') for i, (name, job) in enumerate(jobs.items()) if job.wait(timeout=10) == 0}
    if not shots:
        shutil.rmtree(folder, ignore_errors=True)
        raise ValueError('The screen could not be captured')
    return dict(folder=str(folder), shots=shots)


def crop(still, x, y, w, h, kind):
    from PIL import Image
    src = private(still)
    with Image.open(src) as im:
        left, top = max(0, round(float(x))), max(0, round(float(y)))
        right, bottom = min(im.width, round(float(x) + float(w))), min(im.height, round(float(y) + float(h)))
        if right - left < 1 or bottom - top < 1:
            raise ValueError('Nothing selected')
        piece = im.crop((left, top, right, bottom)).convert('RGB')
    if kind == 'save':
        folder = user_dir('PICTURES', 'Pictures') / 'Screenshots'
        folder.mkdir(parents=True, exist_ok=True)
        out = free_name(folder / time.strftime('%Y-%m-%d_%H-%M-%S.png'))
    else:
        out = src.parent / 'piece.png'
    piece.save(out, compress_level=4)
    return dict(path=str(out), width=piece.width, height=piece.height)


def probe(video):
    data = json.loads(run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration:stream=codec_type,width,height',
                           '-of', 'json', str(video)], 20))
    picture = next((s for s in data.get('streams', []) if s.get('codec_type') == 'video'), {})
    return dict(seconds=float(data.get('format', {}).get('duration') or 0),
                width=picture.get('width', 0), height=picture.get('height', 0),
                sound=any(s.get('codec_type') == 'audio' for s in data.get('streams', [])))


def clip(value):
    p = Path(value)
    info = probe(p)
    st = p.stat()
    cache = Path(os.environ.get('XDG_CACHE_HOME') or Path.home() / '.cache') / 'lumen' / 'clips'
    cache.mkdir(parents=True, exist_ok=True)
    thumb = cache / (hashlib.sha256(f'{p}:{st.st_mtime_ns}'.encode()).hexdigest()[:24] + '.jpg')
    if not thumb.exists():
        # a moment in, past any black first frame
        run(['ffmpeg', '-v', 'error', '-y', '-ss', str(min(1, info['seconds'] / 3)), '-i', str(p), '-frames:v', '1',
             '-vf', 'scale=640:-2', str(thumb)], 30)
    return dict(path=str(p), thumb=str(thumb), size=st.st_size, **info)


def amd_render():
    for node in sorted(Path('/sys/class/drm').glob('renderD*')):
        try:
            if (node / 'device/vendor').read_text().strip() == '0x1002':
                return f'/dev/dri/{node.name}'
        except OSError:
            continue
    return None


def span(p, start, end):
    total = probe(p)['seconds']
    a, b = max(0.0, float(start)), min(total, float(end))
    if b - a < 0.2:
        raise ValueError('That part is too short')
    return a, b


def trim(value, start, end):
    p = Path(value)
    a, b = span(p, start, end)
    out = free_name(p.with_name(p.stem + '-trimmed.mp4'))
    head = ['ffmpeg', '-v', 'error', '-y']
    cut = ['-ss', f'{a:.3f}', '-t', f'{b - a:.3f}', '-i', str(p)]
    sound = ['-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart', str(out)]
    tries = []
    device = amd_render()
    if device:
        tries.append(head + ['-vaapi_device', device] + cut + ['-vf', 'format=nv12,hwupload', '-c:v', 'av1_vaapi'] + sound)
    tries.append(head + cut + ['-c:v', 'libsvtav1', '-preset', '9', '-crf', '30', '-pix_fmt', 'yuv420p'] + sound)
    for i, args in enumerate(tries):        # re-encoded, so it starts exactly where you said
        try:
            run(args)
            return dict(message='Trimmed copy saved', path=str(out))
        except ValueError:
            out.unlink(missing_ok=True)
            if i == len(tries) - 1:
                raise


def gif(value, start=None, end=None):
    p = Path(value)
    a, b = span(p, start or 0, end if end is not None else 1e9)
    if b - a > GIF_SECONDS:
        raise ValueError(f'A GIF can be up to {GIF_SECONDS} seconds: trim it first')
    out = free_name(p.with_suffix('.gif'))
    try:
        run(['ffmpeg', '-v', 'error', '-y', '-ss', f'{a:.3f}', '-t', f'{b - a:.3f}', '-i', str(p), '-vf',
             "fps=15,scale='min(960,iw)':-2:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4",
             str(out)])
    except ValueError:
        out.unlink(missing_ok=True)
        raise
    return dict(message='GIF saved', path=str(out))


def copy_file(value):
    p = Path(value).resolve(strict=True)
    with tempfile.TemporaryFile() as errors:
        if subprocess.run(['wl-copy', '--type', 'text/uri-list'], input=(p.as_uri() + '\r\n').encode(),
                          stdout=subprocess.DEVNULL, stderr=errors, timeout=15).returncode:
            raise ValueError('Could not reach the clipboard')
    return dict(message='File copied')


def to_bin(value):
    run(['gio', 'trash', '--', value], 30)
    return dict(message='Moved to the Bin')


def clean(folder):
    shutil.rmtree(private(folder), ignore_errors=True)
    return dict(done=True)


COMMANDS = {'freeze': lambda *a: freeze(a), 'crop': crop, 'clean': clean, 'clip': clip, 'trim': trim, 'gif': gif,
            'copy-file': copy_file, 'bin': to_bin}


def main(argv):
    if not argv or argv[0] not in COMMANDS:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        print(json.dumps(COMMANDS[argv[0]](*argv[1:])), flush=True)
        return 0
    except (OSError, ValueError, TypeError, subprocess.SubprocessError, ImportError) as exc:
        print(json.dumps(dict(error=str(exc))), flush=True)
        return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
