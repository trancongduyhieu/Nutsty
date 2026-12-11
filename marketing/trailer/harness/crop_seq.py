"""crop_seq.py SRC DST SCALE x,y,w,h  -- crop a PNG sequence (box in points) in parallel."""
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from PIL import Image
src, dst, scale = Path(sys.argv[1]), Path(sys.argv[2]), float(sys.argv[3])
x, y, w, h = (round(float(v) * scale) for v in sys.argv[4].split(","))
def one(p):
    Image.open(p).crop((x, y, x + w, y + h)).save(dst / p.name, optimize=False, compress_level=3)
if __name__ == "__main__":
    dst.mkdir(parents=True, exist_ok=True)
    for old in dst.glob("*.png"):
        old.unlink()
    # 4 workers: a 6x frame is ~45 MB decoded, a pool per core ran the machine out of memory
    with ProcessPoolExecutor(max_workers=4) as ex:
        list(ex.map(one, sorted(src.glob("f*.png")), chunksize=8))
    print(dst, len(list(dst.glob("*.png"))))
