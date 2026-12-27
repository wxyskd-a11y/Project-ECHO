import os,sys,subprocess,io,base64,json,hashlib
from functools import lru_cache
from pathlib import Path

root=Path.cwd()
pipe=os.dup(1)
os.dup2(2,1)
repo=root/'GPT-SoVITS'
os.chdir(repo)
sys.path[:0]=[str(repo),str(repo/'GPT_SoVITS')]
_cpu_threads=str(min(12,max(4,(os.cpu_count() or 8)//2)))
os.environ.update(
    TORCH_FORCE_WEIGHTS_ONLY_LOAD='1',
    HF_HUB_OFFLINE='1',
    OMP_NUM_THREADS=os.environ.get('OMP_NUM_THREADS',_cpu_threads),
    MKL_NUM_THREADS=os.environ.get('MKL_NUM_THREADS',_cpu_threads),
)

import torch,utils,jieba,jieba.posseg
torch.serialization.add_safe_globals([utils.HParams])
sys.modules['jieba_fast']=jieba
sys.modules['jieba_fast.posseg']=jieba.posseg
import imageio_ffmpeg
import tools.portable_runtime as runtime
runtime.FFMPEG_EXE=Path(imageio_ffmpeg.get_ffmpeg_exe())
from TTS_infer_pack.TTS import TTS,TTS_Config
import soundfile as sf,numpy as np
from text.LangSegmenter import LangSegmenter
LangSegmenter.getTexts=staticmethod(lambda text,*args:[dict(lang='ja',text=text)])

_req_dev=os.environ.get('ECHO_VOICE_DEVICE','auto').strip().lower()
USE_CUDA=(_req_dev!='cpu') and torch.cuda.is_available()
if USE_CUDA:
    torch.backends.cuda.matmul.allow_tf32=True
    torch.backends.cudnn.allow_tf32=True
    torch.backends.cudnn.benchmark=True
_req_half=os.environ.get('ECHO_VOICE_HALF','auto').strip().lower()
USE_HALF=USE_CUDA and (_req_half not in ('0','false','no','off'))
print(f'PersonaSpeech device={"cuda" if USE_CUDA else "cpu"} half={USE_HALF} threads={_cpu_threads}',file=sys.stderr,flush=True)

class JapaneseTTS(TTS):
    def init_bert_weights(self,base_path):
        # The all_ja frontend uses zero BERT features.
        self.bert_model=self.bert_tokenizer=None

@lru_cache(maxsize=2)
def _ref_info(who):
    ref=root/who/'reference'
    return str(ref/'reference.wav'),(ref/'reference.txt').read_text(encoding='utf-8-sig').strip()

@lru_cache(maxsize=2)
def load_voice(who):
    d=root/who
    version='v2' if who=='claude' else 'v5turbo'
    attempts=[]
    if USE_CUDA:
        if USE_HALF:
            attempts.append(('cuda',True))
        attempts.append(('cuda',False))
    attempts.append(('cpu',False))
    last_err=None
    for dev,half in attempts:
        try:
            config=TTS_Config({'custom':dict(
                TTS_Config.default_configs[version],
                device=dev,
                is_half=half,
                t2s_weights_path=str(next(d.glob('*.ckpt'))),
                vits_weights_path=str(next(d.glob('*.pth'))),
            )})
            config.configs_path=str(d/'local.yaml')
            tts=JapaneseTTS(config)
            # Pre-extract reference semantic & spectrogram tensors once onto device.
            ref_wav,_=_ref_info(who)
            tts.set_ref_audio(ref_wav)
            print(f'PersonaSpeech loaded {who} ({version}) on {dev} half={half}',file=sys.stderr,flush=True)
            return tts
        except Exception as exc:
            last_err=exc
            print(f'PersonaSpeech load fallback {who} on {dev} half={half}: {exc}',file=sys.stderr,flush=True)
            if dev=='cuda':
                try: torch.cuda.empty_cache()
                except Exception: pass
    raise last_err

def claude_tempo(x,sr):
    # Same tempo and 320 ms pause cap as the approved audition.
    n=sr//100
    quiet=np.max(abs(x[:len(x)//n*n].reshape(-1,n)),axis=1)<.009
    edges=np.where(np.diff(np.r_[False,quiet,False].astype(int)))[0].reshape(-1,2)
    for a,b in edges[::-1]:
        if b-a>32:
            i,j=(a+16)*n,(b-16)*n
            r=np.linspace(0,1,n)
            x=np.r_[x[:i],x[i:i+n]*(1-r)+x[j:j+n]*r,x[j+n:]]
    raw=subprocess.run([str(runtime.FFMPEG_EXE),'-loglevel','error','-f','f32le','-ar',str(sr),
        '-ac','1','-i','pipe:0','-af','atempo=1.15','-f','s16le','pipe:1'],
        input=x.astype('float32').tobytes(),stdout=subprocess.PIPE,check=True,
        creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)).stdout
    return np.frombuffer(raw,dtype='<i2')

def _normalize_ja_readings(text):
    for src, dst in (
        ('Claude', 'クロード'),
        ('牧瀬紅莉栖', 'まきせくりす'),
        ('牧濑红莉栖', 'まきせくりす'),
        ('紅莉栖', 'くりす'),
        ('红莉栖', 'くりす'),
        ('你好', 'ニーハオ'),
        ('专注', 'しゅうちゅう'),
        ('计划', 'けいかく'),
    ):
        text = text.replace(src, dst)
    return text

def _synthesize_uncached(who,text):
    ref_wav,prompt=_ref_info(who)
    tts=load_voice(who)
    spoken=_normalize_ja_readings(text)
    with torch.inference_mode():
        stream=tts.run(dict(
            text=spoken,
            text_lang='all_ja',
            ref_audio_path=ref_wav,
            prompt_text=prompt,
            prompt_lang='all_ja',
            text_split_method='cut5',
            fragment_interval=0.18,
            speed_factor=1.0,
            seed=42,
            sample_steps=4,
            parallel_infer=False,
            batch_size=1,
        ))
        frames=list(stream)
    sr=frames[0][0]
    x=np.concatenate([v for _,v in frames])
    if not np.isfinite(x).all() or not np.any(x):
        raise ValueError('empty synthesis')
    if who=='claude':
        x=claude_tempo(x.astype(float)/32768 if x.dtype==np.int16 else x,sr)
    buf=io.BytesIO()
    sf.write(buf,x,sr,format='WAV',subtype='PCM_16')
    return buf.getvalue()

_warmed=set()

def warm_voice(who):
    load_voice(who)
    if who not in _warmed:
        _warmed.add(who)
        if USE_CUDA:
            # Capture CUDA Graph and cuDNN autotune kernels during background warmup.
            try: _synthesize_uncached(who,'うん。')
            except Exception as exc: print(f'PersonaSpeech warm prime {who}: {exc}',file=sys.stderr,flush=True)

@lru_cache(maxsize=64)
def speak(who,text):
    if who not in ('claude','kurisu') or not 0<len(text)<=600:
        raise ValueError('invalid request')
    return _synthesize_uncached(who,text)

def _collect_prepare_lines(lines_json=None):
    catalog={'claude':[],'kurisu':[]}
    def add(who,line):
        if who in catalog and line and line.strip() and line not in catalog[who]:
            catalog[who].append(line)
    if lines_json:
        raw=json.loads(Path(lines_json).read_text(encoding='utf-8-sig'))
        for who in ('claude','kurisu'):
            for line in raw.get(who,[]):
                add(who,str(line))
        return catalog
    personas=Path(__file__).resolve().parents[1]/'Echo.Persona'/'personas.json'
    for p in json.loads(personas.read_text(encoding='utf-8-sig')):
        who=p['id']
        if who not in ('claude','kurisu'): continue
        for key in ['greeting','welcome','rest','finish','success','praise','struggle','study','assistant','fallback']:
            add(who,p.get(key,''))
        if p.get('focus'):
            for mins in (5,15,25,30,45,60):
                add(who,p['focus'].replace('{minutes}',str(mins)))
    return catalog

if __name__=='__main__':
    args=sys.argv[1:]
    if args and args[0]=='--prepare':
        # Only shipped persona / built-in lines are cached. Never persist conversation text.
        lines_json=None
        force='--force' in args
        if '--lines-json' in args:
            idx=args.index('--lines-json')
            if idx+1<len(args): lines_json=args[idx+1]
        catalog=_collect_prepare_lines(lines_json)
        built=skipped=0
        for who in ('claude','kurisu'):
            for text in catalog[who]:
                path=root/who/'lines'/('v1-'+hashlib.sha256(text.encode('utf-8')).hexdigest()+'.wav')
                path.parent.mkdir(exist_ok=True)
                if path.exists() and not force:
                    skipped+=1
                    continue
                tmp=path.with_suffix('.tmp')
                tmp.write_bytes(_synthesize_uncached(who,text))
                tmp.replace(path)
                built+=1
                print(f'built {who}: {text[:24]}',flush=True)
        print(f'prepare done: built={built} skipped={skipped}',flush=True)
    else:
        out=os.fdopen(pipe,'wb',buffering=0)
        for line in sys.stdin:
            line=line.strip()
            if not line: continue
            try:
                cmd,arg=line.split('|',1)
                if cmd=='WARM':
                    who=arg.strip().lower()
                    if who not in ('claude','kurisu'):
                        raise ValueError('invalid warmup persona')
                    warm_voice(who)
                    reply=b'OK'
                else:
                    audio=speak(cmd,base64.b64decode(arg).decode('utf-8'))
                    reply=base64.b64encode(audio)
            except Exception as exc:
                print(f'PersonaSpeech error: {exc}',file=sys.stderr,flush=True)
                reply=b'ERROR'
            out.write(reply+b'\n')
