"""Regenerate bundled stories in actor-sized batches. The project contains the finished recordings."""
import argparse
import json
import subprocess
import time
import shutil
from pathlib import Path

from speech import ROOT, PREVIEW, VOICES, batch, model, encode, np, mx, usable

CATALOG = json.loads((ROOT.parent / "Luma" / "Letters.json").read_text())
TEXTS = [story["lines"] for story in CATALOG["stories"]] + [CATALOG["demo"], [PREVIEW]]


def run(dest, size, seed):
    dest.mkdir(exist_ok=True, parents=True)
    model()
    mx.set_cache_limit(1024**3)
    jobs=[]
    for n, lines in enumerate(TEXTS[:-1]):
        for first, line in enumerate(lines):
            for slot in range(len(VOICES)):
                path=dest/f"segment-{slot}-{n}-{first}.npy"
                if not path.exists():
                    jobs.append((path, slot, line))
    jobs.sort(key=lambda j:len(j[-1]))
    t=time.time()
    for step in range(0,len(jobs),size):
        group=jobs[step:step+size]
        for attempt in range(3):
            if not group:
                break
            for idx, audio in batch([(s,text) for path,s,text in group],seed+step+attempt):
                path,slot,text = group[idx]
                if usable(slot, text, audio):
                    print(path.name,round(len(audio)/24000,1),"s",round(time.time()-t,1),"elapsed",flush=True)
                    np.save(path,audio)
            group = [entry for entry in group if not entry[0].exists()]
        if group:
            raise ValueError(f"New takes required: {[path.name for path, _, _ in group]}")
        mx.clear_cache()
    assemble(dest)


def assemble(dest):
    library = ROOT.parent / "Luma"
    current = json.loads((library / "Narrations.json").read_text())
    timeline = []
    for slot in range(len(VOICES)):
        durations = []
        for n, lines in enumerate(TEXTS[:-1]):
            waveform, timings = [], []
            for pos in range(len(lines)):
                a=np.load(dest/f"segment-{slot}-{n}-{pos}.npy")
                a=np.pad(a,(3600 if pos==0 else 1200, 11400 if pos+1!=len(lines) else 11040))
                waveform.append(a)
                timings.append(len(a)/24000)
            stem=dest/f"read-{slot}-{n}"
            wav=stem.with_suffix(".wav")
            wav.write_bytes(encode(np.concatenate(waveform)))
            subprocess.run(["afconvert","-f","m4af","-d","alac",str(wav),str(stem.with_suffix(".m4a"))],check=True)
            durations.append([round(float(v),6) for v in timings])
        # Preserve the exact preview used as the voice reference.
        preview = library / f"read-{slot}-9.m4a"
        if dest.resolve() != library.resolve():
            shutil.copyfile(preview, dest / preview.name)
        durations.append(current[slot][9])
        timeline.append(durations)
    (dest/"Narrations.json").write_text(json.dumps(timeline,indent=2)+"\n")


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("output",type=Path)
    parser.add_argument("--size",type=int,default=12)
    parser.add_argument("--seed",type=int,default=851)
    opt=parser.parse_args()
    run(opt.output,opt.size,opt.seed)
