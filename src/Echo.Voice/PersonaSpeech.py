import os,sys,io,base64,json,hashlib,re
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

@lru_cache(maxsize=8)
def _load_ref_pair(who,variant='default'):
    ref=root/who/'reference'
    if variant and variant!='default':
        wav=ref/f'ref_{variant}.wav'
        txt=ref/f'ref_{variant}.txt'
        if wav.is_file() and txt.is_file():
            return str(wav),txt.read_text(encoding='utf-8-sig').strip()
    return str(ref/'reference.wav'),(ref/'reference.txt').read_text(encoding='utf-8-sig').strip()

def _primary_ref(who,style='neutral'):
    if who=='claude':
        # Fuse crisp conversational rhythm (ref_bright) with velvety warm timbre (ref_warm)
        # across all Claude styles so comfort lines stay intimate without dropped clauses or gasps.
        wav,prompt=_load_ref_pair('claude','bright')
        warm_wav,_=_load_ref_pair('claude','warm')
        aux=[warm_wav] if warm_wav!=wav and Path(warm_wav).is_file() else []
        return wav,prompt,aux
    if who=='gpt':
        # Dedicated Sawashiro Miyuki (Ei/Shogun) fine-tuned model: cool refined primary + warm timbre anchor!
        primary_key='warm' if style=='warm' else 'cool'
        aux_key='cool' if primary_key=='warm' else 'warm'
        wav,prompt=_load_ref_pair('gpt',primary_key)
        aux_wav,_=_load_ref_pair('gpt',aux_key)
        aux=[aux_wav] if aux_wav!=wav and Path(aux_wav).is_file() else []
        return wav,prompt,aux
    # Kurisu uses ref_tight (1.0s dead gap compressed to 0.25s natural breath) across all styles.
    wav,prompt=_load_ref_pair('kurisu','tight')
    return wav,prompt,[]

@lru_cache(maxsize=3)
def load_voice(who):
    d=root/who
    version='v2' if who in ('claude','gpt') else 'v5turbo'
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
            ref_wav,_,_=_primary_ref(who)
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

_JA_READINGS=(
    ('Claude','クロード'),
    ('claude','クロード'),
    ('GPT 龙娘','ジーピーティー'),
    ('GPT龙娘','ジーピーティー'),
    ('GPT','ジーピーティー'),
    ('小藍雲','あおいくも'),
    ('小蓝云','あおいくも'),
    ('月下拾光','げっかしゅうこう'),
    ('ECHO','エコー'),
    ('Live2D','ライブツーディー'),
    ('GitHub','ギットハブ'),
    ('牧瀬紅莉栖','まきせくりす'),
    ('牧濑红莉栖','まきせくりす'),
    ('紅莉栖','くりす'),
    ('红莉栖','くりす'),
    ('筋が通って','すじがとおって'),
    ('筋が通った','すじがとおった'),
    ('筋が通る','すじがとおる'),
    ('筋が通ら','すじがとおら'),
    ('一行ずつ','いちぎょうずつ'),
    ('一つ書き留めたら','ひとつかきとめたら'),
    ('i と sum','アイ と サム'),
    ('ふふっ','ふふ'),
    ('你好','ニーハオ'),
    ('专注','しゅうちゅう'),
    ('计划','けいかく'),
)

def _normalize_ja_readings(text):
    text=re.sub(r'(?si)^\[EMO\s*:\s*[a-z]+\]\s*','',text.strip())
    for src,dst in _JA_READINGS:
        text=text.replace(src,dst)
    # Collapse full-width spaces so GPT-SoVITS does not insert robotic gaps.
    text=re.sub(r'[ \t\u3000]+',' ',text).strip()
    return text

_CLAUDE_COMFORT_KEYS=(
    'お疲れ','おつかれ','休','無理','大丈夫','ゆっくり','眠','おやすみ','こんばんは',
    '夜も遅','息を吐','肩の力','焦らなく','静か','そばに','見守','明かり','おかえり',
    '温かい','ふう','疲れた','深呼吸',
)
_CLAUDE_JOY_KEYS=(
    'ふふ','やった','ありがとう','うれし','嬉し','なで','花','照れ','笑','元気',
    'やっほ','おはよう','すごい','よかった','いい調子','その調子','！','!',
)
_KURISU_SHY_KEYS=(
    'な、何','べ、別','きゅ、急','照','どきどき','暑いわ','褒め','嬉しくなんか',
    '助手って呼ばないで','助手じゃない','乱れる','乱さないで','なで','前髪',
    'どけて','怒ってない','ぷっ','！','!',
)
_KURISU_CARE_KEYS=(
    '休','疲れ','冷め','夜も遅','肩の力','ここにいるから','おかえり','静かに待',
    '急ぐことは','ふう','コーヒー','お疲れ','無理','深呼吸','大丈夫','おやすみ',
)
_GPT_WARM_KEYS=(
    'お疲れ','おつかれ','休','無理','大丈夫','ゆっくり','眠','おやすみ','おかえり',
    'そばに','見守','温かい','肩の力','深呼吸','少しだけ','優しい','月下','雲海',
)
_GPT_TEASE_KEYS=(
    'ふふ','べ、別','別に','仕方ない','勘違い','褒め','照れ','触らないで','しっぽ','角',
    '小藍雲','あおいくも','！','!','やれやれ','ばか',
)

_PROFILES={
    ('claude','comfort'): dict(
        speed_factor=0.96,temperature=0.86,top_p=0.88,top_k=14,
        repetition_penalty=1.24,sample_steps=4,gap_sec=0.27,
    ),
    ('claude','joy'): dict(
        speed_factor=1.03,temperature=0.92,top_p=0.91,top_k=17,
        repetition_penalty=1.22,sample_steps=4,gap_sec=0.21,
    ),
    ('claude','neutral'): dict(
        speed_factor=1.00,temperature=0.89,top_p=0.90,top_k=15,
        repetition_penalty=1.24,sample_steps=4,gap_sec=0.24,
    ),
    ('kurisu','shy'): dict(
        speed_factor=1.01,temperature=0.95,top_p=0.92,top_k=18,
        repetition_penalty=1.20,sample_steps=8,gap_sec=0.24,
    ),
    ('kurisu','care'): dict(
        speed_factor=0.97,temperature=0.91,top_p=0.91,top_k=15,
        repetition_penalty=1.22,sample_steps=8,gap_sec=0.28,
    ),
    ('kurisu','neutral'): dict(
        speed_factor=1.00,temperature=0.91,top_p=0.90,top_k=15,
        repetition_penalty=1.23,sample_steps=8,gap_sec=0.24,
    ),
    ('gpt','cool'): dict(
        speed_factor=1.01,temperature=0.86,top_p=0.88,top_k=14,
        repetition_penalty=1.24,sample_steps=4,gap_sec=0.22,
    ),
    ('gpt','warm'): dict(
        speed_factor=0.98,temperature=0.85,top_p=0.88,top_k=14,
        repetition_penalty=1.24,sample_steps=4,gap_sec=0.25,
    ),
    ('gpt','tease'): dict(
        speed_factor=1.03,temperature=0.90,top_p=0.90,top_k=16,
        repetition_penalty=1.22,sample_steps=4,gap_sec=0.20,
    ),
}

_CLAUDE_EMO_MAP={
    'comfort':'comfort','care':'comfort','sad':'comfort',
    'happy':'joy','joy':'joy','shy':'joy','surprised':'joy',
    'smile':'neutral','focus':'neutral','angry':'neutral','neutral':'neutral',
}
_KURISU_EMO_MAP={
    'shy':'shy','angry':'shy','surprised':'shy',
    'comfort':'care','care':'care','sad':'care',
    'smile':'neutral','happy':'neutral','joy':'neutral','focus':'neutral','neutral':'neutral',
}
_GPT_EMO_MAP={
    'gentle':'warm','comfort':'warm','care':'warm','sad':'warm','hurt':'warm','sleepy':'warm','smile':'warm',
    'smirk':'tease','proud':'tease','tsundere':'tease','shy':'tease','puff':'tease','jealous':'tease','surprised':'tease','happy':'tease','joy':'tease',
    'daily':'cool','serious':'cool','focus':'cool','disdain':'cool','speechless':'cool','angry':'cool','neutral':'cool',
}

def _select_voice_style(who,text,emotion=''):
    emo=(emotion or '').strip().lower()
    if emo:
        emap=_CLAUDE_EMO_MAP if who=='claude' else (_GPT_EMO_MAP if who=='gpt' else _KURISU_EMO_MAP)
        mapped=emap.get(emo)
        if mapped:
            return mapped
    if who=='claude':
        if any(k in text for k in _CLAUDE_COMFORT_KEYS):
            return 'comfort'
        if any(k in text for k in _CLAUDE_JOY_KEYS):
            return 'joy'
        return 'neutral'
    if who=='gpt':
        if any(k in text for k in _GPT_WARM_KEYS):
            return 'warm'
        if any(k in text for k in _GPT_TEASE_KEYS):
            return 'tease'
        return 'cool'
    if any(k in text for k in _KURISU_SHY_KEYS):
        return 'shy'
    if any(k in text for k in _KURISU_CARE_KEYS):
        return 'care'
    return 'neutral'

def _split_long_clause(sentence,limit=56):
    if len(sentence)<=limit:
        return [sentence]
    mid=len(sentence)//2
    best=-1
    best_dist=10**9
    for idx,ch in enumerate(sentence):
        if ch in '、，,' and 12<=idx<=len(sentence)-10:
            dist=abs(idx-mid)
            if dist<best_dist:
                best_dist=dist
                best=idx
    if best==-1:
        return [sentence]
    left=sentence[:best+1].strip()
    right=sentence[best+1:].strip()
    return _split_long_clause(left,limit)+_split_long_clause(right,limit)

def _split_sentences_natural(text):
    # Split ONLY on real sentence terminators (。！？!?), NEVER chopping normal commas.
    cleaned=re.sub(r'\r\n?|\n+','。',text.strip())
    cleaned=re.sub(r'。{2,}','。',cleaned)
    raw_parts=re.findall(r'[^。！？!?]+[。！？!?]*',cleaned)
    parts=[]
    for p in raw_parts:
        p=p.strip()
        if not p:
            continue
        if not re.search(r'[ぁ-ゖァ-ヺ一-龯々a-zA-Z0-9]',p):
            if parts:
                parts[-1]+=p
            continue
        parts.extend(_split_long_clause(p))
    # Merge ultra-short fragments (<= 5 chars) directly with no synthetic space.
    merged=[]
    for p in parts:
        if merged and len(merged[-1])<=5 and len(merged[-1])+len(p)<=38:
            merged[-1]=merged[-1]+p
        elif merged and len(p)<=5 and len(merged[-1])+len(p)<=38:
            merged[-1]=merged[-1]+p
        else:
            merged.append(p)
    return merged or [text.strip()]

def _fade_edge(x,sr,fade_ms=14):
    x=x.astype(np.float32).copy()
    n=min(int(sr*fade_ms/1000.0),len(x)//4)
    if n>1:
        r=np.linspace(0.0,1.0,n,dtype=np.float32)
        x[:n]*=r
        x[-n:]*=r[::-1]
    return x

def _trim_silence(x,sr,thresh=0.007,pad_ms=25):
    win=max(1,int(sr*0.01))
    n=len(x)//win
    if n<4:
        return x
    rms=np.sqrt(np.mean(x[:n*win].reshape(n,win)**2,axis=1))
    voiced=np.where(rms>thresh)[0]
    if len(voiced)==0:
        return x
    pad=int(sr*pad_ms/1000.0)
    a=max(0,int(voiced[0]*win)-pad)
    b=min(len(x),int((voiced[-1]+1)*win)+pad)
    return x[a:b]

def _longest_internal_silence(x,sr,thresh=0.009):
    win=max(1,int(sr*0.02))
    n=len(x)//win
    if n<6:
        return 0.0
    rms=np.sqrt(np.mean(x[:n*win].reshape(n,win)**2,axis=1))
    quiet=rms<thresh
    edges=np.where(np.diff(np.r_[False,quiet,False].astype(int)))[0].reshape(-1,2)
    longest=0
    for a,b in edges:
        if a==0 or b==n:
            continue
        if b-a>longest:
            longest=b-a
    return longest*0.02

def _chunk_health_score(x,sr,sentence):
    if len(x)==0 or not np.isfinite(x).all() or not np.any(x):
        return False,100.0
    dur=len(x)/float(sr)
    n_ch=len(re.findall(r'[ぁ-ゖァ-ヺ一-龯々a-zA-Z0-9]',sentence))
    pen=0.0
    if n_ch>=8:
        min_dur=max(0.70,n_ch*0.085)
        if dur<min_dur:
            pen+=(min_dur-dur)*4.0
    if n_ch>=5:
        max_dur=max(4.2,n_ch*0.42)
        if dur>max_dur:
            pen+=(dur-max_dur)*2.0
    max_gap=_longest_internal_silence(x,sr)
    if max_gap>0.85:
        pen+=(max_gap-0.85)*3.0
    return pen==0.0,pen

def _join_chunks(chunks,sr,gap_sec):
    if len(chunks)==1:
        return _fade_edge(chunks[0],sr,12)
    gap=np.zeros(int(sr*gap_sec),dtype=np.float32)
    out=[]
    for i,c in enumerate(chunks):
        out.append(_fade_edge(c,sr,14))
        if i<len(chunks)-1:
            out.append(gap)
    return np.concatenate(out)

# Repeated greetings and common phrases are reusable across longer replies.
@lru_cache(maxsize=64)
def _render_clause(who,style,s,tempo_key=100):
    ref_wav,prompt,aux_refs=_primary_ref(who,style)
    tts=load_voice(who)
    cfg=_PROFILES[who,style]
    # Native VITS latent speed scaling avoids WSOLA / atempo metallic artifacts completely.
    eff_speed=round(max(0.75,min(1.30,cfg['speed_factor']*(tempo_key/100.0))),3)
    base_seed=101+(int(hashlib.sha256(f'{who}:{style}:{s}'.encode('utf-8')).hexdigest()[:8],16)%9000)
    best_arr=None
    best_pen=1e9
    for offset in (0,37):
        params=dict(
            text=s,
            text_lang='all_ja',
            ref_audio_path=ref_wav,
            prompt_text=prompt,
            prompt_lang='all_ja',
            aux_ref_audio_paths=aux_refs,
            text_split_method='cut0',
            speed_factor=eff_speed,
            top_k=cfg['top_k'],
            top_p=cfg['top_p'],
            temperature=cfg['temperature'],
            repetition_penalty=cfg['repetition_penalty'],
            seed=base_seed+offset,
            sample_steps=cfg['sample_steps'],
            parallel_infer=False,
            batch_size=1,
        )
        with torch.inference_mode():
            frames=list(tts.run(params))
        if not frames:
            continue
        sr=frames[0][0]
        arr=np.concatenate([v for _,v in frames])
        if arr.dtype==np.int16:
            arr=arr.astype(np.float32)/32768.0
        else:
            arr=arr.astype(np.float32)
        arr=_trim_silence(arr,sr)
        ok,pen=_chunk_health_score(arr,sr,s)
        if pen<best_pen:
            best_pen=pen
            best_arr=arr
        if ok:
            break
    if best_arr is None or len(best_arr)==0:
        raise ValueError('empty synthesis')
    return sr,best_arr

def _synthesize_uncached(who,text,emotion='',tempo=1.0):
    spoken=_normalize_ja_readings(text)
    style=_select_voice_style(who,spoken,emotion)
    if who=='gpt':
        # Pronounce the dragon's horns as tsuno. Keep geometric angles and street
        # corners intact. Resolve emotion on the original text before substitution.
        spoken=re.sub(r'(?<!曲がり)角(?=より先|も尻尾|は飾り|に触|をなで|を撫で|を触)', 'つの', spoken)
        spoken=spoken.replace('その行、','そのギョウ、').replace('最後の一行','さいごのいちぎょう')
    cfg=_PROFILES[who,style]
    tempo_key=max(75,min(130,int(round(float(tempo)*100))))
    sentences=_split_sentences_natural(spoken)
    chunks=[]
    sr=32000
    for s in sentences:
        sr,chunk=_render_clause(who,style,s,tempo_key)
        chunks.append(chunk)
    out=_join_chunks(chunks,sr,cfg['gap_sec'])
    if not np.isfinite(out).all() or not np.any(out):
        raise ValueError('empty synthesis')
    # Gentle loudness normalization so both personas sound intimate, even, and clear.
    rms=float(np.sqrt(np.mean(out**2)))+1e-6
    peak=float(np.max(np.abs(out)))+1e-6
    gain=min(0.125/rms,0.88/peak)
    out=np.clip(out*gain,-0.95,0.95)
    buf=io.BytesIO()
    sf.write(buf,out,sr,format='WAV',subtype='PCM_16')
    return buf.getvalue()

_warmed=set()

def desktop_audio(who,data):
    # Kept as passthrough for backwards compatibility; 0.95x tempo is now baked
    # natively inside VITS latent space via tempo=0.95 (zero FFmpeg WSOLA artifacts).
    return data

def warm_voice(who):
    load_voice(who)
    if who not in _warmed:
        _warmed.add(who)
        if USE_CUDA:
            # Capture CUDA Graph and cuDNN autotune kernels during background warmup.
            try: _synthesize_uncached(who,'うん。',tempo=(0.95 if who=='claude' else 1.0))
            except Exception as exc: print(f'PersonaSpeech warm prime {who}: {exc}',file=sys.stderr,flush=True)

@lru_cache(maxsize=64)
def speak(who,text,emotion='',tempo=1.0):
    if who not in ('claude','kurisu','gpt') or not 0<len(text)<=600:
        raise ValueError('invalid request')
    return _synthesize_uncached(who,text,emotion=emotion,tempo=tempo)

def _collect_prepare_lines(lines_json=None):
    catalog={'claude':[],'kurisu':[],'gpt':[]}
    def add(who,line):
        if who in catalog and line and line.strip() and line not in catalog[who]:
            catalog[who].append(line)
    if lines_json:
        raw=json.loads(Path(lines_json).read_text(encoding='utf-8-sig'))
        for who in ('claude','kurisu','gpt'):
            for line in raw.get(who,[]):
                add(who,str(line))
        return catalog
    personas=Path(__file__).resolve().parents[1]/'Echo.Persona'/'personas.json'
    for p in json.loads(personas.read_text(encoding='utf-8-sig')):
        who=p['id']
        if who not in ('claude','kurisu','gpt'): continue
        for key in ['greeting','welcome','rest','finish','success','praise','struggle','study','assistant','fallback']:
            add(who,p.get(key,''))
        if p.get('focus'):
            for mins in (5,15,25,30,45,60):
                add(who,p['focus'].replace('{minutes}',str(mins)))
    return catalog

def _write_atomic(path,data):
    path.parent.mkdir(exist_ok=True)
    tmp=path.with_suffix('.tmp')
    tmp.write_bytes(data)
    tmp.replace(path)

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
        only_who=None
        if '--persona' in args:
            pidx=args.index('--persona')
            if pidx+1<len(args): only_who=args[pidx+1].strip().lower()
        targets=(only_who,) if only_who in ('claude','kurisu','gpt') else ('claude','kurisu','gpt')
        for who in targets:
            if not (root/who).is_dir() or not any((root/who).glob('*.ckpt')):
                continue
            for text in catalog[who]:
                h=hashlib.sha256(text.encode('utf-8')).hexdigest()
                path=root/who/'lines'/f'v1-{h}.wav'
                dpath=root/who/'lines'/f'desktop095-v1-{h}.wav'
                if path.exists() and not force:
                    if who=='claude' and not dpath.exists():
                        _write_atomic(dpath,_synthesize_uncached(who,text,tempo=0.95))
                    skipped+=1
                    continue
                _write_atomic(path,_synthesize_uncached(who,text,tempo=1.0))
                if who=='claude':
                    _write_atomic(dpath,_synthesize_uncached(who,text,tempo=0.95))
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
                    if who not in ('claude','kurisu','gpt'):
                        raise ValueError('invalid warmup persona')
                    warm_voice(who)
                    reply=b'OK'
                else:
                    text_in=base64.b64decode(arg).decode('utf-8')
                    tempo=0.95 if cmd=='claude' else 1.0
                    audio=speak(cmd,text_in,tempo=tempo)
                    reply=base64.b64encode(audio)
            except Exception as exc:
                print(f'PersonaSpeech error: {exc}',file=sys.stderr,flush=True)
                reply=b'ERROR'
            out.write(reply+b'\n')
