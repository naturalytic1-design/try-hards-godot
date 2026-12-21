#!/usr/bin/env python3
"""Original procedural footstep synthesis: step_metal/dirt/sand
{a,b}.ogg. No third-party recording or sample — layered noise +
material resonance generated here, encoded mono OGG Vorbis via
ffmpeg. Licence: original work for Try Hards, ships with the game
(see audio/README.md). Re-run: python3 tools/gen_footstep_synth.py
"""
import math, random, struct, subprocess, os
RATE=44100
OUT=os.path.expanduser("~/workspace/bo6-swarm-dec21/audio-wt/audio")
def write(name, samples):
    peak=max(abs(s) for s in samples) or 1
    samples=[s/peak*0.85 for s in samples]
    wav=f"/tmp/{name}.wav"
    with open(wav,"wb") as f:
        data=b"".join(struct.pack("<h",int(max(-1,min(1,s))*32767)) for s in samples)
        f.write(b"RIFF"+struct.pack("<I",36+len(data))+b"WAVEfmt "+struct.pack("<IHHIIHH",16,1,1,RATE,RATE*2,2,16)+b"data"+struct.pack("<I",len(data))+data)
    subprocess.run(["ffmpeg","-y","-v","error","-i",wav,"-c:a","libvorbis","-q:a","4",f"{OUT}/{name}.ogg"],check=True)
    print(name, len(samples)/RATE)
def metal(seed, base):
    r=random.Random(seed); n=int(RATE*0.28); out=[]; lp=0
    partials=[(base,0.5,28),(base*2.76,0.32,42),(base*5.4,0.18,70),(base*8.9,0.08,110)]
    for i in range(n):
        t=i/RATE; noise=r.uniform(-1,1); lp=lp*0.6+noise*0.4
        v=lp*math.exp(-t*90)*0.7 + sum(a*math.sin(2*math.pi*f*t)*math.exp(-t*d) for f,a,d in partials)
        out.append(v*min(1,t*400))
    return out
def dirt(seed, crunch):
    r=random.Random(seed); n=int(RATE*0.22); out=[]; lp=0; lp2=0
    for i in range(n):
        t=i/RATE; noise=r.uniform(-1,1)
        lp=lp*0.82+noise*0.18; lp2=lp2*0.45+noise*0.55
        grain=1.0 if r.random()<crunch else 0.25  # gravel grains
        env=math.exp(-t*22)*(1-math.exp(-t*180))
        out.append((lp*1.4+(lp2-lp)*0.5*grain)*env)
    return out
def sand(seed):
    r=random.Random(seed); n=int(RATE*0.30); out=[]; lp=0; bp=0
    for i in range(n):
        t=i/RATE; noise=r.uniform(-1,1)
        lp=lp*0.93+noise*0.07; bp=bp*0.75+noise*0.25
        env=math.sin(math.pi*min(1,t/0.30))**1.5
        out.append(((bp-lp)*1.6+lp*0.5)*env)
    return out
write("step_metal_a",metal(11,612)); write("step_metal_b",metal(23,548))
write("step_dirt_a",dirt(31,0.10)); write("step_dirt_b",dirt(47,0.16))
write("step_sand_a",sand(53)); write("step_sand_b",sand(71))
