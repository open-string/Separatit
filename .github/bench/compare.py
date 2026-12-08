import argparse, array, hashlib, json, math, os, random, statistics as st, subprocess, zlib
from pathlib import Path

def read(path):
    a=array.array('f');a.frombytes(Path(path).read_bytes());return a
def compare(ref,candidate):
    a,b=read(ref),read(candidate); n=15*48000
    assert len(a)==len(b)==8*n
    results=[]
    for ch in range(8):
        x=a[ch*n:(ch+1)*n];y=b[ch*n:(ch+1)*n]
        signal=sum(v*v for v in x); assert signal>1e-9
        delta=[v-w for v,w in zip(x,y)]
        err=math.sqrt(sum(v*v for v in delta)/signal)
        peak=max(map(abs,delta))
        assert math.isfinite(err) and math.isfinite(peak)
        results.append(dict(rel_rms=err,peak_diff=peak))
    return results
def golden(wave,fixture):
    n=720000; offsets=sorted(random.Random(1985).sample(range(48000,48000*4-4),128))
    # Use the project's own offset convention.
    import importlib.util
    source=Path('engine/tools/check_scnet.py')
    if not source.is_file():return None
    spec=importlib.util.spec_from_file_location('reference',str(source));mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
    expected=read(fixture); got=mod.samples(Path(wave),48000);width=len(expected)//8
    assert len(got)==len(expected)
    return [math.sqrt(sum((a-b)**2 for a,b in zip(got[c*width:(c+1)*width],expected[c*width:(c+1)*width])) /
                      sum(b*b for b in expected[c*width:(c+1)*width])) for c in range(8)]
def run():
    ap=argparse.ArgumentParser()
    ap.add_argument('--bins',default='bins');ap.add_argument('--model',default='models/scnet_plain_t80_f32.gguf')
    ap.add_argument('--out',default='ab-results');ap.add_argument('--no-live',action='store_true')
    ap.add_argument('--controlled-clock',action='store_true')
    ap.add_argument('--kinds',nargs='+',default=['base','new','tile','tile','new','base'])
    args=ap.parse_args()
    out=Path(args.out);out.mkdir(exist_ok=True)
    src=Path(__file__).with_name('seed-48k.z');seed=zlib.decompress(src.read_bytes());half=len(seed)//2
    audio=b''.join((channel*8)[:15*48000*4] for channel in (seed[:half],seed[half:]))
    assert hashlib.sha256(audio).hexdigest()=='df8a6b67ae5e12079d40f52aac48509b53e6aff953891fc569eb8503c42b4adc'
    input_file=out/'test-15s.f32';input_file.write_bytes(audio)
    assert hashlib.sha256(Path(args.model).read_bytes()).hexdigest()=='bd43949784a40b85528b15a8027ece4167ddeab98012169b4cb8f97b56fd55a1'
    times=[]; waves={};quality={}
    def trial(kind,mode,filename,delay=None,clock_scale=None):
        exe=(Path(args.bins)/(kind+('.exe' if os.name=='nt' else ''))).resolve()
        cmd=[str(exe),args.model,str(input_file),mode,str(filename)]
        if delay is not None:cmd.append(str(delay))
        if clock_scale is not None:cmd.append(str(clock_scale))
        result=subprocess.run(cmd,text=True,capture_output=True)
        if result.returncode:print(result.stderr,flush=True);result.check_returncode()
        d=json.loads(next(l[7:] for l in result.stdout.splitlines() if l.startswith('RESULT ')))
        d['kind']=kind;times.append(d)
        print('AB_RUN '+json.dumps(d),flush=True)
        return d
    if args.controlled_clock:
        # Give the two-vCPU VM time to finish every callback at a common playback delay.
        for kind in ('base','new','tile'):
            wav=out/(kind+'.f32')
            row=trial(kind,'live',wav,delay=2000,clock_scale=3.5)
            assert row['delay_frames']==96000 and row['starved_frames']==row['input_dropped_frames']==0
            if kind!='base':
                q=compare(out/'base.f32',wav)
                gold=golden(wav,Path('engine/tools/fixtures/scnet-48000.f32'))
                print('AB_FIXED_QUALITY '+kind+' '+json.dumps({'channels':q,'golden_relative_rms':gold}),flush=True)
                assert max(x['rel_rms'] for x in q)<1e-4 and max(gold)<.002
        return
    for kind in args.kinds:
        filename=out/(kind+'.f32')
        trial(kind,'offline',filename if kind not in waves else '-')
        if kind not in waves:
            waves[kind]=filename
            if kind!='base':
                q=compare(waves['base'],filename)
                gold=golden(filename,Path('engine/tools/fixtures/scnet-48000.f32'))
                print('AB_QUALITY '+kind+' '+json.dumps({'channels':q,'golden_relative_rms':gold}),flush=True)
                assert max(x['rel_rms'] for x in q)<1e-4 and (not gold or max(gold)<.002)
                quality[kind]=q
    summary={}
    for k in waves:
        rows=[d for d in times if d['kind']==k]
        assert len({(d['frames'],d['engine_delay_frames'],d['step_ms']) for d in times})==1
        ms=sorted(v for d in rows for v in d['pass_ms'])
        cpu=st.mean(d['cpu_s'] for d in rows); wall=st.mean(d['wall_s'] for d in rows)
        summary[k]=dict(cpu_s=cpu,elapsed_s=wall,cpu_s_per_audio_s=cpu/(rows[0]['frames']/48000),
                        p95_ms=ms[math.ceil(.95*len(ms))-1])
    print('AB_SUMMARY '+json.dumps(summary),flush=True)
    if not args.no_live:
        choices=[k for k in waves if k!='base']
        k=min(choices,key=lambda choice:summary[choice]['cpu_s'])
        print('AB_LIVE_VARIANT '+k,flush=True)
        for i,kind in enumerate(['base',k,k,'base']):
            filename=out/('live-'+str(i)+'.f32')
            row=trial(kind,'live',filename)
            if row['starved_frames']==0:
                assert row['input_dropped_frames']==0
                cmp=compare(waves[kind],filename)
                assert max(x['rel_rms'] for x in cmp)<1e-4
                print('AB_LIVE_QUALITY '+kind+' '+json.dumps(cmp),flush=True)
    (out/'result.json').write_text(json.dumps({'summary':summary,'runs':times,'quality':quality},indent=2))
if __name__=='__main__':run()
