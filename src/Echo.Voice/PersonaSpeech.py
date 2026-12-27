import os,sys,subprocess
from pathlib import Path
root=Path.cwd()
pipe=os.dup(1)
os.dup2(2,1)
repo=root/'GPT-SoVITS'
os.chdir(repo)
sys.path[:0]=[str(repo),str(repo/'GPT_SoVITS')]
os.environ.update(TORCH_FORCE_WEIGHTS_ONLY_LOAD='1',HF_HUB_OFFLINE='1',OMP_NUM_THREADS='4',MKL_NUM_THREADS='4')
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
class JapaneseTTS(TTS):
    def init_bert_weights(self,base_path):
        # The all_ja frontend uses zero BERT features.
        self.bert_model=self.bert_tokenizer=None


import io,base64,json,hashlib
from functools import lru_cache

@lru_cache(maxsize=2)
def load_voice(who):
    d=root/who
    version='v2' if who=='claude' else 'v5turbo'
    config=TTS_Config({'custom':dict(TTS_Config.default_configs[version],device='cpu',is_half=False,
        t2s_weights_path=str(next(d.glob('*.ckpt'))),vits_weights_path=str(next(d.glob('*.pth'))))})
    config.configs_path=str(d/'local.yaml')
    return JapaneseTTS(config)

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

def speak(who,text):
    if who not in ('claude','kurisu') or not 0<len(text)<=600:
        raise ValueError('invalid request')
    ref=root/who/'reference'
    prompt=(ref/'reference.txt').read_text(encoding='utf-8-sig').strip()
    text=text.replace('Claude','クロード')
    stream=load_voice(who).run(dict(text=text,text_lang='all_ja',ref_audio_path=str(ref/'reference.wav'),
        prompt_text=prompt,prompt_lang='all_ja',text_split_method='cut0',speed_factor=1.0,
        seed=42,sample_steps=4,parallel_infer=False,batch_size=1))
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

if __name__=='__main__':
    if sys.argv[1:] == ['--prepare']:
        # Only shipped persona lines are cached. Never persist conversation text.
        personas=Path(__file__).resolve().parents[1]/'Echo.Persona'/'personas.json'
        for p in json.loads(personas.read_text(encoding='utf-8-sig')):
            who=p['id']
            if who not in ('claude','kurisu'): continue
            for key in ['greeting','welcome','rest','finish','success','praise','struggle','study','assistant']:
                text=p.get(key)
                if not text: continue
                path=root/who/'lines'/('v1-'+hashlib.sha256(text.encode()).hexdigest()+'.wav')
                path.parent.mkdir(exist_ok=True)
                if path.exists(): continue
                tmp=path.with_suffix('.tmp')
                tmp.write_bytes(speak(who,text))
                tmp.replace(path)
                print(who,key,flush=True)
    else:
        out=os.fdopen(pipe,'wb',buffering=0)
        for line in sys.stdin:
            line=line.strip()
            if not line: continue
            try:
                who,encoded=line.split('|',1)
                audio=speak(who,base64.b64decode(encoded).decode('utf-8'))
                reply=base64.b64encode(audio)
            except Exception as exc:
                print(f'PersonaSpeech error: {exc}',file=sys.stderr,flush=True)
                reply=b'ERROR'
            out.write(reply+b'\n')
